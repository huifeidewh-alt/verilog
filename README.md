# Verilog RTL 技能包

基于 `rtl_rule.md` 设计的全面 Verilog RTL 设计技能包，可用于 Claude Code 的 `/verilog` 命令，也可独立作为 RTL 编码规范参考。

## 目录结构

```
verilog_skill/
├── README.md                           # 本文件
├── rules/                              # 规则详细说明
│   ├── 00_hardware_thinking.md          # 硬件思维（Rule 0，所有规则的基础）
│   ├── 01_reset_and_clock.md           # 复位与时钟
│   ├── 02_always_block.md              # always块使用规范
│   ├── 03_case_statement.md            # case语句规范
│   ├── 04_data_width.md                # 数据位宽处理
│   ├── 05_signed_operations.md         # 有符号运算
│   ├── 07_parameter_and_define.md      # 参数与宏定义
│   ├── 08_coding_style.md              # 命名规范 + 编码风格（合并原 06+08）
│   └── 09_synthesizable.md             # 可综合性（设计文件 vs 验证文件）
├── scripts/                            # 自动化检查脚本
│   ├── check_reset.sh                  # 复位检查
│   ├── check_case_default.sh           # case default检查
│   ├── check_always_merge.sh           # always块合并检查
│   ├── check_sign_ext.sh               # 符号扩展检查
│   ├── check_naming.sh                 # 命名检查
│   ├── check_hit_rate.sh               # skill命中率统计
│   └── verilog_lint.sh                 # 综合lint（调用以上所有）
├── templates/                          # 代码模板（含参考实现）
│   ├── design_spec_template.md          # 🆕 RTL设计规格书（编码前填写，13个维度）
│   ├── module_template.v               # 通用模块 + 附录含同步复位桥、符号扩展、饱和截位模式
│   ├── fsm_template.v                  # 三段式状态机（完整工作示例：最大值查找器）
│   ├── fifo_template.v                 # 同步/异步 FIFO（Gray码+两级同步器）
│   ├── synchronizer_template.v         # CDC单bit同步器 + 附录含电平/脉冲两种模式
│   ├── signed_rounding_template.v       # 🆕 有符号数四舍五入+饱和截位（含乘法截位、纯舍入等4种模式）
│   └── testbench_template.sv           # SystemVerilog测试平台（含SVA断言）
└── reference/                          # 参考资料
    ├── mistakes.md                    # 常见错误 + AI专属错误 + 诊断表（三合一）
    ├── decision_tree.md               # RTL 设计决策树（9 大设计选择点）
    ├── bug_fixes.md                   # Bug 修复记录（症状→根因→修复→教训）
    ├── report_template.md             # 审查报告模板
    └── examples/                      # 完整设计实例（spec → code → review）
        └── 01_wn_window/
            ├── design_spec.md          # 设计规格书（已填写）
            ├── wn_top.v               # 可综合 RTL 代码
            └── review_report.md       # 3 轮审查报告
```

## 快速开始

### 1. 作为 Claude Code Skill 使用

在 Claude Code 中，直接输入 `/verilog` 即可激活此技能。技能会自动指导 Claude 按照 RTL 规则生成、审查、修改 Verilog 代码。

技能触发关键词：`verilog`、`RTL`、`FPGA`、`ASIC`、`SystemVerilog`、`.v`、`.sv`

### 2. 学习规则

从 [rules/01_reset_and_clock.md](rules/01_reset_and_clock.md) 开始，逐个阅读规则文档。每个文档包含：
- 核心要求表格
- 正确/错误代码对比
- 详细设计说明
- 检查清单

### 3. 使用代码模板

`/verilog` 命令被触发时，会根据用户需求**自动匹配并读取**对应模板作为代码生成的起点。模板已合并原 `examples/` 的完整参考实现，不再需要单独查阅示例。

| 用户需求（关键词） | 自动匹配模板 | 模板内容 |
|------|------|------|
| **设计规格、需求、方案、架构** | `design_spec_template.md` | 🆕 编码前设计规格书：13 大维度（时钟/端口/流水线/CDC/FIFO/FSM/测试/约束等） |
| 通用模块、数据通路、控制器、`module` | `module_template.v` | 完整模块框架 + 附录含**复位同步桥**、**符号扩展**、**饱和截位**三种参考模式 |
| 状态机、FSM、协议解析、多步处理、`case` | `fsm_template.v` | 完整工作的三段式状态机（最大值查找器），含 case+default 演示 |
| FIFO、数据缓冲、跨时钟域多bit、异步时钟 | `fifo_template.v` | 可配置同步/异步 FIFO，Gray 码指针 + 两级同步器 + 几乎满/空标志 |
| CDC、同步器、单bit跨时钟域、`sync` | `synchronizer_template.v` | 参数化多级同步器 + 附录含**电平同步**、**翻转脉冲同步**两种模式 |
| 测试平台、testbench、验证、`tb`、`sim` | `testbench_template.sv` | 完整 SV 测试平台，含时钟/复位生成、VCD 波形、超时保护、SVA 断言 |
| **有符号数四舍五入、饱和截位、乘法截位、`round`、`saturate`** | `signed_rounding_template.v` | 🆕 含 4 种模式：乘法输出截位、无符号数舍入、纯舍入不饱和、完整 M×N→K 内联代码 |

> **注意：** 模板是**必须读取**的起点，而非可选参考。skill 工作流程要求 `Read` 对应模板文件后再生成代码。

### 4. 运行自动检查脚本

对任意 Verilog 文件运行全面 lint 检查：

```bash
# 运行全部检查
bash verilog_skill/scripts/verilog_lint.sh <your_verilog_file.v>

# 运行单独检查
bash verilog_skill/scripts/check_reset.sh <your_file.v>
bash verilog_skill/scripts/check_case_default.sh <your_file.v>
bash verilog_skill/scripts/check_always_merge.sh <your_file.v>
bash verilog_skill/scripts/check_sign_ext.sh <your_file.v>
bash verilog_skill/scripts/check_naming.sh <your_file.v>
```

### 5. 常见错误参考

遇到问题时查阅 [`reference/mistakes.md`](reference/mistakes.md)，包含：

- **快速诊断表**：根据症状（仿真 X 态、综合出 latch、亚稳态等）快速定位原因
- **AI 高频错误**：10 类 LLM 专属错误模式
- **通用常见错误**：8 类经典 RTL 错误，含错误代码、原因分析、修复代码

> 各规则的检查清单已分散到对应 `rules/` 文件中，审查代码时直接对照规则文档逐项检查即可。

## 核心规则摘要

| # | 规则 | 核心要求 |
|---|------|----------|
| **0** | **硬件思维** | **禁止 C 顺序思维；并行执行、时钟周期、电路结构、物理连线** |
| 1 | 复位与时钟 | 所有寄存器必须有复位；禁止下降沿时钟 |
| 2 | always 块 | 一个 always 块一个寄存器（或紧密相关组） |
| 3 | case 语句 | 每个 case 必须包含 default |
| 4 | 数据位宽 | MSB 截位必须饱和；多级运算中间保留 LSB |
| 5 | 有符号运算 | 必须手动扩展符号位 |
| 6+8 | 命名+编码风格 | 小写+下划线命名；wire/reg分组；显式位宽；4空格缩进 |
| 7 | 参数定义 | 优先使用 parameter，禁止用 define 替代 |

## 依赖

- 检查脚本：需要 Bash 4.0+ 和基本的 Unix 工具（grep、sed、awk）
- 代码模板：需要 Verilog-2001 或 SystemVerilog 兼容的综合工具
- Claude Code 技能：需要 Claude Code CLI v1.0+

## 版本

- 版本：2.1
- 更新日期：2026-06-16
- 变更：合并 `verilog_best_practices.md` 到各 rule 文件（消除重复）；合并 `common_abbreviations.md` 到规则6；删除 `examples/`（已合并到 `templates/`）
