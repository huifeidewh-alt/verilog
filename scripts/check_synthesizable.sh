#!/bin/bash
# ============================================================================
# Script Name   : check_synthesizable.sh
# Description   : 检查规则 9（可综合性）：设计文件中禁止
#                 - initial 块
#                 - $readmemh / $readmemb
#                 - #delay 时序控制
#                 - 仿真专用系统函数 ($display/$monitor/$finish/$stop/$random...)
#                 - fork/join
# Usage         : bash check_synthesizable.sh <verilog_file>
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
echo "  Synthesizable Check (规则 9): $FILE"
echo "=============================================="
echo ""

ISSUES=0

# --- 1. initial 块 ---
echo "--- Initial Block Check ---"
INITIAL=$(grep -n "^\s*initial\>" "$FILE" 2>/dev/null | grep -v "//" || true)
if [ -n "$INITIAL" ]; then
    echo "  ❌ initial block(s) found:"
    echo "$INITIAL" | while IFS= read -r line; do
        echo "     Line $(echo "$line" | cut -d: -f1): $(echo "$line" | cut -d: -f2- | sed 's/^[[:space:]]*//')"
    done
    ISSUES=$((ISSUES + $(echo "$INITIAL" | grep -c . || echo 0)))
else
    echo "  ✅ No initial blocks"
fi

# --- 2. $readmemh / $readmemb ---
echo ""
echo "--- Memory File Read Check ---"
READMEM=$(grep -n '\$readmem[hb]' "$FILE" 2>/dev/null | grep -v "//" || true)
if [ -n "$READMEM" ]; then
    echo "  ❌ \$readmemh/\$readmemb found:"
    echo "$READMEM" | while IFS= read -r line; do
        echo "     Line $(echo "$line" | cut -d: -f1): $(echo "$line" | cut -d: -f2- | sed 's/^[[:space:]]*//')"
    done
    ISSUES=$((ISSUES + $(echo "$READMEM" | grep -c . || echo 0)))
else
    echo "  ✅ No \$readmemh/\$readmemb"
fi

# --- 3. #delay ---
echo ""
echo "--- Delay Control Check ---"
DELAYS=$(grep -n '#[0-9]' "$FILE" 2>/dev/null | grep -v "//" | grep -v "^\s*\*" | grep -v "parameter\|localparam\|#(" || true)
if [ -n "$DELAYS" ]; then
    echo "  ❌ #delay found (not synthesizable):"
    echo "$DELAYS" | while IFS= read -r line; do
        echo "     Line $(echo "$line" | cut -d: -f1): $(echo "$line" | cut -d: -f2- | sed 's/^[[:space:]]*//')"
    done
    ISSUES=$((ISSUES + $(echo "$DELAYS" | grep -c . || echo 0)))
else
    echo "  ✅ No #delay statements"
fi

# --- 4. 仿真专用系统函数 ---
echo ""
echo "--- Simulation-Only System Function Check ---"
SIM_FUNCS=$(grep -n '\$display\|\$monitor\|\$finish\|\$stop\|\$random\|\$time\|\$realtime\|\$dump\|\$fopen\|\$fclose\|\$fwrite\|\$fdisplay\|\$fmonitor\|\$strobe\|\$assert' "$FILE" 2>/dev/null | grep -v "//" || true)
if [ -n "$SIM_FUNCS" ]; then
    echo "  ❌ Simulation-only system function(s) found:"
    echo "$SIM_FUNCS" | while IFS= read -r line; do
        echo "     Line $(echo "$line" | cut -d: -f1): $(echo "$line" | cut -d: -f2- | sed 's/^[[:space:]]*//')"
    done
    ISSUES=$((ISSUES + $(echo "$SIM_FUNCS" | grep -c . || echo 0)))
else
    echo "  ✅ No simulation-only system functions"
fi

# --- 5. fork/join ---
echo ""
echo "--- Fork/Join Check ---"
FORK=$(grep -n '\<fork\>\|\<join\>' "$FILE" 2>/dev/null | grep -v "//" || true)
if [ -n "$FORK" ]; then
    echo "  ❌ fork/join found (not synthesizable):"
    echo "$FORK" | while IFS= read -r line; do
        echo "     Line $(echo "$line" | cut -d: -f1): $(echo "$line" | cut -d: -f2- | sed 's/^[[:space:]]*//')"
    done
    ISSUES=$((ISSUES + $(echo "$FORK" | grep -c . || echo 0)))
else
    echo "  ✅ No fork/join"
fi

# --- 6. 非阻塞赋值检查 (时序逻辑中不应有阻塞赋值) ---
echo ""
echo "--- Blocking Assignment in Sequential Logic Check ---"
# Find always @(posedge...) blocks and check for blocking assignments (=)
SEQ_BLOCKS=$(grep -n "always.*@.*posedge" "$FILE" 2>/dev/null | grep -v "//" | cut -d: -f1 || true)

BLOCKING_IN_SEQ=0
for START_LINE in $SEQ_BLOCKS; do
    BODY=$(sed -n "${START_LINE},$((START_LINE + 100))p" "$FILE" | \
           sed -n "/always/,/^[[:space:]]*end/p")
    # Find = assignments that are NOT inside if (!rst...) reset branches
    # (reset branches with = are actually OK as they're not "blocking" in the synthesis sense)
    BLOCKING=$(echo "$BODY" | grep -c '[^<]=\s' 2>/dev/null || true)
    if [ "$BLOCKING" -gt 0 ]; then
        BLOCKING_IN_SEQ=$((BLOCKING_IN_SEQ + 1))
        echo "  ⚠️  Line $START_LINE: sequential always block with potential blocking assignments (review manually)"
    fi
done

if [ "$BLOCKING_IN_SEQ" -eq 0 ]; then
    echo "  ✅ No blocking assignments in sequential blocks"
fi

echo ""
echo "----------------------------------------------"
echo "  Total synthesizability issues: $ISSUES"
echo "----------------------------------------------"

exit $ISSUES
