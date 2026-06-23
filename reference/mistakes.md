# Verilog RTL 常见错误与修复

> **含三个部分**：快速诊断表 → AI 高频错误（LLM 专属）→ 通用错误详解

---

## Part 1：快速诊断表

| 症状 | 可能原因 | 规则 |
|------|----------|------|
| 仿真输出全 X | 缺少复位 | 1 |
| 综合出 latch | case 缺少 default | 3 |
| 数值回绕/溢出 | MSB 截位无饱和 | 4 |
| 有符号计算错误 | 未手动扩展符号位 | 5 |
| 亚稳态/间歇错误 | CDC 未同步 | 1 |
| 仿真与综合行为不同 | 阻塞/非阻塞混用 | 2 |
| 代码难维护 | 不相关寄存器合并 | 2 |
| 代码可读性差 | wire/reg 交叉声明、隐式 `'0` | 8 |
| 位宽不明确 | 多 bit 信号不带 `[MSB:LSB]` | 8 |

---

## Part 2：AI 高频错误（LLM 专属）

> LLM 写 Verilog 时有独特的易错模式，跟人类不同。每次纠正 AI 输出时追加。

### 2.1 valid/data 控制信号未同步延迟

**症状**：输出 valid 比数据早 1-2 拍，帧边界信号与数据不对齐。

```verilog
// ❌ 数据打了两拍，valid 忘了打拍
reg [15:0] data_s1, data_s2;
always @(posedge clk) begin
    data_s1 <= din; data_s2 <= data_s1;
end
assign dout_vld = din_vld;  // ❌ 忘延迟 2 拍！

// ✅ 控制信号跟着数据一起打拍
reg valid_s1, valid_s2;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        data_s1 <= 0; data_s2 <= 0; valid_s1 <= 0; valid_s2 <= 0;
    end else begin
        data_s1 <= din; data_s2 <= data_s1; valid_s1 <= din_vld; valid_s2 <= valid_s1;
    end
end
assign dout_vld = valid_s2;
```

> 同类：sof/eof/sop/eop 是否跟着数据一起打拍？bypass 路径延迟是否一致？

### 2.2 C 风格 for 循环误用

**症状**：用 for 期望"重复执行"，实际综合出并行硬件。

```verilog
// ❌ 期望 for 重复 8 次加法
for (i = 0; i < 8; i = i + 1) sum <= sum + data[i];  // 只保留 i=7 的结果

// ✅ 加法树（1 周期，8 个加法器并行）或累加器（8 周期，1 个加法器）
```

> 关键认知：for 综合 = 空间展开（复制硬件），不是"重复执行同一块硬件"。

### 2.3 跨时钟域未同步

**症状**：直接在不同时钟域使用对方信号，导致亚稳态。

```verilog
// ❌ clk_dst 域直接采样 clk_src 域信号
always @(posedge clk_dst) if (flag) data <= new_data;  // 亚稳态！

// ✅ 两级同步器
reg flag_sync1, flag_sync2;
always @(posedge clk_dst or negedge rst_n) begin
    if (!rst_n) begin flag_sync1 <= 0; flag_sync2 <= 0; end
    else begin flag_sync1 <= flag; flag_sync2 <= flag_sync1; end
end
```

> 多 bit 总线跨域 → 异步 FIFO；单 bit 脉冲跨域 → 翻转脉冲同步器。

### 2.4 模板未例化，手写替代

**症状**：仓库有现成模板（FIFO/FSM/sign_rnd_sat），却自己手写了一个有 bug 的版本。

> **强制规则**：仓库标了"必须使用"的模块 → 只能例化，禁止手写。sign_rnd_sat 是强制例化的。

### 2.5 拼接/赋值不带 [MSB:LSB]

```verilog
// ❌ assign merged = {high, low};  data_buf <= data_in;
// ✅ assign merged[31:0] = {high[15:0], low[15:0]};  data_buf[15:0] <= data_in[15:0];
```

### 2.6 case 缺 default → Latch

```verilog
// ❌ case(sel) 2'b00:... 2'b01:... 2'b10:... endcase  // 缺 2'b11 → 综合出 latch
// ✅ default: out = 8'd0;
```

### 2.7 寄存器漏复位

```verilog
// ❌ always @(posedge clk) data <= data_in;  // 无复位
// ✅ always @(posedge clk or negedge rst_n) if (!rst_n) data <= 0; else data <= data_in;
```

> 新增寄存器后，必须在 `if (!rst_n)` 分支中添加对应的复位值。

### 2.8 时序逻辑中用阻塞赋值 =

```verilog
// ❌ always @(posedge clk) begin a = b; b = a; end  // 仿真与综合不一致
// ✅ always @(posedge clk) begin a <= b; b <= a; end
```

### 2.9 有符号/无符号运算混淆

```verilog
// ❌ wire signed [7:0] a = -1; wire [7:0] b = 1; wire r = a > b;  // 无符号比较: 255>1=1
// ✅ wire r = $signed(a) > $signed(b);  // -1 > 1 = 0
```

> 混合位宽运算前必须手动扩符号位：`{a[MSB], a} + {b[MSB], b}`

### 2.10 新功能忘更新所有相关信号

**症状**：新增 bypass → 只改了数据 MUX，控制信号延迟链、状态机跳转没跟上。

> **检查**：新增功能后，所有相关信号（valid/sof/eof/状态/例化端口）是否全部更新？

---

## Part 3：通用常见错误详解

### 3.1 遗漏复位 → X 态传播

```verilog
// ❌ always @(posedge clk) counter <= counter + 1'b1;  // 无复位，仿真全 X
// ✅ always @(posedge clk or negedge rst_n) if (!rst_n) counter <= 0; else counter <= counter + 1'b1;
```

### 3.2 加法/乘法溢出

```verilog
// ❌ wire [7:0] sum; assign sum = a + b;  // 9bit 结果截为 8bit
// ✅ wire [8:0] sum; assign sum = {1'b0, a} + {1'b0, b};
//    如需 8bit 输出: assign sat = sum[8] ? 8'hFF : sum[7:0];
```

### 3.3 阻塞/非阻塞混用

```verilog
// ❌ always @(posedge clk) begin a = b; b = a; end  // 阻塞赋值，仿真行为≠综合
// ✅ always @(posedge clk) begin a <= b; b <= a; end
```

时序逻辑一律用 `<=`；组合逻辑用 `=`（在 `always @(*)` 中）。

### 3.4 不相关寄存器合并

```verilog
// ❌ 一个 always 块管 uart + spi + pwm + i2c + led
// ✅ 按功能分 always 块，每块管一组紧密相关的寄存器
```

### 3.5 隐式位宽值（`'0`、`'1`）

```verilog
// ❌ data_buf <= '0;  // 位宽不明确，读者需回溯声明
// ✅ data_buf[15:0] <= 16'd0;
```

### 3.6 硬编码位宽

```verilog
// ❌ input wire [7:0] data;  // 写死 8 bit
// ✅ parameter DW = 8; input wire [DW-1:0] data;
```

### 3.7 wire/reg 声明交叉混合

```verilog
// ❌ wire a; reg b; wire c; reg d; ...  // 交叉声明，阅读时反复跳转
// ✅ // wire 声明（全部集中）// reg 声明（全部集中）
```

### 3.8 跨时钟域未同步

单 bit 电平 → 两级同步器；单 bit 脉冲 → 翻转脉冲同步器；多 bit 总线 → 异步 FIFO。
