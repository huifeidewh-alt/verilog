#!/bin/bash
# ============================================================================
# Script Name   : check_case_default.sh
# Description   : 检查 Verilog 文件中的 case 语句是否有 default 分支（规则 3）
#                 v2.0: 支持扫描 `include 文件
# Usage         : bash check_case_default.sh <verilog_file>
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
echo "  Case Default Check: $FILE"
echo "=============================================="
echo ""

# Get directory of the target file for resolving `include paths
FILE_DIR="$(cd "$(dirname "$FILE")" && pwd)"

# Combine main file with any `include files (resolve relative paths)
COMBINED_CONTENT=$(cat "$FILE")

# Find `include directives and inline the content
INCLUDE_LINES=$(echo "$COMBINED_CONTENT" | grep -n '^[[:space:]]*`include[[:space:]]\+"[^"]*"' || true)

if [ -n "$INCLUDE_LINES" ]; then
    echo "--- Scanning include files ---"
    while IFS= read -r inc_line; do
        INC_FILE=$(echo "$inc_line" | sed -nE 's/.*`include[[:space:]]+"([^"]+)".*/\1/p')
        INC_PATH="${FILE_DIR}/${INC_FILE}"
        if [ -f "$INC_PATH" ]; then
            echo "  📄 Including: $INC_FILE"
            COMBINED_CONTENT="${COMBINED_CONTENT}
// === included from ${INC_FILE} ===
$(cat "$INC_PATH")"
        else
            echo "  ⚠️  Include file not found: $INC_FILE (skipping)"
        fi
    done <<< "$INCLUDE_LINES"
    echo ""
fi

# Save combined content to temp file for grep
TEMP_COMBINED=$(mktemp /tmp/check_case_combined.XXXXXX)
trap "rm -f $TEMP_COMBINED" EXIT
echo "$COMBINED_CONTENT" > "$TEMP_COMBINED"

# Find all case/casez/casex keywords
CASE_LINES=$(grep -n "^\s*\<case\>\|^\s*\<casez\>\|^\s*\<casex\>" "$TEMP_COMBINED" | \
             grep -v "//.*case" | cut -d: -f1)

TOTAL=0
MISSING_DEFAULT=0

for LINE_NUM in $CASE_LINES; do
    TOTAL=$((TOTAL + 1))

    # Extract from case to endcase
    CASE_BODY=$(sed -n "${LINE_NUM},$((LINE_NUM + 5000))p" "$TEMP_COMBINED" | \
                sed -n "/case/,/endcase/p")

    HAS_DEFAULT=$(echo "$CASE_BODY" | grep -c "^\s*default\s*:" || true)

    CASE_LINE_CONTENT=$(sed -n "${LINE_NUM}p" "$TEMP_COMBINED" | sed 's/^[[:space:]]*//')

    if [ "$HAS_DEFAULT" -eq 0 ]; then
        MISSING_DEFAULT=$((MISSING_DEFAULT + 1))
        echo "  ❌ Line $LINE_NUM: case without default"
        echo "     $CASE_LINE_CONTENT"
    else
        echo "  ✅ Line $LINE_NUM: has default"
    fi
done

echo ""
echo "----------------------------------------------"
echo "  Summary: $TOTAL case statement(s) found"
echo "  Missing default: $MISSING_DEFAULT"
echo "----------------------------------------------"

exit $MISSING_DEFAULT
