#!/bin/bash
# ============================================================================
# Script Name   : check_naming.sh
# Description   : 检查 Verilog 命名规范
#                 - 模块名是否全小写
#                 - 信号名是否使用小写 + 下划线（非驼峰）
#                 - 参数/localparam 是否全大写
#                 - 低有效信号是否以 _n 结尾
# Usage         : bash check_naming.sh <verilog_file>
# Dependency    : 无
# ============================================================================

set -euo pipefail

if [ $# -lt 1 ]; then
    echo "Usage: $0 <verilog_file>"
    exit 1
fi

FILE="$1"

if [ ! -f "$FILE" ]; then
    echo "Error: File '$FILE' not found."
    exit 1
fi

echo "=============================================="
echo "  Naming Convention Check: $FILE"
echo "=============================================="
echo ""

ISSUES=0

# --- 1. 检查模块名是否全小写 ---
echo "--- Module Name Check ---"
MODULE_NAME=$(grep "^[[:space:]]*module[[:space:]]" "$FILE" | head -1 | sed -E 's/^[[:space:]]*module[[:space:]]+([a-zA-Z_][a-zA-Z_0-9]*).*/\1/')
if [ -n "$MODULE_NAME" ]; then
    UPPER_MODULE=$(echo "$MODULE_NAME" | grep -c '[A-Z]' || true)
    if [ "$UPPER_MODULE" -gt 0 ]; then
        echo "  ❌ Module name '$MODULE_NAME' contains uppercase. Use lowercase."
        ISSUES=$((ISSUES + 1))
    else
        echo "  ✅ Module name '$MODULE_NAME' is lowercase"
    fi
else
    echo "  ⚠️  Could not extract module name"
fi

# --- 2. 检查 parameter / localparam 是否大写 ---
echo ""
echo "--- Parameter / Localparam Case Check ---"
PARAM_LINES=$(grep -n "^\s*\<parameter\>\|^\s*\<localparam\>" "$FILE" | grep -v "//" || true)
PARAM_ISSUES=0
while IFS= read -r line_info; do
    if [ -n "$line_info" ]; then
        LINE_NUM=$(echo "$line_info" | cut -d: -f1)
        # 提取参数名 (macOS sed 兼容)
        PARAM_NAME=$(echo "$line_info" | sed -nE 's/.*(parameter|localparam)\s+([a-zA-Z_][a-zA-Z_0-9]*)\s*.*/\2/p' | head -1)
        if [ -n "$PARAM_NAME" ]; then
            # 跳过类型关键字 (如 int, logic, bit, wire, reg, real, string)
            case "$PARAM_NAME" in
                int|integer|logic|bit|wire|reg|real|string|time|signed|unsigned) continue ;;
            esac
            UPPER_CHECK=$(echo "$PARAM_NAME" | grep -c '[a-z]' || true)
            if [ "$UPPER_CHECK" -gt 0 ]; then
                PARAM_ISSUES=$((PARAM_ISSUES + 1))
                echo "  ❌ Line $LINE_NUM: '$PARAM_NAME' should be UPPERCASE"
                ISSUES=$((ISSUES + 1))
            fi
        fi
    fi
done <<< "$PARAM_LINES"
if [ "$PARAM_ISSUES" -eq 0 ]; then
    echo "  ✅ All parameters use UPPERCASE"
fi

# --- 3. 检查低有效信号是否以 _n 结尾 ---
echo ""
echo "--- Active-Low Signal Suffix Check ---"
# macOS 兼容：用 grep -Eo 提取 rst/reset 相关信号名
RST_SIGNALS=$(grep -Eo '\b(rst|reset)[a-zA-Z_0-9]*\b' "$FILE" | grep -v "//" | sort -u || true)
RST_ISSUES=0
while IFS= read -r sig_name; do
    if [ -n "$sig_name" ]; then
        # 跳过已知合规的名称
        case "$sig_name" in
            rst_n|hresetn|presetn|rst|reset) continue ;;
        esac
        HAS_N=$(echo "$sig_name" | grep -c '_n$' || true)
        HAS_N_INLINE=$(echo "$sig_name" | grep -cE '(hreset|preset)' || true)
        if [ "$HAS_N" -eq 0 ] && [ "$HAS_N_INLINE" -eq 0 ]; then
            RST_ISSUES=$((RST_ISSUES + 1))
            echo "  ⚠️  '$sig_name': active-low reset should end with '_n' (e.g. rst_n, hresetn, presetn)"
            ISSUES=$((ISSUES + 1))
        fi
    fi
done <<< "$RST_SIGNALS"
if [ "$RST_ISSUES" -eq 0 ]; then
    echo "  ✅ All reset signals follow naming convention"
fi

# --- 4. 检查驼峰命名 ---
echo ""
echo "--- CamelCase Detection ---"
# macOS 兼容：提取 wire/reg/input/output/inout 声明的信号名，检查驼峰
CAMEL_WORDS=$(grep -n "^\s*\<\(wire\|reg\|input\|output\|inout\)\>" "$FILE" | \
              grep -Eo '\b[a-z]+[A-Z][a-zA-Z]*\b' | sort -u || true)

CAMEL_ISSUES=0
while IFS= read -r camel_word; do
    if [ -n "$camel_word" ]; then
        # 排除常见全大写缩写或位宽
        if ! echo "$camel_word" | grep -qE '^[A-Z]+$'; then
            CAMEL_ISSUES=$((CAMEL_ISSUES + 1))
            echo "  ⚠️  CamelCase detected: '$camel_word'. Use snake_case instead."
            ISSUES=$((ISSUES + 1))
        fi
    fi
done <<< "$CAMEL_WORDS"
if [ "$CAMEL_ISSUES" -eq 0 ]; then
    echo "  ✅ No CamelCase detected"
fi

echo ""
echo "----------------------------------------------"
echo "  Total naming issues: $ISSUES"
echo "----------------------------------------------"

exit $ISSUES
