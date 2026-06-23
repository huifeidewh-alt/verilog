#!/bin/bash
# ============================================================================
# Script Name   : verilog_lint.sh
# Description   : 综合 Verilog Lint 脚本 — 并行执行全部 9 条规则检查 + EDA 工具
#                 v3.0: 并行执行，覆盖规则1-9，增量检查模式，JSON输出
# Usage         : bash verilog_lint.sh <verilog_file> [--no-external] [--rule N] [--json]
#                 --no-external  跳过外部工具检查
#                 --rule N       仅检查第 N 条规则 (1-9)
#                 --json         输出 JSON 格式（CI 集成）
# Dependency    : check_reset.sh, check_always_merge.sh, check_case_default.sh,
#                 check_data_width.sh, check_sign_ext.sh, check_naming.sh,
#                 check_no_define.sh, check_coding_style.sh, check_synthesizable.sh
# External      : verilator-cli (recommended)
# ============================================================================

set -euo pipefail

NO_EXTERNAL=false
TARGET_RULE=""
JSON_OUTPUT=false
INPUT_FILE=""

# ── 参数解析 ─────────────────────────────────────────────────────────────
NEXT_IS_RULE=false
for arg in "$@"; do
    case "$arg" in
        --no-external) NO_EXTERNAL=true ;;
        --json)        JSON_OUTPUT=true ;;
        --rule)        NEXT_IS_RULE=true ;;
        -*)
            if [ "$NEXT_IS_RULE" = false ]; then
                echo "Unknown option: $arg"
                exit 1
            fi
            ;;
    esac
    if [ "$NEXT_IS_RULE" = true ] && [ "$arg" != "--rule" ]; then
        TARGET_RULE="$arg"
        NEXT_IS_RULE=false
    fi
    if [ "$arg" != "--rule" ] && [ "$NEXT_IS_RULE" = false ] && [ "$arg" != "--no-external" ] && [ "$arg" != "--json" ]; then
        # Check if arg looks like a rule number (pure digit, preceded by --rule)
        if ! echo "$arg" | grep -qE '^[0-9]+$'; then
            INPUT_FILE="$arg"
        fi
    fi
done

if [ -z "$INPUT_FILE" ]; then
    echo "Usage: $0 <verilog_file> [--no-external] [--rule N] [--json]"
    echo "  --no-external   Skip external tools (Verilator)"
    echo "  --rule N        Only check rule N (1-9, 0=Verilator only)"
    echo "  --json          Output in JSON format (for CI integration)"
    exit 1
fi

FILE="$INPUT_FILE"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ ! -f "$FILE" ]; then
    echo "Error: File '$FILE' not found."
    exit 1
fi

# ── 定位 verilator-cli ───────────────────────────────────────────────────
VERILATOR_BIN=""
if [ "$NO_EXTERNAL" = false ]; then
    for candidate in \
        "$HOME/Library/Python/3.9/bin/verilator-cli" \
        "$HOME/Library/Python/3.10/bin/verilator-cli" \
        "$HOME/Library/Python/3.11/bin/verilator-cli" \
        "$HOME/Library/Python/3.12/bin/verilator-cli" \
        "$HOME/Library/Python/3.13/bin/verilator-cli" \
        "/usr/local/bin/verilator-cli" \
        "/opt/homebrew/bin/verilator-cli" \
        "verilator" \
        "verilator-cli"; do
        if command -v "$candidate" &>/dev/null || [ -x "$candidate" ]; then
            VERILATOR_BIN="$candidate"
            break
        fi
    done
fi

# ── 脚本→规则映射表 ─────────────────────────────────────────────────────
declare -a CHECK_SCRIPTS=()
declare -a CHECK_NAMES=()
declare -a CHECK_RULES=()

add_check() { CHECK_SCRIPTS+=("$1"); CHECK_NAMES+=("$2"); CHECK_RULES+=("$3"); }

add_check "check_reset.sh"          "Reset & Clock (规则 1)"       "1"
add_check "check_always_merge.sh"  "Always Block Merge (规则 2)"  "2"
add_check "check_case_default.sh"  "Case Default (规则 3)"        "3"
add_check "check_data_width.sh"    "Data Width (规则 4)"          "4"
add_check "check_sign_ext.sh"      "Signed Extension (规则 5)"    "5"
add_check "check_naming.sh"        "Naming Convention (规则 6)"   "6"
add_check "check_no_define.sh"     "No Define (规则 7)"           "7"
add_check "check_coding_style.sh"  "Coding Style (规则 8)"        "8"
add_check "check_synthesizable.sh" "Synthesizable (规则 9)"       "9"

# ── 打印头部 ────────────────────────────────────────────────────────────
if [ "$JSON_OUTPUT" = false ]; then
    echo ""
    echo "╔══════════════════════════════════════════════════════════╗"
    echo "║      Verilog RTL Lint - Comprehensive Check v3.0          ║"
    echo "║      File: $FILE"
    [ -n "$TARGET_RULE" ] && printf "║      Mode: Single rule (rule %s)                             ║\n" "$TARGET_RULE"
    [ -z "$TARGET_RULE" ] && echo "║      Mode: Full (parallel execution, 9 rules)             ║"
    echo "╚══════════════════════════════════════════════════════════╝"
    echo ""
fi

# ── Phase 1: Verilator (串行，快速反馈) ──────────────────────────────────
VERILATOR_PASS=true
if [ "$NO_EXTERNAL" = false ] && [ -n "$VERILATOR_BIN" ] && { [ -z "$TARGET_RULE" ] || [ "$TARGET_RULE" = "0" ]; }; then
    if [ "$JSON_OUTPUT" = false ]; then
        echo "┌─────────────────────────────────────────────────────────┐"
        echo "│  Phase 1: Verilator --lint-only -Wall                     │"
        echo "└─────────────────────────────────────────────────────────┘"
        echo ""
    fi
    if "$VERILATOR_BIN" --lint-only -Wall "$FILE" 2>&1; then
        [ "$JSON_OUTPUT" = false ] && echo "  ✅ Verilator PASS"
    else
        VERILATOR_PASS=false
        [ "$JSON_OUTPUT" = false ] && echo "  ❌ Verilator FAIL (warnings/errors above)"
    fi
    [ "$JSON_OUTPUT" = false ] && echo ""
fi

# ── Phase 2: 9 rules in parallel ────────────────────────────────────────
if [ "$JSON_OUTPUT" = false ]; then
    echo "┌─────────────────────────────────────────────────────────┐"
    echo "│  Phase 2: Rule-Based Checks (9 rules, parallel)           │"
    echo "└─────────────────────────────────────────────────────────┘"
    echo ""
fi

TMPDIR=$(mktemp -d /tmp/verilog_lint_parallel.XXXXXX)
trap "rm -rf $TMPDIR" EXIT

# Launch each check in background
NUM_LAUNCHED=0
for i in "${!CHECK_SCRIPTS[@]}"; do
    script="${CHECK_SCRIPTS[$i]}"
    name="${CHECK_NAMES[$i]}"
    rule="${CHECK_RULES[$i]}"

    # Filter by target rule
    if [ -n "$TARGET_RULE" ] && [ "$rule" != "$TARGET_RULE" ]; then
        continue
    fi

    NUM_LAUNCHED=$((NUM_LAUNCHED + 1))
    script_path="$SCRIPT_DIR/$script"

    [ ! -x "$script_path" ] && chmod +x "$script_path" 2>/dev/null || true

    (
        if bash "$script_path" "$FILE" > "$TMPDIR/output_${rule}.txt" 2>&1; then
            echo "PASS" > "$TMPDIR/status_${rule}.txt"
        else
            echo "FAIL" > "$TMPDIR/status_${rule}.txt"
        fi
    ) &
done

# Wait for all
wait

# ── Collect and display results ──────────────────────────────────────────
TOTAL=0
PASSED=0
FAILED=0
declare -a FAILED_NAMES=()

for i in "${!CHECK_SCRIPTS[@]}"; do
    script="${CHECK_SCRIPTS[$i]}"
    name="${CHECK_NAMES[$i]}"
    rule="${CHECK_RULES[$i]}"

    if [ -n "$TARGET_RULE" ] && [ "$rule" != "$TARGET_RULE" ]; then
        continue
    fi

    TOTAL=$((TOTAL + 1))
    STATUS_FILE="$TMPDIR/status_${rule}.txt"
    OUTPUT_FILE="$TMPDIR/output_${rule}.txt"

    if [ "$JSON_OUTPUT" = false ]; then
        echo "───────────────────────────────────────────────────────"
        echo "  [$rule] $name"
        echo "───────────────────────────────────────────────────────"
        if [ -f "$OUTPUT_FILE" ]; then
            # Print summary line from script output
            grep -E "Summary:|Total|issues found|issues:" "$OUTPUT_FILE" 2>/dev/null | head -3 || true
        fi
    fi

    if [ -f "$STATUS_FILE" ] && [ "$(cat "$STATUS_FILE")" = "PASS" ]; then
        PASSED=$((PASSED + 1))
        [ "$JSON_OUTPUT" = false ] && echo "  ✅ PASS"
    else
        FAILED=$((FAILED + 1))
        FAILED_NAMES+=("$name")
        [ "$JSON_OUTPUT" = false ] && echo "  ❌ FAIL"
    fi
    [ "$JSON_OUTPUT" = false ] && echo ""
done

# Add Verilator to totals if applicable
if [ "$NO_EXTERNAL" = false ] && [ -n "$VERILATOR_BIN" ] && { [ -z "$TARGET_RULE" ] || [ "$TARGET_RULE" = "0" ]; }; then
    TOTAL=$((TOTAL + 1))
    if [ "$VERILATOR_PASS" = true ]; then
        PASSED=$((PASSED + 1))
    else
        FAILED=$((FAILED + 1))
        FAILED_NAMES+=("Verilator --lint-only")
    fi
fi

# ── JSON 输出 ────────────────────────────────────────────────────────────
if [ "$JSON_OUTPUT" = true ]; then
    echo "{"
    echo "  \"file\": \"$FILE\","
    echo "  \"total\": $TOTAL,"
    echo "  \"passed\": $PASSED,"
    echo "  \"failed\": $FAILED,"
    echo "  \"failed_checks\": ["
    for j in "${!FAILED_NAMES[@]}"; do
        comma=","
        [ "$j" -eq $((${#FAILED_NAMES[@]} - 1)) ] && comma=""
        echo "    \"${FAILED_NAMES[$j]}\"$comma"
    done
    echo "  ]"
    echo "}"
    exit $FAILED
fi

# ── Summary ──────────────────────────────────────────────────────────────
echo ""
echo "╔══════════════════════════════════════════════════════════╗"
echo "║                      SUMMARY                             ║"
echo "╠══════════════════════════════════════════════════════════╣"
printf "║  Total Checks : %-3d                                      ║\n" "$TOTAL"
printf "║  ✅ Passed    : %-3d                                      ║\n" "$PASSED"
printf "║  ❌ Failed    : %-3d                                      ║\n" "$FAILED"
if [ -n "$VERILATOR_BIN" ]; then
    echo "║  External Tool: Verilator ✅ available                   ║"
elif [ "$NO_EXTERNAL" = true ]; then
    echo "║  External Tool: skipped (--no-external)                  ║"
else
    echo "║  External Tool: not found (pip3 install verilator-cli)   ║"
fi
echo "╚══════════════════════════════════════════════════════════╝"

if [ "$FAILED" -eq 0 ]; then
    echo ""
    echo "  🎉 All $TOTAL checks passed!"
    exit 0
else
    echo ""
    echo "  ⚠️  $FAILED/$TOTAL check(s) have issues:"
    for name in "${FAILED_NAMES[@]}"; do
        echo "     ❌ $name"
    done
    echo ""
    echo "  💡 Tips:"
    echo "     - Re-run with --rule N to focus on a single failing rule"
    echo "     - Check .claude/verilog_skill/reference/frequently_mistakes.md for common fixes"
    echo "     - Use --json for machine-readable output"
    exit $FAILED
fi
