# RTL 设计规格书

> 填表说明：`[ ]` 为选项框（填 `x` 选中），`___` 为填写区。标注 `(必填)` 的项必须在编码前确定。

---

## 0. 硬件思维热身 (必读)

> 填表前先读 [规则 0：硬件思维](../../rules/00_hardware_thinking.md)，确保切换到硬件视角。

用**硬件语言**描述你的设计（不出现"先...再..."的 C 风格描述）：

```
一个基于 Radix-2 DIF (Decimation-In-Frequency) 的全流水线 FFT 处理器。

数据流：AXI-Stream 输入 → N-point 输入缓冲（处理 bit-reversal 或自然序输入）→
log2(N) 级流水线 Radix-2 Butterfly 级联 → 每级之间用 delay-line SRAM 做数据重排 →
可选溢出检测/缩放 → AXI-Stream 输出。

每级 Butterfly 包含：复数乘法器（数据 × 旋转因子）+ 复数加法器 + 复数减法器。
旋转因子 ROM 存储预计算的 W_N^k 值（实部 + 虚部），
每级索引由全局 stage_counter 驱动。

控制通路：一个主 FSM 控制 frame 接收/处理/输出三阶段，
每级流水线内部由 valid 令牌推动，无独立 FSM。
```

画一个简单的电路框图（寄存器→组合逻辑→寄存器→输出）：

```
                    ┌──────────────────────────────────────────────────────┐
                    │               fft_radix2_top                          │
                    │                                                      │
  s_axis_tdata  ──►│ ┌──────────┐   ┌──────┐   ┌──────┐       ┌──────┐   │
  s_axis_tvalid ──►│ │  Input   │   │Stage │   │Stage │       │Stage │   │
  s_axis_tlast  ──►│ │  Buffer  │──►│  0   │──►│  1   │─ ... ─►│ S-1  │──►│ m_axis_tdata
  s_axis_tready ◄──│ │ (Reorder)│   │BF+ROM│   │BF+ROM│       │BF+ROM│   │──► m_axis_tvalid
                    │ └──────────┘   └──┬───┘   └──┬───┘       └──┬───┘   │──► m_axis_tlast
                    │                   │   SRAM   │   SRAM       │ SRAM   │◄── m_axis_tready
                    │                   │  delay   │  delay       │ delay  │
                    │                   └──────────┘──────────────┘        │
                    │                                                      │
                    │   ┌──────────┐   ┌──────────┐                       │
                    │   │ Twiddle  │   │  Master  │                       │
                    │   │  ROM     │   │   FSM    │                       │
                    │   │(N/2 x 2C)│   │(frame ctrl)                      │
                    │   └──────────┘   └──────────┘                       │
                    └──────────────────────────────────────────────────────┘

  关键数据通路：
  输入 → [Reorder Buffer] → [BF Stage 0] → [SRAM Delay] → [BF Stage 1] → ... → [BF Stage S-1] → 输出

  每级 Butterfly 内部 (Radix-2 DIF):
  ┌─────────┐
  │  x0 ────┤  ┌─────┐    ┌─────┐
  │         ├──┤  +  ├────┤     ├──► X0 = x0 + x1
  │  x1 ──┬─┤  └─────┘    │ REG │
  │       │ │             │     ├──► X1 = (x0 - x1) × W_N^k
  │       │ │  ┌───┐ ┌───┐└─────┘
  │       └─┤──┤ - ├─┤ × ├──┐
  │         │  └───┘ └─┬─┘  │
  │  W_N^k──┤           │    │
  │         └───────────┘    │
  └──────────────────────────┘
```

---

## 1. 模块元信息 (必填)

| 字段 | 填写 |
|------|------|
| 文件类型 (必填) | `[x] 设计文件 (可综合)    [ ] 验证文件 (testbench/仿真)` |
| 模块名 | `fft_radix2_top`（小写+下划线） |
| 作者 | `xiaotangli` |
| 日期 | `2026-06-24` |
| 版本 | `v1.0` |
| 功能简述 (必填) | `Radix-2 DIF 全流水线 FFT 处理器，支持 8~4096 点变换`（一句话说清楚这个模块做什么） |
| 参考文档 | `Xilinx PG109 Fast Fourier Transform v9.1 LogiCORE IP` / `Cooley-Tukey FFT algorithm` / `Oppenheim & Schafer Discrete-Time Signal Processing Ch.9` |

### 功能详细描述 (必填)

```
功能：
实现基于 Radix-2 Decimation-In-Frequency (DIF) 的流水线 FFT 处理器。

核心特性（对标 Xilinx FFT IP 子集）：
  - 变换长度：支持 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096 点
  - 数据格式：有符号定点复数 (实部+虚部各 16bit)，补码
  - 旋转因子：有符号定点复数 (实部+虚部各 16bit)，补码，预计算 ROM
  - 架构：Pipelined Streaming I/O（全流水线，每周期可输入/输出一个复数样本）
  - 输入顺序：自然序 (Natural Order)
  - 输出顺序：自然序或比特反转序 (由 parameter 控制)
  - 缩放策略：每级固定右移 1bit（1/N 总缩放）或 块浮点 (Block Floating Point, 可选)
  - 前向/反向变换可选 (由输入端口控制，反向变换符号取反 + 不除 N)

流水线架构：
  - 共 S = log2(N) 级，每级一个 Radix-2 Butterfly
  - 级间 SRAM Delay Line：每级延迟 N/(2^{s+1}) 个周期 (s 为当前级索引)
  - 总延迟 (latency) = N 周期（输入满一帧所需时间，流水线延迟 ≈ N cycles）
  - 吞吐率 = 1 sample/clock（在 frame 有效期间）

帧结构：
  - 一帧 = N 个连续复数样本
  - 帧边界由 s_axis_tlast 标记
  - 帧与帧之间可以无间隔（连续流）或有间隔（间歇流）
  - 输出帧同样由 m_axis_tlast 标记帧边界

控制接口：
  - fft_length[3:0]：运行时配置 FFT 长度
  - fft_fwd_inv：前向/反向变换选择 (1=forward, 0=inverse)
  - 配置只在帧边界生效（s_axis_tlast=1 时锁存新配置）
```

---

## 2. 时钟与复位 (必填)

### 时钟域

| 时钟名 | 频率 | 来源 | 说明 |
|--------|------|------|------|
| `clk` | `200 MHz` (典型) | 外部晶振 / PLL / 上级模块 | 所有逻辑共享此时钟 |

- [x] 单时钟域（所有逻辑同一个时钟）
- [ ] 多时钟域（存在跨时钟域 CDC）
- [ ] 时钟域数量：`___`

### 复位

| 复位名 | 类型 | 时钟域 | 说明 |
|--------|------|--------|------|
| `rst_n` | 异步复位，同步释放 | `clk` | 低有效，内部做复位同步桥 |

- [x] 异步复位（`always @(posedge clk or negedge rst_n)`）
- [ ] 同步复位（`always @(posedge clk)`）
- [x] 需要复位同步桥（外部异步复位 → 内部同步释放，推荐使用 synchronizer_template.v）
- [ ] 上电复位 (POR) 需求
- [ ] 软件复位需求

---

## 3. 输入输出端口 (必填)

### 端口总览

| 端口名 | 方向 | 位宽 | 所属时钟域 | 说明 |
|--------|------|------|-----------|------|
| `clk` | input | 1 | - | 系统时钟 |
| `rst_n` | input | 1 | `clk` (异步) | 系统复位，低有效 |
| `s_axis_tdata` | input | `2*DATA_WIDTH` | `clk` | 输入复数：高半段=虚部(Q), 低半段=实部(I)，均为有符号补码 |
| `s_axis_tvalid` | input | 1 | `clk` | 输入数据有效标志 |
| `s_axis_tlast` | input | 1 | `clk` | 输入帧结束标志（一帧最后一个样本时拉高） |
| `s_axis_tready` | output | 1 | `clk` | 模块准备好接收数据（反压信号） |
| `fft_length` | input | 4 | `clk` | FFT 长度配置：0=8, 1=16, ..., 9=4096 (值为 log2(N)-3) |
| `fft_fwd_inv` | input | 1 | `clk` | 1=前向 FFT, 0=反向 IFFT |
| `fft_cfg_valid` | input | 1 | `clk` | 配置有效脉冲，锁存 fft_length 和 fft_fwd_inv（在帧边界锁存） |
| `m_axis_tdata` | output | `2*DATA_WIDTH` | `clk` | 输出复数：高半段=虚部(Q), 低半段=实部(I) |
| `m_axis_tvalid` | output | 1 | `clk` | 输出数据有效标志 |
| `m_axis_tlast` | output | 1 | `clk` | 输出帧结束标志 |
| `m_axis_tready` | input | 1 | `clk` | 下游准备好接收数据 |
| `event_frame_start` | output | 1 | `clk` | 帧处理开始（脉冲，用于状态观测） |
| `event_frame_end` | output | 1 | `clk` | 帧处理结束（脉冲） |
| `event_overflow` | output | 1 | `clk` | 溢出标志（块浮点模式下，某级数据溢出时拉高） |

### 输入端口详细时序

| 端口名 | 有效条件 | 速率 | 说明 |
|--------|---------|------|------|
| `s_axis_tdata` | `s_axis_tvalid=1 && s_axis_tready=1` 时有效 | 连续流中每周期 1 笔 | 帧内连续发送 N 个复数样本 |
| `s_axis_tlast` | 与帧内最后一个数据同时有效 | 每帧一次 | 必须与最后一个数据周期对齐 |
| `fft_length` | 任意时刻可变化，在 `fft_cfg_valid=1` 且 `s_axis_tlast=1` 时锁存 | 帧间更新 | 下一帧生效 |
| `fft_fwd_inv` | 同上 | 帧间更新 | 下一帧生效 |
| `fft_cfg_valid` | 脉冲信号，持续 1 个周期 | 配置时 | 配合帧边界使用 |

### 输出端口详细时序

| 端口名 | 有效条件 | 速率 | 说明 |
|--------|---------|------|------|
| `m_axis_tdata` | `m_axis_tvalid=1 && m_axis_tready=1` 时有效 | 每周期 1 笔 | 流水线输出，延迟 ≈ N cycles |
| `m_axis_tlast` | 与帧内最后一个输出数据同时有效 | 每帧一次 | 输出帧边界标志，与数据对齐 |
| `event_overflow` | 任意时钟周期 | 按需 | 溢出发生时拉高，保持到帧结束 |

### 握手协议

- [ ] 无握手（纯组合逻辑或固定延迟输出）
- [ ] valid-only（上游只管发，不管下游能不能收）
- [x] valid-ready（标准双向握手，反压支持）
- [x] AXI-Stream（含 tvalid/tready/tlast，参考 AXI4-Stream 协议）
- [ ] AXI4-Full（含 aw/w/b/ar/r 五通道）
- [ ] AXI4-Lite
- [ ] APB / AHB
- [ ] 自定义协议：`___`

**AXI-Stream 行为**：
- 当 `m_axis_tready=0` 时，输出流水线暂停（stall），内部所有级保持状态
- 当 `s_axis_tready=0` 时，上游不应发送数据（标准反压）
- `s_axis_tready` 在模块处于 IDLE 或可接收新数据时拉高
- 帧与帧之间若无间隔：连续两帧的 tlast 之间刚好差 N 个周期

---

## 4. 数据通路设计 (必填)

### 数据位宽

| 阶段 | 位宽 | 说明 |
|------|------|------|
| 输入 | `16 bit I + 16 bit Q = 32 bit` | 有符号补码，实部+虚部各 16bit |
| Butterfly 加法 | `17 bit (扩展 1bit 防溢出)` | a+b 可能进位，扩展 1bit |
| Butterfly 减法 | `17 bit` | a-b，扩展 1bit |
| 乘法器输出 | `17+16-1 = 32 bit` | (17bit 数据) × (16bit 旋转因子)，需截位 |
| 截位后 (每级) | `16 bit` | LSB 截位 + 四舍五入，右移 1bit |
| 级间 SRAM | `32 bit (16+16)` | 存储截位后的复数值 |
| 输出 | `16 bit I + 16 bit Q = 32 bit` | 最终输出，位宽与输入一致 |

- [ ] 位宽全程不变
- [x] 中间扩展位宽（加法/乘法防溢出）
- [x] 中间截位（需注明截位策略）
- [ ] 输入输出位宽不同

**位宽参数化定义**：
```
parameter DATA_WIDTH    = 16,  // 输入实部/虚部位宽
parameter TWID_WIDTH    = 16,  // 旋转因子实部/虚部位宽
parameter MULT_WIDTH    = DATA_WIDTH + TWID_WIDTH,  // 乘法器输出位宽
parameter BF_SUM_WIDTH  = DATA_WIDTH + 1,           // Butterfly 加法位宽
parameter STAGE_OUT_WIDTH = DATA_WIDTH              // 每级输出位宽
```

### 数值类型

- [ ] 全部无符号数
- [x] 全部有符号数（补码）
- [ ] 有符号/无符号混合（需注明转换点：`___`）

**数据格式**：
- 输入/输出/旋转因子均使用有符号定点 Q15 格式（1bit 符号 + 15bit 小数）
- 数值范围：[-1, 1-2^{-15}] (即 -32768/32768 ~ 32767/32768)
- 内部运算保持全精度，截位发生在每级 Butterfly 输出处

### 截位/饱和策略

- [ ] 不截位（位宽已覆盖所有可能值）
- [x] MSB 截位 + 饱和（正向溢出→最大值，负向溢出→最小值）
- [ ] MSB 截位 + 回绕（溢出丢弃高位，自然回绕）
- [x] LSB 截位 + 四舍五入
- [ ] LSB 截位 + 直接丢弃（截断）
- [ ] 其他：`___`

**缩放模式**（由 parameter `SCALING_MODE` 选择）：

| 模式 | 描述 | 噪声性能 | 溢出风险 |
|------|------|---------|---------|
| `SCALING_MODE = 0` (Unscaled) | 不做缩放，保留全精度，输出位宽会随 log2(N) 增长（不可用于固定位宽输出） | 最佳 SNR | 高（每级加法扩展 1bit） |
| `SCALING_MODE = 1` (Fixed Scaling) | 每级固定右移 1bit（除以 2），总缩放 1/N | 中等 SNR | 无溢出 |
| `SCALING_MODE = 2` (Block FP) | 每级检测溢出，无溢出则不缩放，有溢出则整帧右移 1bit | 良好 SNR | 可控，输出 event_overflow |

**默认采用 SCALING_MODE = 1 (Fixed Scaling)，最鲁棒。**

每级截位/缩放步骤：
1. Butterfly 输出为 17bit
2. 右移 1bit (算术右移 → 除以 2) → 16bit
3. 移出 LSB: 四舍五入 (round half up): `result = (data[16:1]) + data[0]`
4. 饱和检测：若移位后最高两位不同 (溢出)，则饱和到最大正/负值

---

## 5. 流水线与时序 (必填)

### 流水线

| 字段 | 填写 |
|------|------|
| 是否流水线 | [x] 是 [ ] 否 |
| 流水线级数 | `S = log2(N)` 级（由 FFT 长度决定：8→3级, 16→4级, ..., 4096→12级） |
| 每级延迟 | `N/(2^{s+1})` cycle（s=0,1,...,S-1，每级内部延迟不同） |
| 总延迟 (latency) | 约 `N` cycle（从第一个输入到第一个输出，含流水线填充时间） |
| 吞吐率 (throughput) | `1` data/cycle（帧内连续数据速率） |
| 初始化延迟 | `2` cycle（从复位释放到可接收数据） |

**流水线时间图（以 N=8 为例，3 级流水线）**：

```
cycle:   0   1   2   3   4   5   6   7   8   9  10  11  12  13  14  15
in[0:7]: D0  D1  D2  D3  D4  D5  D6  D7  --  --  --  --  --  --  --  --
Stage 0: --  --  B0  B1  B2  B3  B4  B5  B6  B7  --  --  --  --  --  --
Stage 1: --  --  --  --  B0  B1  B2  B3  B4  B5  B6  B7  --  --  --  --
Stage 2: --  --  --  --  --  --  B0  B1  B2  B3  B4  B5  B6  B7  --  --
out[0:7]:--  --  --  --  --  --  --  X0  X1  X2  X3  X4  X5  X6  X7  --
                                                                  └─ tlast
```

- 总延迟 = 7 cycles (= N-1，从 D0 进入到 X0 输出)
- 帧间隔：可无缝衔接（下一帧 D0' 在 cycle 8 输入）

### 数据流模式

- [x] 连续流（数据每个周期都有效，一帧内 N 个连续数据）
- [x] 间歇流（帧与帧之间允许空闲间隔）
- [ ] 突发流（burst，一段连续后长时间空闲）
- [x] 固定帧长（每帧 `N` 个数据，N 由 fft_length 决定）
- [ ] 可变帧长（同一配置下帧长可变）

### 反压 (Backpressure) 策略

- [ ] 无反压（下游永远能接收）
- [x] 上游反压（输出 ready=0 时，反压到输入，整条流水线 stall）
- [ ] 丢弃（下游忙时丢弃新数据）
- [ ] 缓冲（FIFO 吸收峰值，深度 `___`）

**反压行为**：
- m_axis_tready=0 → 所有流水线级保持当前状态 → s_axis_tready=0
- 反压期间：所有寄存器冻结，SRAM 地址不递增
- 反压释放后：正常继续，数据无丢失
- 输入侧 FIFO：无需额外 FIFO（流水线本身即缓冲）

---

## 6. 存储与缓冲

### FIFO

无需独立 FIFO。

### RAM

| RAM 名称 | 类型 | 位宽 | 深度 | 端口数 | 时钟域 | 用途 |
|-----------|------|------|------|--------|--------|------|
| `twiddle_rom` | 块RAM (BRAM) | `2*TWID_WIDTH = 32` | `N_MAX/2 = 2048` | 单口 ROM | `clk` | 存储 N_MAX 点对应的旋转因子 W_N^k (k=0..N/2-1)，实部虚部各 16bit |
| `stage_delay_sram_S0` | 块RAM / 分布式RAM | `2*STAGE_OUT_WIDTH = 32` | `N_MAX/2 = 2048` | 双口 (1R1W) | `clk` | 第 0 级 delay line：延迟 N/2 cycles |
| `stage_delay_sram_S1` | 块RAM / 分布式RAM | `32` | `N_MAX/4 = 1024` | 双口 (1R1W) | `clk` | 第 1 级 delay line：延迟 N/4 cycles |
| ... (共 S-1 级) | ... | ... | ... | ... | ... | 级间 delay line |
| `stage_delay_sram_Smax` | 分布式RAM | `32` | `2` | 双口 (1R1W) | `clk` | 最后一级 delay line：延迟 2 cycles |

**SRAM Delay Line 设计**：
- 每级 delay line 深度 = N/(2^{s+1})，s 为当前级索引 (0..S-1)
- 使用简单双口 RAM (写端口 + 读端口)，深度较小时用寄存器阵列 (distributed RAM)
- 深度 > 64 时综合为 BRAM (节省 LUT)
- 实现方式：计数器驱动写地址，读地址 = (写地址 - delay + 深度) mod 深度
- delay = N/(2^{s+1})

- [ ] 需要初始化文件（COE/MIF）：旋转因子 ROM 需要 COE 初始化
- [ ] 需要 ECC 纠错

### 其他存储

- [x] 寄存器组（输入 reorder buffer 寄存器组，深度 N_MAX，用于自然序→比特反转序映射）
- [x] 移位寄存器（每级 pipeline 寄存器打拍，1~4 拍）

---

## 7. 控制通路

### 状态机 (FSM)

- [ ] 无状态机（纯数据通路）
- [x] 有状态机

| FSM 名称 | 状态数 | 编码方式 | 风格 | 说明 |
|----------|--------|----------|------|------|
| `fft_ctrl_fsm` | 3 | 独热码 (one-hot) | 三段式 | 帧级主控 FSM |

**状态列表：**

| 状态名 (localparam) | 描述 | 跳转条件 |
|---------------------|------|----------|
| `S_IDLE` | 空闲，等待帧开始 | `s_axis_tvalid=1` → `S_PROC` |
| `S_PROC` | 处理当前帧（接收输入+流水线处理） | 输入计数器到达 N-1 (收到 tlast) → `S_FLUSH` |
| `S_FLUSH` | 排空流水线（等待剩余数据输出） | 输出计数器到达 N-1 (发出 tlast) → `S_IDLE` |

**FSM 输出（组合逻辑译码）**：
- `S_IDLE`: s_axis_tready=1, 内部计数器清零
- `S_PROC`: s_axis_tready = ~stall, 输入计数器递增, 级间 delay line 正常运转
- `S_FLUSH`: s_axis_tready=0, 输入停止接收, 流水线继续排空, 输出计数器递增

**帧间无缝衔接**：如果 S_FLUSH 期间 s_axis_tvalid=1 且 N 相同 → 可直接跳转 S_PROC（无间隔）

### 控制寄存器 (CSR)

- [x] 无 CSR（仅输入端口直接控制）
- [ ] 有 CSR（配置/状态寄存器）

### 帧内计数器

| 计数器名 | 位宽 | 驱动时钟 | 说明 |
|----------|------|---------|------|
| `input_cnt` | `log2(N_MAX)` | `clk` | 当前帧已接收的样本数 (0..N-1) |
| `output_cnt` | `log2(N_MAX)` | `clk` | 当前帧已输出的样本数 (0..N-1) |
| `stage_counter` | `log2(N_MAX)` | `clk` | 全局流水线周期计数（用于旋转因子索引计算和输出比特反转） |

### 中断

- [x] 无中断
- [ ] 有中断输出

---

## 8. 跨时钟域 (CDC)

- [x] 无跨时钟域（单时钟域设计，跳过本节）
- [ ] 有跨时钟域

---

## 9. 参数与可配置性

| 参数名 | 类型 | 默认值 | 范围 | 说明 |
|--------|------|--------|------|------|
| `N_MAX` | parameter | `4096` | `8, 16, ..., 4096` (2的幂) | 最大 FFT 点数 |
| `N_MAX_LOG2` | localparam | `12` | `3 ~ 12` | log2(N_MAX)，总流水级数上限 |
| `DATA_WIDTH` | parameter | `16` | `8 ~ 32` | 输入实部/虚部位宽 |
| `TWID_WIDTH` | parameter | `16` | `8 ~ 24` | 旋转因子位宽 |
| `STAGE_OUT_WIDTH` | parameter | `16` | `DATA_WIDTH ~ DATA_WIDTH+4` | 每级输出位宽（≥ 输入位宽） |
| `SCALING_MODE` | parameter | `1` | `0, 1, 2` | 缩放模式：0=不缩放, 1=固定1/N缩放, 2=块浮点 |
| `OUTPUT_ORDER` | parameter | `0` | `0, 1` | 0=自然序输出, 1=比特反转序输出 |
| `USE_BRAM_DELAY` | parameter | `1` | `0, 1` | 1=级间大深度 delay 用 BRAM，0=全部寄存器 |
| `BRAM_THRESHOLD` | parameter | `64` | `16 ~ 256` | 超过此深度的 delay line 使用 BRAM |
| `PIPELINE_BF` | parameter | `1` | `0, 1, 2` | Butterfly 内部额外流水线级数 (0=纯组合, 1=1级寄存器, 2=2级) |

- [x] 所有位宽/深度已参数化（无硬编码数字）
- [x] 功能可配置使能/关闭（parameter 控制 generate，例：不同 FFT 长度用 generate 生成不同级数）
- [ ] 需要 `ifdef 条件编译（仿真/综合/FPGA/ASIC 不同行为）

**Generate 使用场景**：
1. 流水线级数由 `N_MAX_LOG2` 决定，用 `generate for (genvar stage = 0; stage < N_MAX_LOG2; stage++)` 例化每级
2. 每级 delay line 深度随级数变化：`localparam DLY = N_MAX / (2**(stage+1))`
3. 每级 depth > BRAM_THRESHOLD 时用 BRAM，否则用寄存器
4. 未使用的级（当前 N < N_MAX 时）被 bypass

**运行时配置 (fft_length)**：
- `fft_length = 0..9` → N = 2^{fft_length + 3} = 8..4096
- 小于 N_MAX 时：高层级 bypass（数据直通 + 有效延迟补偿），仅低 log2(N) 级工作
- bypass 级的延迟补偿：插入与 Butterfly 级等延迟的寄存器 pipeline

---

## 10. 测试与调试

### 测试点

- [x] 内部关键信号引出（观测用）：`event_frame_start`, `event_frame_end`, `event_overflow`
- [x] 需要 testbench（给出测试场景列表）

**测试场景：**

| 场景 | 描述 | 预期结果 |
|------|------|----------|
| 基本功能 — 直流 | N=8, 输入全为 (1.0, 0.0)，前向 FFT | 输出 bin[0]=N×1.0=8.0, 其余 bin=0 |
| 基本功能 — 单音 | N=64, 输入 sin(2π·k·f0/N), f0=5，前向 FFT | bin[5] 有明显峰值 (尖峰 > 40dB SNR) |
| 基本功能 — 反向变换 | 先 FFT 再 IFFT，比较输入输出 | 输出 ≈ 输入/缩放因子 (误差 < LSB) |
| 边界条件 — 最小帧长 | N=8，连续多帧 | 每帧边界 tlast 正确对齐，帧间无缝 |
| 边界条件 — 最大帧长 | N=4096，连续多帧 | 功能正确，时序收敛 |
| 边界条件 — 帧间间隔 | 间歇帧 (帧间有 idle cycles) | FSM 正确回到 IDLE 并重新开始 |
| 反压 — 输出 stall | m_axis_tready 随机拉低 1~5 cycles | 内部流水线暂停，数据不丢失，恢复后正常输出 |
| 反压 — 输入 stall | s_axis_tvalid 间隔性拉低 | 流水线无异常，输出对应间歇 |
| 配置切换 | 第 1 帧 N=64, 第 2 帧 N=256 | 每帧按各自 N 正确计算 |
| 正向/反向切换 | 第 1 帧 fwd, 第 2 帧 inv | 各自正确 (inv 输出不除 N) |
| 异常处理 — 无 tlast | 发送超过 N 个数据但不给 tlast | FSM 行为定义明确 (超时保护或等待 tlast) |
| 异常处理 — 提前 tlast | 发送 < N 个数据就给 tlast | FSM 行为定义明确 (帧不完整) |
| 随机测试 | 大量随机复数输入，对比 Python numpy.fft 结果 | 误差 < 0.1% (SNR > 60dB for N≤4096, 16bit) |

### 调试接口

- [x] 无调试接口 (保留 event_* 观测信号)
- [ ] 预留调试端口（信号引出）
- [ ] JTAG / UART / SPI 调试接口
- [ ] 内建自测试 (BIST)
- [ ] 性能计数器

---

## 11. 综合与实现约束

- [ ] 无特殊约束
- [x] 目标器件：`Xilinx Zynq UltraScale+ (xczu7ev)` 或 `任意 7 系列及以上 FPGA`
- [x] 目标频率：`200 MHz` (DDR 接口可用低频，内部逻辑尽量高频)
- [x] 最大 LUT 用量估算：`N=4096: ~15,000 LUT；N=1024: ~5,000 LUT；N=256: ~1,500 LUT`
- [x] 最大 BRAM/URAM 用量估算：`N=4096: ~20 BRAM (36Kb)；N=1024: ~6 BRAM；N=256: ~2 BRAM`
- [x] 最大 DSP 用量估算：`N=4096: ~48 DSP (每级 4 个 DSP × 12 级)；N=1024: ~40 DSP (10 级 × 4)`
- [x] 关键路径预判（哪条路径最紧）：`Butterfly 内部：17bit 复数乘法器 (经过 DSP48 硬核) → 加法器 → 截位逻辑。最紧路径通常在 DSP48 输出到下一级寄存器之间。`
- [ ] 需要 multi-cycle path 约束：`级间 delay SRAM 的读路径为 multi-cycle (深度延迟使数据稳定 >1 周期)`
- [ ] 需要 false path 约束（跨时钟域）
- [x] 需要 max_delay / min_delay 约束：`Butterfly 内 DSP48 → 输出寄存器 的数据路径，max_delay < 4ns (for 250MHz)`

**资源估算方法**（参考 Xilinx FFT IP 数据手册）：
```
LUT  ≈ N_MAX_LOG2 × 400 + N_MAX/64 × 100  (控制开销 + delay line 地址逻辑)
BRAM ≈ Σ_{s=0}^{S-1} ceil( N/(2^{s+1}) × 32 / 36864 )  (仅 depth > THRESH 的级)
DSP  ≈ S × 4  (每级：2 个 DSP 做实复乘 + 2 个做加/减/舍入)
```

---

## 12. 功耗与可靠性

- [ ] 无特殊要求
- [ ] 时钟门控 (clock gating)：`可选：帧间 idle 期间门控 Butterfly 的 DSP 输入`
- [ ] 电源域隔离 (power gating)
- [ ] 数据门控 (data gating / operand isolation)：`IDLE 状态时，Butterfly 输入清零，减少动态功耗`
- [ ] ECC 保护（存储体）
- [ ] 奇偶校验（数据通路）
- [ ] 三模冗余 (TMR)
- [ ] 看门狗 (watchdog)
- [x] 超时保护：`FSM 增加 watchdog 计数器：若 S_PROC 或 S_FLUSH 超过 2*N_MAX 周期仍未完成，强制回 IDLE`

---

## 13. 旋转因子生成

### 旋转因子定义

```
W_N^k = exp(-j × 2π × k / N) = cos(2πk/N) - j × sin(2πk/N)

实部: Re{W_N^k} =  cos(2πk/N) → 量化为 round(cos × 2^{TWID_WIDTH-1} - 1)
虚部: Im{W_N^k} = -sin(2πk/N) → 量化为 round(-sin × 2^{TWID_WIDTH-1} - 1)

k = 0, 1, 2, ..., N/2 - 1
```

### 旋转因子 ROM 组织

- 存储 N_MAX/2 个旋转因子（仅需第一象限的值，其余由对称性推导——但在 Radix-2 DIF 架构中需要 k=0..N/2-1 的全部值）
- ROM 位宽 = 32bit (16bit 实部 + 16bit 虚部)，深度 = N_MAX/2 = 2048
- ROM 地址生成：由 stage 索引和 stage 内计数器联合决定
- 对于当前 N < N_MAX：旋转因子间隔步长 = N_MAX / N，即可复用同一 ROM
- ROM 初始化文件由 Python/MATLAB 生成（COE 格式）

**使用 Python 生成 COE 的示例脚本**（存为 `scripts/gen_twiddle_coe.py`）：
```python
import numpy as np
N_MAX = 4096
TWID_WIDTH = 16
for n in range(8, N_MAX+1, 2):
    # 步长 = N_MAX // n
    # 生成 n/2 个旋转因子...
```

---

## 14. 检查清单 (启动编码前最终确认)

```
[x] 功能描述清晰，无歧义
[x] 所有时钟域及其频率已确认（单时钟域 200MHz 典型）
[x] 所有端口位宽、方向、时序已定义（AXI-Stream 接口）
[x] 握手协议已选定（AXI-Stream valid-ready 双向握手）
[x] 数据通路位宽变化（扩展/截位）已规划（Butterfly 17bit → 截位 16bit）
[x] 截位/饱和策略已确定（每级固定缩放 1/2，四舍五入 + 溢出饱和）
[x] 流水线级数和延迟已明确（S=log2(N) 级，总延迟≈N cycles）
[x] 反压策略已确定（m_axis_tready → 全流水线 stall → s_axis_tready）
[x] 所有 FIFO/RAM 位宽和深度已定（级间 delay SRAM + 旋转因子 ROM）
[x] 状态机状态图已画（3 状态主 FSM：IDLE → PROC → FLUSH）
[x] CDC 方案已选定（无 CDC，单时钟域）
[x] 所有硬编码数字已改为 parameter（N_MAX, DATA_WIDTH, TWID_WIDTH, SCALING_MODE 等）
[x] 测试场景已列出（13 个场景，覆盖功能/边界/反压/异常）
[x] 时序约束需求已初步评估（Butterfly DSP48 路径 < 4ns）
[x] 旋转因子 ROM 初始化策略已确定
[x] 运行时可变 FFT 长度的 bypass 机制已设计
[x] 超时保护 watchdog 已设计
```

---

> 填写完成后，将本文件与生成的 RTL 代码放在同一目录下，作为设计文档。
>
> 下一节：编码实现 → 参考 verilog.md 的 PHASE 2-3-4 流程。
