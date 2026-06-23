#!/bin/bash
# ============================================================================
# Script Name   : check_reset.sh
# Description   : 检查 Verilog 文件中是否所有 always 块都有复位逻辑
# Usage         : bash check_reset.sh <verilog_file>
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
echo "  Reset Check: $FILE"
echo "=============================================="
echo ""

# 提取所有 always @(posedge clk) 块的行号
# 查找包含 posedge 的 always 块
ALWAYS_POSEDGE_LINES=$(grep -n "always.*@.*posedge" "$FILE" | grep -v "//.*always" | cut -d: -f1)

TOTAL=0
MISSING_RESET=0

for LINE_NUM in $ALWAYS_POSEDGE_LINES; do
    TOTAL=$((TOTAL + 1))

    # 从当前行往下找 30 行，检查是否有复位分支
    BLOCK=$(sed -n "${LINE_NUM},$((LINE_NUM + 50))p" "$FILE" | \
            sed -n "/always/,/end/p")

    # 检查敏感列表中是否有 negedge rst 或 posedge rst（异步复位）
    ALWAYS_LINE=$(sed -n "${LINE_NUM}p" "$FILE")

    HAS_ASYNC_RST=$(echo "$ALWAYS_LINE" | grep -c "negedge.*rst\|posedge.*rst" || true)

    # 检查 always 体内部是否有 if (!rst 或 if (~rst 分支
    ALWAYS_BODY=$(sed -n "${LINE_NUM},$((LINE_NUM + 50))p" "$FILE" | \
                  sed -n "/always/,/^[[:space:]]*end/p")

    HAS_RST_BRANCH=$(echo "$ALWAYS_BODY" | grep -c "!.*rst\|~.*rst\|if.*rst" || true)

    if [ "$HAS_ASYNC_RST" -eq 0 ] && [ "$HAS_RST_BRANCH" -eq 0 ]; then
        MISSING_RESET=$((MISSING_RESET + 1))
        echo "  ❌ Line $LINE_NUM: always block missing reset"
        echo "     ${ALWAYS_LINE##*// }"
    else
        echo "  ✅ Line $LINE_NUM: has reset"
    fi
done

echo ""
echo "----------------------------------------------"
echo "  Summary: $TOTAL always block(s) found"
echo "  Missing reset: $MISSING_RESET"
echo "----------------------------------------------"

exit $MISSING_RESET
