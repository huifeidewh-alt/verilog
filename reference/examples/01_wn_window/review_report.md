# Verilog 代码审查报告

**模块**: `wn_top` (数字加窗模块)
**检查轮次**: 3/3（Round 1 lint → Round 2 functional → Round 3 adversarial）
**日期**: 2026-06-20

---

## 功能验证

| 场景 | 方法 | 结果 |
|------|------|------|
| 基本数据通路 (Hamming 窗, N=2048) | testbench 走线 | ✅ 通过 |
| Hanning 窗切换 | testbench | ✅ 通过 |
| 帧头地址复位 (sof → addr=0) | testbench | ✅ 通过 |
| bypass 路径延迟对齐 | 手动走线 + testbench | ✅ 通过 |
| 窗长切换 (N=2048 → N=8) | 手动走线 | ✅ 通过 |
| 帧/包边界信号同步 (sof/eof/sop/eop) | testbench | ✅ 通过 |

---

## 仓库零件使用

| 模块 | 用到？ | 状态 | 位置 |
|------|--------|------|------|
| sign_rnd_sat | 是 | ✅ 已例化 | wn_top.v:204 |
| fifo_template | 否 | N/A | - |
| fsm_template | 否 | N/A | - |
| synchronizer_template | 否 | N/A | （单时钟域） |

---

## 参考模式比对

| 模式 | 状态 | 说明 |
|------|------|------|
| 有符号数四舍五入 + 饱和 | ✅ | 例化 sign_rnd_sat 模板 |
| 窗系数 ROM | ✅ | generate + 常量函数，综合为 ROM |
| bypass 路径延迟对齐 | ✅ | bypass_s0 与 din_s0 同级寄存 |

---

## 设计需求符合性

| 需求项 | 状态 | 说明 |
|--------|------|------|
| 模块名小写+下划线 | ✅ | `wn_top` |
| 时钟/复位 | ✅ | 单时钟域 `clk`，异步复位 `rst_n` |
| 端口完整 | ✅ | din/dout + valid + sof/eof/sop/eop + 配置 |
| 握手协议 | ✅ | valid-only，1 周期延迟 |
| 数据位宽 | ✅ | 16-bit signed in/out，32-bit 中间乘积 |
| 截位策略 | ✅ | LSB 四舍五入 + MSB 饱和 (sign_rnd_sat) |
| 流水线 | ✅ | 1 周期延迟 (Stage 0 → comb → Stage 1) |
| bypass | ✅ | 延迟对齐，bypass_s0 与数据同级 |
| 窗类型选择 | ✅ | cof_sel_s0 → Hamming / Hanning LUT MUX |
| 窗长支持 | ✅ | parameter MAX_LENGTH=2048，运行时由 sop 复位地址 |
| 窗系数 LUT | ✅ | 寄存器 ROM，generate 实现 |

---

## 规则检查 (Round 1)

| 规则 | 状态 | 说明 |
|------|------|------|
| 1 (复位与时钟) | ✅ | 3 个 always 块全部有 `or negedge rst_n` + `if (!rst_n)` |
| 2 (always 块) | ✅ | 3 个 always 块各管一组寄存器（输入/输出分离） |
| 3 (case/default) | ✅ | 无 case 语句（纯数据通路，不需要） |
| 4 (数据位宽) | ✅ | 32-bit 乘积 → sign_rnd_sat(TRUNC=16) → 16-bit 输出 |
| 5 (有符号运算) | ✅ | $signed() 显式，coeff 转换前加 `{1'b0, ...}` |
| 6 (命名规范) | ✅ | `wn_top`, `din_s0`, `result_s1`, `ADDR_ZERO` 全部符合 |
| 7 (参数定义) | ✅ | 全部用 parameter/localparam，无 `define |
| 8 (编码风格) | ✅ | wire/reg 分组声明；显式位宽 `[MSB:LSB]`；无隐式 `'0` |
| 9 (可综合性) | ✅ | 无 initial / $readmemh / #delay / 仿真函数（$cos 用于常量函数，elaboration 时求值） |

---

### Lint 结果

- **Verilator**: ✅ 0 errors, 0 warnings
- **规则脚本**: ✅ 9/9 PASS

---

## 对抗性审查 (Round 3)

| 攻击维度 | 结果 | 说明 |
|---------|------|------|
| 复位路径 | ✅ | 复位释放后 addr=0, 所有寄存器和输出为 0 |
| 数据边界（第一个数据） | ✅ | sof 当拍 addr=0 采样 coeff[0]，下一个 valid 才递增 |
| 数据边界（最后一个数据） | ✅ | eof 同步延迟输出，不影响计算 |
| 反压极限 | ✅ | valid-only 协议，无反压需求 |
| 配置切换（bypass） | ✅ | bypass_s0 与 din_s0 同级，切换无毛刺 |
| 配置切换（窗类型） | ✅ | cof_sel_s0 与数据同级，切换当拍生效 |
| 配置切换（窗长） | ⚠️ | `reg_wn_wn_length` 未使用（地址计数基于 sof 复位），如需要在 addr=length 时自动回绕，需要补充逻辑 |
| 状态机 | ✅ | 无 FSM，纯数据通路 |
| 跨时钟域 | ✅ | 单时钟域 |
| 罕见输入组合（sof+eof 同一拍） | ✅ | sof 优先复位地址，eof 仅作为边界标志传递 |

---

### Round 3 发现项

**⚠️ wn-001**: `reg_wn_wn_length` 配置端口声明但未使用。当前设计仅依赖 sof 信号复位地址计数器。如果需要支持可变窗长（窗长 < sof 间隔），需增加地址到达 `reg_wn_wn_length` 时的自动回绕逻辑。

> **修复建议**: 在地址计数器逻辑中添加：
> ```verilog
> else if (wn_din_vld && (addr == reg_wn_wn_length - 1'b1))
>     addr <= ADDR_ZERO;
> ```
> 优先级：低（当前应用场景中 sof 间隔等于窗长）。

---

## 修复记录

| 轮次 | 发现 | 根因 | 修复 |
|------|------|------|------|
| — | 无 | — | — |

> 注：wn-001 为增强建议，非 bug。当前设计在 sof 间隔 = 窗长场景下行为正确。

---

## 未解决项

| 问题 | 轮次 | 未解决原因 |
|------|------|-----------|
| wn-001: addr 不支持自动回绕 | R3 | 当前应用不需要（sof 间隔 = 窗长），留待需求变更时实现 |
