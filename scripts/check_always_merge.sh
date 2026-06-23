#!/bin/bash
# ============================================================================
# Script Name   : check_always_merge.sh
# Description   : 检查 always 块中是否合并不相关寄存器（规则 2）
#                 检测同一个 always 块中是否有超过3个不同功能前缀的寄存器
#                 v2.0: 修复 Verilog 索引信号名解析 bug
# Usage         : bash check_always_merge.sh <verilog_file>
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
echo "  Always Block Merge Check: $FILE"
echo "=============================================="
echo ""

# 提取寄存器名前缀（下划线前的部分）
extract_prefix() {
    local name="$1"
    name=$(echo "$name" | sed 's/^[[:space:]]*//')
    echo "$name" | cut -d_ -f1
}

# Robust register name extraction from non-blocking assignment lines.
# Handles: reg <= ...  and  reg[INDEX] <= ...  and  reg[INDEX1][INDEX2] <= ...
# Strategy: strip everything after <=, take the last word, remove all [...]
extract_regs_from_body() {
    local body="$1"
    echo "$body" \
        | grep '<=' \
        | grep -v '^\s*//' \
        | grep -v '^\s*\*' \
        | sed 's/[[:space:]]*<=.*//' \
        | sed 's/^.*[[:space:],(]//' \
        | sed 's/\[[^]]*\]//g' \
        | grep -oE '[a-zA-Z_][a-zA-Z_0-9]*' \
        | sort -u
}

# Find all sequential always blocks
ALWAYS_STARTS=$(grep -n "always.*@.*posedge.*clk\|always.*@.*negedge.*rst" "$FILE" | \
                grep -v "//.*always" | cut -d: -f1)

TOTAL=0
VIOLATIONS=0

for START_LINE in $ALWAYS_STARTS; do
    TOTAL=$((TOTAL + 1))

    # Extract from this 'always' up to (but not including) the next 'always' block
    # This avoids capturing registers from adjacent always blocks
    CHUNK=$(sed -n "${START_LINE},$((START_LINE + 80))p" "$FILE")
    NEXT_ALWAYS_REL=$(echo "$CHUNK" | sed -n '2,$p' | grep -n "always.*@.*posedge" | head -1 | cut -d: -f1)
    if [ -n "$NEXT_ALWAYS_REL" ]; then
        BODY=$(echo "$CHUNK" | sed -n "1,$((NEXT_ALWAYS_REL - 1))p")
    else
        BODY="$CHUNK"
    fi

    # Extract registers
    REGISTERS=$(extract_regs_from_body "$BODY")

    # Count unique functional prefixes
    PREFIXES=""
    for REG in $REGISTERS; do
        PREFIX=$(extract_prefix "$REG")
        # Skip known non-register tokens
        case "$PREFIX" in
            end|if|else|for|while|case|default|begin) continue ;;
        esac
        if [ -n "$PREFIX" ]; then
            PREFIXES="$PREFIXES $PREFIX"
        fi
    done

    UNIQUE_COUNT=$(echo "$PREFIXES" | tr ' ' '\n' | sort -u | grep -v '^$' | wc -l | tr -d ' ')

    if [ -z "$UNIQUE_COUNT" ] || [ "$UNIQUE_COUNT" -eq 0 ]; then
        echo "  ✅ Line $START_LINE: no registered signals (combinational block)"
    elif [ "$UNIQUE_COUNT" -gt 3 ]; then
        VIOLATIONS=$((VIOLATIONS + 1))
        PREFIX_LIST=$(echo "$PREFIXES" | tr ' ' '\n' | sort -u | grep -v '^$' | tr '\n' ' ')
        echo "  ❌ Line $START_LINE: $UNIQUE_COUNT unrelated register prefixes (>3)"
        echo "     Prefixes: $PREFIX_LIST"
    else
        echo "  ✅ Line $START_LINE: OK ($UNIQUE_COUNT prefix(es))"
    fi
done

echo ""
echo "----------------------------------------------"
echo "  Summary: $TOTAL always block(s) checked"
echo "  Potential merge violations: $VIOLATIONS"
echo "  (threshold: >3 unique prefixes)"
echo "----------------------------------------------"

exit $VIOLATIONS
