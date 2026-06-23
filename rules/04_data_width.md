# 规则 4：数据位宽处理 (Data Width Handling)

## 核心要求

| 条目 | 要求 | 说明 |
|------|------|------|
| MSB 截位 | **必须含饱和逻辑** | 禁止直接丢弃高位 |
| LSB 截位 | 按算法精度决定 | 多级运算中间保留，最终截位 |
| 位宽扩展 | 显式扩展 | 加法/乘法前明确扩展位宽 |
| 溢出处理 | 必须考虑 | 根据场景选择饱和/回绕/标志 |

## 详细说明

### 4.1 MSB 截位必须含饱和逻辑

**什么是 MSB 截位？**

当运算结果的位宽超过目标位宽时，需要丢弃高位（MSB）。直接丢弃会导致溢出后的值"回绕"，这在大多数 DSP 场景中不可接受。

```verilog
// ❌ 错误：直接截位，没有饱和
wire [7:0] a, b;
wire [7:0] result;
assign result = a + b;  // 如果 a+b>255，结果回绕（9'h100 → 8'h00）
```

**正确的做法：使用饱和逻辑**

```verilog
// ✅ 正确：含饱和逻辑的 MSB 截位
module saturated_add #(
    parameter DATA_WIDTH = 8
)(
    input  wire [DATA_WIDTH-1:0] a,
    input  wire [DATA_WIDTH-1:0] b,
    output wire [DATA_WIDTH-1:0] result,
    output wire                  overflow
);
    // 扩展 1 bit 防止加法溢出
    wire [DATA_WIDTH:0] sum_ext;
    assign sum_ext = {1'b0, a} + {1'b0, b};

    // 饱和逻辑
    assign result = sum_ext[DATA_WIDTH] ? {DATA_WIDTH{1'b1}} :  // 正向溢出 → 最大值
                    sum_ext[DATA_WIDTH-1:0];                     // 正常范围

    assign overflow = sum_ext[DATA_WIDTH];
endmodule
```

**通用饱和处理模块：**

```verilog
// 参数化饱和截位模块
module saturate #(
    parameter DATA_IN_WIDTH  = 16,
    parameter DATA_OUT_WIDTH = 8
)(
    input  wire [DATA_IN_WIDTH-1:0]  data_in,
    output wire [DATA_OUT_WIDTH-1:0] data_out,
    output wire                      overflow
);
    localparam SHIFT = DATA_IN_WIDTH - DATA_OUT_WIDTH;

    // 检查高位是否为全0（正）或全1（负，对于有符号数）
    wire positive_overflow = |data_in[DATA_IN_WIDTH-1 -: SHIFT+1];  // 高位非全0
    wire negative_overflow = data_in[DATA_IN_WIDTH-1] &&             // 最高位为1
                             !(&data_in[DATA_IN_WIDTH-1 -: SHIFT+1]); // 高位非全1

    // 饱和输出
    assign data_out = positive_overflow ? {DATA_OUT_WIDTH{1'b1}} :
                      negative_overflow ? {1'b1, {(DATA_OUT_WIDTH-1){1'b0}}} :
                      data_in[DATA_OUT_WIDTH-1:0];

    assign overflow = positive_overflow | negative_overflow;
endmodule
```

### 4.2 LSB 截位策略

**四舍五入（推荐）：**

```verilog
// 四舍五入截位
module round_lsb #(
    parameter DATA_IN_WIDTH  = 16,
    parameter DATA_OUT_WIDTH = 8
)(
    input  wire [DATA_IN_WIDTH-1:0]  data_in,
    output wire [DATA_OUT_WIDTH-1:0] data_out
);
    localparam DROP_BITS = DATA_IN_WIDTH - DATA_OUT_WIDTH;

    // 加法四舍五入
    wire [DATA_IN_WIDTH:0] rounded;
    assign rounded = {1'b0, data_in} +
                     {{(DATA_IN_WIDTH - DROP_BITS + 1){1'b0}},
                      1'b1,
                      {(DROP_BITS - 1){1'b0}}};  // 加 0.5 LSB

    assign data_out = rounded[DATA_IN_WIDTH -: DATA_OUT_WIDTH];
endmodule
```

**多级运算中的 LSB 保留策略：**

```verilog
// ✅ 正确 — FIR 滤波器中的位宽策略
module fir_filter #(
    parameter COEFF_WIDTH = 16,
    parameter DATA_WIDTH  = 16,
    parameter TAP_NUM     = 8
)(
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire [DATA_WIDTH-1:0] data_in,
    output wire [DATA_WIDTH-1:0] data_out
);
    localparam MULT_WIDTH  = COEFF_WIDTH + DATA_WIDTH;  // 乘法位宽
    localparam ACCUM_WIDTH = MULT_WIDTH + $clog2(TAP_NUM); // 累加位宽（保留所有位）
    localparam OUT_WIDTH   = DATA_WIDTH;

    // 中间累加器保留全部精度
    reg [ACCUM_WIDTH-1:0] accumulator;

    // ... 乘累加运算（保持全精度）...

    // 仅在最终输出时截位（含饱和和四舍五入）
    // ...
endmodule
```

### 4.3 不同场景的溢出处理策略

| 场景 | 推荐策略 | 示例 |
|------|----------|------|
| 音频处理 | 饱和 | 超过最大值则钳位 |
| 视频处理 | 饱和 | 像素值 0~255 |
| 控制逻辑 | 回绕 + 标志 | 计数器溢出应有标志 |
| 通信系统 | 截位（根据协议） | 协议规定的位宽 |
| 累加器 | 保留全精度 | 最终才截位 |
| 除法 | 向上/向下取整 | 根据算法 |

### 4.4 常见错误

```verilog
// ❌ 错误 1：加法溢出
wire [7:0] a, b, c;
assign c = a + b;  // 和可能是 9 bit，最高位丢失

// ❌ 错误 2：乘法溢出不处理
wire [7:0] a, b;
wire [7:0] product;
assign product = a * b;  // 乘积可能是 16 bit！

// ❌ 错误 3：多级截位
// 第一级截 2 bit，第二级又截 2 bit → 误差累积
always @(posedge clk) begin
    stage1 <= data_in[15:2];      // 截位
    stage2 <= stage1 * coeff;     // 乘法
    result <= stage2[15:2];       // 再次截位 → 误差放大
end
```

## 检查清单

- [ ] 加法运算前是否扩展了 1 bit 防止溢出？
- [ ] 乘法运算的输出位宽是否 = 输入位宽之和？
- [ ] MSB 截位时是否使用了饱和逻辑？
- [ ] 多级运算中是否在中间级保留 LSB？
- [ ] 是否有连续多次截位的情况（误差累积）？
- [ ] 截位时是否使用了四舍五入（而非直接丢弃低位）？
