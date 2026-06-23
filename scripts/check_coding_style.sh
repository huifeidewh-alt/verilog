#!/bin/bash
# ============================================================================
# Script Name   : check_coding_style.sh
# Description   : 检查规则 8（编码风格）：
#                 - wire/reg 声明是否分组集中（非交叉混合）
#                 - 多位宽信号赋值是否带 [MSB:LSB]
#                 - 是否使用显式位宽值（非隐式 '0/'1）
#                 - 单文件是否只有一个 module 定义
# Usage         : bash check_coding_style.sh <verilog_file>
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
echo "  Coding Style Check (规则 8): $FILE"
echo "=============================================="
echo ""

ISSUES=0

# --- 1. 单文件单模块 ---
echo "--- Single Module Check ---"
MODULE_COUNT=$(grep -c "^[[:space:]]*module[[:space:]]" "$FILE" 2>/dev/null || echo "0")
MODULE_NAMES=$(grep "^[[:space:]]*module[[:space:]]" "$FILE" 2>/dev/null | sed -E 's/^[[:space:]]*module[[:space:]]+([a-zA-Z_][a-zA-Z_0-9]*).*/\1/' | tr '\n' ' ')

if [ "$MODULE_COUNT" -gt 1 ]; then
    echo "  ❌ Found $MODULE_COUNT module definitions: $MODULE_NAMES"
    echo "     Rule 8: one module per file"
    ISSUES=$((ISSUES + MODULE_COUNT - 1))
elif [ "$MODULE_COUNT" -eq 0 ]; then
    echo "  ⚠️  No module definition found (include/header file?)"
else
    echo "  ✅ Single module: $MODULE_NAMES"
fi

# --- 2. wire/reg 分组声明 ---
echo ""
echo "--- Wire/Reg Grouping Check ---"

# Extract wire and reg declaration line numbers
WIRE_LINES=$(grep -n "^\s*wire\s" "$FILE" 2>/dev/null | cut -d: -f1 || true)
REG_LINES=$(grep -n "^\s*reg\s" "$FILE" 2>/dev/null | cut -d: -f1 || true)

# Check if wire and reg are interleaved (>3 alternations)
INTERLEAVE=0
LAST_TYPE=""
for LINE in $(grep -n "^\s*\<\(wire\|reg\)\>\s" "$FILE" 2>/dev/null | sort -t: -k1 -n | cut -d: -f1); do
    LINE_TYPE=$(sed -n "${LINE}p" "$FILE" | grep -oE '^\s*\<(wire|reg)\>' | head -1)
    if [ "$LINE_TYPE" != "$LAST_TYPE" ] && [ -n "$LAST_TYPE" ]; then
        INTERLEAVE=$((INTERLEAVE + 1))
    fi
    LAST_TYPE="$LINE_TYPE"
done

if [ "$INTERLEAVE" -gt 3 ]; then
    echo "  ⚠️  wire/reg declarations are interleaved ($INTERLEAVE alternations)"
    echo "     Consider grouping all wire declarations together, then all reg declarations"
    ISSUES=$((ISSUES + 1))
else
    echo "  ✅ wire/reg declarations are reasonably grouped"
fi

# --- 3. 显式位宽检查 ---
echo ""
echo "--- Explicit Bit-Width Check ---"

# Check for implicit width patterns: '0, '1, 'x, 'z without width prefix
IMPLICIT_WIDTH=$(grep -n "['\"]'[01xz]\>" "$FILE" 2>/dev/null | grep -v "[0-9]'" | grep -v "//" || true)
IMPLICIT_COUNT=$(echo "$IMPLICIT_WIDTH" | grep -c . 2>/dev/null || echo "0")

if [ "$IMPLICIT_COUNT" -gt 0 ]; then
    echo "  ⚠️  $IMPLICIT_COUNT implicit width literal(s) found (e.g., '0 instead of 8'd0):"
    echo "$IMPLICIT_WIDTH" | head -5 | while IFS= read -r line; do
        if [ -n "$line" ]; then
            LN=$(echo "$line" | cut -d: -f1)
            LC=$(echo "$line" | cut -d: -f2- | sed 's/^[[:space:]]*//')
            echo "     Line $LN: $LC"
        fi
    done
    ISSUES=$((ISSUES + IMPLICIT_COUNT))
else
    echo "  ✅ All literals have explicit bit-width"
fi

# --- 4. 总线赋值带 [MSB:LSB] 检查 ---
echo ""
echo "--- Bus Range on Assignment Check ---"

# Check for multi-bit signals assigned without explicit [MSB:LSB]
# (Heuristic: look for assign/<= with bare signal names that are >1 bit)
BARE_ASSIGN=$(grep -n "assign\s\+[a-zA-Z_][a-zA-Z_0-9]*\s*=" "$FILE" 2>/dev/null | \
              grep -v "\[" | grep -v "1'b" | grep -v "^\s*//" || true)
BARE_COUNT=$(echo "$BARE_ASSIGN" | grep -c . 2>/dev/null || echo "0")

if [ "$BARE_COUNT" -gt 0 ] && [ "$BARE_COUNT" -le 20 ]; then
    echo "  ⚠️  $BARE_COUNT assignment(s) without explicit bit-range on LHS:"
    echo "$BARE_ASSIGN" | head -5 | while IFS= read -r line; do
        if [ -n "$line" ]; then
            LN=$(echo "$line" | cut -d: -f1)
            LC=$(echo "$line" | cut -d: -f2- | sed 's/^[[:space:]]*//')
            echo "     Line $LN: $LC"
        fi
    done
elif [ "$BARE_COUNT" -gt 20 ]; then
    echo "  ⚠️  $BARE_COUNT bare assignments — consider adding explicit ranges"
    ISSUES=$((ISSUES + 1))
else
    echo "  ✅ All multi-bit assignments have explicit ranges"
fi

echo ""
echo "----------------------------------------------"
echo "  Total style issues: $ISSUES"
echo "----------------------------------------------"

exit $ISSUES
