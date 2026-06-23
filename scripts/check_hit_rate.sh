#!/bin/bash
# ============================================================================
# check_hit_rate.sh — Verilog Skill 命中率统计脚本
#
# 用法:
#   bash verilog_skill/scripts/check_hit_rate.sh              # 统计所有 session
#   bash verilog_skill/scripts/check_hit_rate.sh <session_id> # 查看单个 session 详情
# ============================================================================

PROJECT_DIR="$HOME/.claude/projects/-Users-xiaotangli-Desktop-WH-FILE-ai-code"

if [ ! -d "$PROJECT_DIR" ]; then
    echo "错误: 项目目录不存在: $PROJECT_DIR"
    exit 1
fi

# ---- 汇总模式 ----
if [ -z "$1" ]; then
    python3 << 'PYEOF'
import json, os, glob
from collections import defaultdict

PROJECT_DIR = os.path.expanduser("~/.claude/projects/-Users-xiaotangli-Desktop-WH-FILE-ai-code")

stats = defaultdict(lambda: {"cmd_calls": 0, "keyword_hits": 0, "user_msgs": 0,
                              "rule1_reset": 0, "rule3_case": 0, "rule8_width": 0,
                              "rule8_group": 0, "rule8_range": 0})

TRIGGER_KW = ["verilog", "systemverilog", ".v", ".sv", "rtl", "fpga", "asic",
              "数字电路", "复位", "case语句", "位宽", "always块", "命名规范"]

for jsonl_path in sorted(glob.glob(f"{PROJECT_DIR}/*.jsonl")):
    sid = os.path.basename(jsonl_path).replace(".jsonl", "")
    with open(jsonl_path) as f:
        for line in f:
            try:
                d = json.loads(line)
            except:
                continue
            s = json.dumps(d)

            if d.get("type") == "user":
                stats[sid]["user_msgs"] += 1

            if "<command-message>verilog</command-message>" in s:
                stats[sid]["cmd_calls"] += 1

            if d.get("type") == "user":
                content = str(d.get("message", {}).get("content", ""))
                content_lower = content.lower()

                if "<command-message>verilog</command-message>" in s:
                    pass  # 已经计入 cmd_calls
                elif any(kw in content_lower for kw in TRIGGER_KW):
                    stats[sid]["keyword_hits"] += 1

                # 子规则命中统计
                if any(kw in content_lower for kw in ["复位", "reset", "rst_n", "时钟", "clock"]):
                    stats[sid]["rule1_reset"] += 1
                if any(kw in content_lower for kw in ["case", "default", "case语句"]):
                    stats[sid]["rule3_case"] += 1
                if any(kw in content_lower for kw in ["位宽", "width", "bit", "饱和", "截位"]):
                    stats[sid]["rule8_width"] += 1
                if any(kw in content_lower for kw in ["wire.*reg", "reg.*wire", "声明.*分组", "分组.*声明"]):
                    stats[sid]["rule8_group"] += 1
                if any(kw in content_lower for kw in ["位宽范围", "\\[.*:\\d*\\]", "msb", "lsb", "不带范围"]):
                    stats[sid]["rule8_range"] += 1

print("=" * 72)
print("  Verilog Skill 命中率报告")
print("=" * 72)
header = f"{'Session':<28} {'/verilog':>8} {'关键词':>6} {'用户消息':>8}"
print(header)
print("-" * 72)

total_cmd = total_kw = total_msg = 0
total_r1 = total_r3 = total_r8w = total_r8g = total_r8r = 0

for sid in sorted(stats.keys()):
    s = stats[sid]
    short = sid[:20] + "..." if len(sid) > 23 else sid
    print(f"{short:<28} {s['cmd_calls']:>8} {s['keyword_hits']:>6} {s['user_msgs']:>8}")
    total_cmd += s["cmd_calls"]
    total_kw += s["keyword_hits"]
    total_msg += s["user_msgs"]
    total_r1  += s["rule1_reset"]
    total_r3  += s["rule3_case"]
    total_r8w += s["rule8_width"]
    total_r8g += s["rule8_group"]
    total_r8r += s["rule8_range"]

print("-" * 72)
print(f"{'总计':<28} {total_cmd:>8} {total_kw:>6} {total_msg:>8}")
print("=" * 72)

if total_msg > 0:
    print(f"  /verilog 显式命中率:  {total_cmd}/{total_msg} = {total_cmd/total_msg*100:.1f}%")
    print(f"  关键词自动命中率:     {total_kw}/{total_msg} = {total_kw/total_msg*100:.1f}%")
    total_hits = total_cmd + total_kw
    known = 0
    for sid in stats:
        known += min(stats[sid]["cmd_calls"] + stats[sid]["keyword_hits"], stats[sid]["user_msgs"])
    print(f"  去重总覆盖率:         ~{known}/{total_msg} = {known/total_msg*100:.1f}%")
    print()
    print("  子规则关注度分布:")
    print(f"    规则1 复位与时钟:   {total_r1}")
    print(f"    规则3 case语句:     {total_r3}")
    print(f"    规则8 位宽值:       {total_r8w}")
    print(f"    规则8 声明分组:     {total_r8g}")
    print(f"    规则8 位宽范围:     {total_r8r}")
PYEOF

# ---- 单 session 详情模式 ----
else
    SESSION_ID="$1"
    JSONL_FILE="$PROJECT_DIR/${SESSION_ID}.jsonl"

    if [ ! -f "$JSONL_FILE" ]; then
        echo "错误: session 文件不存在: $JSONL_FILE"
        echo "可用 session:"
        ls "$PROJECT_DIR"/*.jsonl 2>/dev/null | while read f; do
            echo "  $(basename "$f" .jsonl)"
        done
        exit 1
    fi

    python3 << PYEOF
import json, sys

with open("$JSONL_FILE") as f:
    lines = f.readlines()

print("=" * 72)
print(f"  Session 详情: ${SESSION_ID[:20]}...")
print("=" * 72)

count = 0
for line in lines:
    try:
        d = json.loads(line)
    except:
        continue
    s = json.dumps(d)
    if "<command-message>verilog</command-message>" in s or \
       (d.get("type") == "user" and any(kw in str(d.get("message",{}).get("content","")).lower()
           for kw in ["verilog", "systemverilog", ".v", ".sv", "rtl", "fpga", "asic"])):
        count += 1
        content = str(d.get("message", {}).get("content", ""))[:120]
        print(f"\n[{count}] {d.get('type','?')}")
        print(f"    {content}...")
        if count >= 20:
            print(f"\n... 仅显示前 20 条，共更多条")
            break

print(f"\n总计: {count} 条 verilog 相关消息")
PYEOF
fi
