#!/bin/bash
# ============================================================================
# Script Name   : check_no_define.sh
# Description   : 检查规则 7（参数定义）：禁止用 `define 替代 parameter/localparam
#                 检测以下模式：
#                 - `define 用于定义常量数值（宽度/深度/状态值等）
#                 - 允许 `define 用于头文件保护、条件编译、include
# Usage         : bash check_no_define.sh <verilog_file>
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
echo "  Define Check (规则 7): $FILE"
echo "=============================================="
echo ""

ISSUES=0
ALLOWED=0

# Find all `define statements
DEFINES=$(grep -n '^\s*`define' "$FILE" 2>/dev/null || true)

if [ -z "$DEFINES" ]; then
    echo '  ✅ No `define statements found'
    echo ""
    echo "----------------------------------------------"
    echo "  Total issues: 0"
    echo "----------------------------------------------"
    exit 0
fi

echo "--- Found define statements ---"

while IFS= read -r line_text; do
    if [ -n "$line_text" ]; then
        LINE_NUM=$(echo "$line_text" | cut -d: -f1)
        DEFINE_CONTENT=$(echo "$line_text" | cut -d: -f2- | sed 's/^[[:space:]]*//')
        DEFINE_NAME=$(echo "$DEFINE_CONTENT" | sed -nE 's/`define[[:space:]]+([a-zA-Z_][a-zA-Z_0-9]*).*/\1/p')

        # Allowed: conditional compilation guards
        if echo "$DEFINE_NAME" | grep -qE '^ifndef$|^ifdef$|^endif$|^elsif$|^else$'; then
            ALLOWED=$((ALLOWED + 1))
            echo "  ✅ Line $LINE_NUM: conditional compilation guard '${DEFINE_NAME}' (allowed)"
            continue
        fi

        # Check if this defines a constant value (digits or hex)
        if echo "$DEFINE_CONTENT" | grep -qE '`define[[:space:]]+[a-zA-Z_][a-zA-Z_0-9]*[[:space:]]+[0-9]'; then
            ISSUES=$((ISSUES + 1))
            echo "  ❌ Line $LINE_NUM: numerical constant — use parameter/localparam instead"
            echo "     $DEFINE_CONTENT"
        elif echo "$DEFINE_CONTENT" | grep -qE '`define[[:space:]]+[a-zA-Z_][a-zA-Z_0-9]*[[:space:]]+"'; then
            ISSUES=$((ISSUES + 1))
            echo "  ❌ Line $LINE_NUM: string constant — use parameter/localparam instead"
            echo "     $DEFINE_CONTENT"
        else
            echo "  ⚠️  Line $LINE_NUM: review if this define should be parameter/localparam"
            echo "     $DEFINE_CONTENT"
            ISSUES=$((ISSUES + 1))
        fi
    fi
done <<< "$DEFINES"

echo ""
echo "----------------------------------------------"
echo "  Summary: $((ISSUES + ALLOWED)) define(s) found"
echo "  Allowed (guards): $ALLOWED"
echo "  Violations: $ISSUES"
echo "----------------------------------------------"

exit $ISSUES
