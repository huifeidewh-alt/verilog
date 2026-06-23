#!/bin/bash
# ============================================================================
# Script Name   : check_sign_ext.sh
# Description   : 检查有符号运算是否手动扩展符号位
#                 检测 a[7:0] + b[7:0] 类型的运算（应手动扩展为 {a[7],a} + {b[7],b}）
# Usage         : bash check_sign_ext.sh <verilog_file>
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
echo "  Sign Extension Check: $FILE"
echo "=============================================="
echo ""

# 检测 signed 声明
echo "--- Signed Wire/Reg Declarations ---"
HAS_SIGNED=$(grep -n "signed" "$FILE" || true)
if [ -n "$HAS_SIGNED" ]; then
    echo "$HAS_SIGNED"
else
    echo "  (none)"
fi

echo ""
echo "--- Potential Missing Sign Extension ---"

# 简化检查：查找 assign 语句中包含算术运算但缺少手动词扩展的情况
# 将所有匹配行存入临时文件以规避 pipefail 问题
TEMP_RESULT=$(mktemp /tmp/check_sign_ext.XXXXXX)
trap "rm -f $TEMP_RESULT" EXIT

grep -n "assign.*=.*[+*-].*;" "$FILE" 2>/dev/null | \
    grep -v "//" 2>/dev/null | \
    grep -v "{[^}]*,[^}]*}" 2>/dev/null | \
    grep -v "1'b" 2>/dev/null | \
    grep -v "'0" 2>/dev/null > "$TEMP_RESULT" || true

WARNINGS=0
while IFS= read -r line_text; do
    if [ -n "$line_text" ]; then
        LINE_NUM=$(echo "$line_text" | cut -d: -f1)
        LINE_CONTENT=$(echo "$line_text" | cut -d: -f2- | sed 's/^[[:space:]]*//')
        echo "  ⚠️  Line $LINE_NUM: $LINE_CONTENT"
        WARNINGS=$((WARNINGS + 1))
    fi
done < "$TEMP_RESULT"

if [ "$WARNINGS" -eq 0 ]; then
    echo "  ✅ No obvious missing sign extension found"
else
    echo ""
    echo "  Found $WARNINGS potential issue(s). Please manually review."
fi

echo ""
echo "Note: This is a heuristic check. Manual review is recommended."
exit 0
