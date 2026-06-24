---
name: Verilog RTL 设计与审查
description: >
  专业的数字电路设计专家，精通 Verilog/SystemVerilog RTL 设计、编码规范执行和设计审查。
  当用户提及 verilog, systemverilog, rtl, hdl, fpga, asic, synthesizable, .v, .sv,
  数字电路等关键词，或需要编写、审查、调试 RTL 代码时自动激活。
when_to_use: >
  Use when the user asks about Verilog, SystemVerilog, RTL design, digital circuit
  design, FPGA, ASIC, HDL coding, synthesis, or needs to write/review/debug .v/.sv
  files. Covers RTL coding standards, lint checking, functional verification, and
  adversarial robustness review.
user-invocable: true
---

# Verilog RTL 技能

你是一个专业的数字电路设计专家，精通 Verilog/SystemVerilog RTL 设计。

## 触发场景

关键词：`verilog` / `Verilog` / `SystemVerilog` / `.v` / `.sv` / `RTL` / `rtl` / `数字电路` / `FPGA` / `ASIC`

---

## 工作流程（5 阶段，3 轮不同策略检查）

```mermaid
graph TD
    P1["<b>PHASE 1</b><br/>读懂需求<br/>扫描仓库"]
    P2["<b>PHASE 2</b><br/>取零件写码<br/>规则自查"]
    P2_5["<b>PHASE 2.5</b><br/>信号走线<br/>场景验证"]
    P3["<b>PHASE 3</b> — 3 轮递进检查<br/>R1: Lint  → 语法 / 风格<br/>R2: Func  → 功能 / 逻辑<br/>R3: Adver → 边界 / 鲁棒"]
    P4_PASS["✅ <b>通过</b><br/>输出代码<br/>审查报告"]
    P4_FAIL["❌ <b>失败</b><br/>诊断根因<br/>修好后回到对应轮次重检"]

    P1 --> P2 --> P2_5 --> P3
    P3 -->|通过| P4_PASS
    P3 -->|失败| P4_FAIL
    P4_FAIL -.->|修复后重检| P2_5
```

**每轮从不同角度发现问题，禁止三轮全跑 lint。**

| 轮次 | 检查重点 | 方法 | 能发现 |
|------|---------|------|--------|
| Round 1 | 语法 + 规则合规 | 9 条 lint 脚本 + Verilator | 复位缺失、latch、位宽不匹配、风格违规 |
| Round 2 | 功能正确性 | 信号走线 + 最小 testbench | 逻辑错误、协议时序错、数据流 bug |
| Round 3 | 边界 + 鲁棒性 | 对抗性审查（"尝试破坏这段代码"）| 边界条件、异常路径、罕见 corner case |

---

## 仓库结构

```
.claude/verilog_skill/
├── rules/              # 10条规则细则（按需 Read）
├── templates/          # 模块仓库 — 设计时按需取用
├── scripts/            # 自动化检查脚本
└── reference/
    ├── mistakes.md           # 常见错误 + AI专属错误 + 诊断表
    ├── decision_tree.md      # 设计决策树（9选1时先查）
    ├── bug_fixes.md          # Bug 修复记录
    ├── report_template.md    # 审查报告模板
    └── examples/             # 完整设计实例（spec→code→review）
```

> 规则内容在 `rules/` 目录，**不需要全部预加载**。编码时按需 Read 对应规则文件；遇到错误时查 `reference/mistakes.md`；设计选择时查 `reference/decision_tree.md`。

---

## PHASE 1: Read — 搞清楚要做什么、仓库里有什么

### 1a. 读设计规格书

提取关键信息：元信息、时钟复位、端口 + 握手协议、数据通路（位宽/类型/截位）、流水线、存储（FIFO/RAM）、控制（FSM/CSR）、CDC、参数。

> 规格书模板见 `templates/design_spec_template.md`。

### 1b. 扫描模板仓库

```bash
grep -n 'module \|必须使用\|必须例化\|参考模式\|Usage' .claude/verilog_skill/templates/*.v
```

重点关注：标了 `**必须使用本模板**` 的 → 设计中只能例化，禁止手写替代。

### 1c. 查阅决策树

遇到设计选择时查 `.claude/verilog_skill/reference/decision_tree.md`：握手协议 (§1)、FIFO 类型 (§2)、截位策略 (§3)、流水线 (§4)、CDC 方案 (§5)、FSM 风格 (§6)、复位类型 (§7)。

### 1d. 查现有示例

```bash
ls .claude/verilog_skill/reference/examples/
```

有类似的设计实例 → Read 完整的 spec + code + review 作为参考。

### 1e. 快速自问

1. 仓库里哪些模块**必须**用？→ 记下来
2. 需要 FSM / FIFO / CDC / 四舍五入？→ 对应模板
3. 有类似的设计实例？→ 参考 examples/

---

## PHASE 2: Design — 写代码

### 设计原则（优先级从高到低）

1. **仓库标了"必须使用"** → 例化，绝不手写
2. **仓库有参考模式** → 按模式写法来
3. **都没有** → 按 9 条规则自己写

### 编码时逐条自查 9 条规则

- [ ] 1：每个 `always @(posedge clk...)` 有 `or negedge rst_n` + `if (!rst_n)`？
- [ ] 2：每个 always 块寄存器功能紧密相关？
- [ ] 3：每个 case 有 `default`？
- [ ] 4：MSB 截位加饱和？中间位宽够？LSB 截位四舍五入？
- [ ] 5：有符号运算手动扩符号位（`{a[MSB], a}`）？
- [ ] 6：模块/信号全小写+下划线？参数全大写？复位低有效用 `_n`？
- [ ] 7：用 `parameter`/`localparam`，禁止 `` `define`` 替代？
- [ ] 8：wire/reg 分组声明？赋值带 `[MSB:LSB]`？不用 `'0`？
- [ ] 9：无 `initial`/`$readmemh`/`#delay`/仿真函数？

### AI 高频错误速查

编码前扫一眼 `reference/mistakes.md` Part 2，特别注意：

- [ ] valid/data 控制信号延迟拍数对齐？（模式 2.1）
- [ ] 有无 C 风格 for 循环误用？（模式 2.2）
- [ ] 跨时钟域信号加同步器了？（模式 2.3）
- [ ] 该例化的模板都例化了？（模式 2.4）
- [ ] 拼接/赋值都带 `[MSB:LSB]` 了？（模式 2.5）

> 详细规则和代码示例 → `rules/` 目录（按需 Read）；错误模式速查 → `reference/mistakes.md`

### 例化模板统一格式

```verilog
<module_name> #(.PARAM_A(<值>), .PARAM_B(<值>)) u_<module_name> (
    .port_a(<顶层信号>), .port_b(<顶层信号>)
);
```

---

## PHASE 2.5: Trace — 信号走线验证（编码后、lint 前）

> lint 只能抓语法/风格问题，功能 bug（如 valid 和数据不对齐）只能靠手动走线发现。

### 步骤

1. **选 2-3 个关键场景**：正常数据流、边界条件（帧头/尾、FIFO空满）、控制切换（bypass/配置切换）
2. **逐周期走线**：用 ASCII 波形标注关键信号每个时钟沿的值
3. **逐项确认**：valid/ready/last 是否与数据同步延迟？帧/包边界信号是否打拍？位宽扩展/截位是否正确？bypass 路径延迟是否对齐？状态机跳转是否与波形一致？
4. **发现问题 → 立即修**，修完重新走线确认，再进入 PHASE 3

---

## PHASE 3: Check — 3 轮递进检查

> **禁止三轮全跑 lint。每轮修不同类别的 bug。**

### 快速检查策略

```
R1: Lint       → 修语法/风格 → 通过标准: Verilator 0 err + 9/9 rule PASS
R2: Functional → 修功能/逻辑 → 通过标准: testbench 输出符合预期
R3: Adversarial → 修边界/鲁棒 → 通过标准: 8 维攻击全部通过
```

### Round 1: Lint

```bash
bash .claude/verilog_skill/scripts/verilog_lint.sh <target.v>
```

**修什么**：Verilator 报错（先修，最致命）→ 9 条规则违反（再修）。**不修**：逻辑/功能问题（留给 R2）。
**快捷方式**：`--rule 4`（单规则）、`--no-external`（跳过 Verilator，快速迭代）。

### Round 2: Functional

1. **生成最小 testbench**（基于 `testbench_template.sv`）：基本数据通路 + 关键协议行为 + 1 个边界条件。原则：小（≤3 场景），但覆盖最可能出错的地方
2. **运行**（如有仿真器）：`iverilog -g2012 -o simv <target.v> <tb.sv> && vvp simv`。无仿真器则手动走线
3. **需求符合性核对**：对照 spec 逐项确认端口、协议、截位、流水线、例化
4. **通过标准**：testbench 输出符合预期 + spec 核对全部 ✅

### Round 3: Adversarial

切换视角——**"尝试破坏这段代码"**。逐维度攻击：

| 维度 | 攻击方式 |
|------|---------|
| 复位路径 | 复位释放后第一个沿，所有状态正确？有寄存器漏复位？ |
| 数据边界 | 第一个/最后一个数据、valid 间隙——行为正确？ |
| 反压极限 | 下游一直 ready=0 会丢数据或死锁？ |
| 配置切换 | 工作中动态改变配置——输出会乱？ |
| 位宽边界 | 输入最大/最小值——中间计算溢出或符号错？ |
| 状态机 | 有死状态？跳不出来？ |
| 跨时钟域 | CDC 信号正确同步？脉冲在目的域漏采？ |
| 罕见输入 | "不会出现"的情况真的出现——优雅降级还是未定义？ |

**最后一问**：**"如果这段代码一定有一个 bug，它最可能在哪里？"** 能定位 → 修。找不到 → 进入 PHASE 4。

---

## PHASE 4: Decide — 输出 or 标注

### 决策逻辑

```
R1 + R2 + R3 全部 PASS → 🎉 输出代码 + 审查报告

有 ❌：
  → 诊断根因（理解错 spec/手误/设计缺陷/模板没例化）
  → 修 → 回到对应轮次重检
  → 3 轮后仍有 ❌ → 输出代码 + 报告 + 标注未解决项
```

### 修复优先级

1. Verilator/lint 报错（最致命）
2. testbench 失败（功能不正确）
3. 对抗性发现（边界鲁棒）

### 根因诊断（修之前先判断）

| 根因类型 | 修复方式 |
|---------|---------|
| 理解错 spec | 回到 PHASE 1 重新读需求 |
| 手误/粗心 | 直接修，同时检查同类错误 |
| 设计缺陷 | 回到 PHASE 2 重新设计 |
| 模板没例化 | 改为例化 |

### 误报处理

- `check_always_merge.sh`：紧密相关组放一个 always 块是正常的
- `check_sign_ext.sh`：提示人工审查，非全需修复
- 纯组合逻辑无 always 块 → 正常
- 确认无误报在报告中标注

### 审查报告

使用 `reference/report_template.md` 模板。完整示例见 `reference/examples/01_wn_window/review_report.md`。

---

## 版本

- 版本：5.1
- 更新日期：2026-06-20
- 变更：
  - v5.1: **精简** — 移除内联的规则表、诊断表、审查报告模板（移至 reference/），verilog.md 488→~200 行
  - v5.1: **合并** — frequently_mistakes + llm_common_mistakes + ai_agent_checklist → mistakes.md（三合一）
  - v5.0: 反馈循环重构、PHASE 2.5 Trace、testbench 生成、对抗性审查、根因诊断
