#!/bin/bash
# ============================================================================
# Script Name   : check_data_width.sh
# Description   : 检查规则 4（数据位宽）：
#                 - MSB 截位是否有饱和处理
#                 - 多级运算中间是否保留足够位宽
#                 - LSB 截位策略是否明确
# Usage         : bash check_data_width.sh <verilog_file>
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
echo "  Data Width Check (规则 4): $FILE"
echo "=============================================="
echo ""

ISSUES=0

# --- 1. 检查算术运算结果位宽是否足够 ---
echo "--- Arithmetic Result Width ---"

# Find assign statements with arithmetic operations (+ - * with whitespace context)
# Exclude: bit-range patterns like [WIDTH-1:0] (no spaces around the -)
ARITH_LINES=$(grep -n "assign.*=.*[^[:space:]][+][^[:space:]].*;\|assign.*=.*[[:space:]][+*-][[:space:]].*;" "$FILE" 2>/dev/null | grep -v "//" || true)

WARNINGS=0
while IFS= read -r line_text; do
    if [ -n "$line_text" ]; then
        LINE_NUM=$(echo "$line_text" | cut -d: -f1)
        LINE_CONTENT=$(echo "$line_text" | cut -d: -f2- | sed 's/^[[:space:]]*//')

        # Skip if manual bit extension is present ({1'b0, signal} pattern)
        if echo "$LINE_CONTENT" | grep -q "{[[:space:]]*1'b0[[:space:]]*,"; then
            continue
        fi
        # Skip if result is explicitly wider (check for width extension patterns)
        if echo "$LINE_CONTENT" | grep -qE '\{[0-9]+\{[^}]*\}\}'; then
            continue
        fi
        # Skip saturate patterns
        if echo "$LINE_CONTENT" | grep -qE 'satur|clamp|overflow|nof'; then
            continue
        fi

        echo "  ⚠️  Line $LINE_NUM: potential width issue - verify LHS width >= natural result width"
        echo "     $LINE_CONTENT"
        WARNINGS=$((WARNINGS + 1))
    fi
done <<< "$ARITH_LINES"

if [ "$WARNINGS" -eq 0 ]; then
    echo "  ✅ No obvious width issues found"
else
    ISSUES=$((ISSUES + WARNINGS))
fi

# --- 2. 检查截位是否有饱和 ---
echo ""
echo "--- Truncation + Saturation Check ---"

# Find patterns where a wider signal is assigned to a narrower one
# (simplified: look for width-reducing assignments in always blocks)
TRUNC_PATTERNS=$(grep -n "\[[0-9]*:[0-9]*\].*<=.*\[[0-9]*:[0-9]*\]" "$FILE" 2>/dev/null | grep -v "//" || true)

TRUNC_WARNINGS=0
while IFS= read -r line_text; do
    if [ -n "$line_text" ]; then
        LINE_NUM=$(echo "$line_text" | cut -d: -f1)
        LINE_CONTENT=$(echo "$line_text" | cut -d: -f2- | sed 's/^[[:space:]]*//')

        # Extract LHS and RHS widths
        LHS_WIDTH=$(echo "$LINE_CONTENT" | sed -nE 's/.*\[([0-9]+):([0-9]+)\].*/\1/p' | head -1)
        RHS_WIDTH=$(echo "$LINE_CONTENT" | sed -nE 's/.*<=.*\[([0-9]+):([0-9]+)\].*/\1/p' | head -1)

        if [ -n "$LHS_WIDTH" ] && [ -n "$RHS_WIDTH" ] && [ "$RHS_WIDTH" -gt "$LHS_WIDTH" ] 2>/dev/null; then
            # RHS is wider than LHS — check for saturation
            BLOCK_START=$((LINE_NUM - 20))
            [ "$BLOCK_START" -lt 1 ] && BLOCK_START=1
            CONTEXT=$(sed -n "${BLOCK_START},${LINE_NUM}p" "$FILE")

            if ! echo "$CONTEXT" | grep -qE 'overflow|satur|clamp|nof|MAX_VAL|MIN_VAL'; then
                echo "  ⚠️  Line $LINE_NUM: wider→narrower assignment — verify saturation is handled"
                echo "     $LINE_CONTENT"
                TRUNC_WARNINGS=$((TRUNC_WARNINGS + 1))
            fi
        fi
    fi
done <<< "$TRUNC_PATTERNS"

if [ "$TRUNC_WARNINGS" -eq 0 ]; then
    echo "  ✅ No suspicious truncation without saturation"
else
    ISSUES=$((ISSUES + TRUNC_WARNINGS))
fi

echo ""
echo "----------------------------------------------"
echo "  Total width issues: $ISSUES"
echo "----------------------------------------------"

exit $ISSUES
