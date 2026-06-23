// ============================================================================
// Module Name   : sign_rnd_sat
// Description   : 有符号数四舍五入 + 饱和截位（纯组合逻辑，零延迟）
//                 - MATLAB 风格舍入: abs → round → 补码
//                 - 支持任意输入/输出位宽
//                 - MSB 饱和: 溢出时钳位到最大/最小有符号值
//                 - 无 clk/rst，纯组合逻辑
// Usage         : 例化 sign_rnd_sat #(.IN_WIDTH(32), .TRUNC_BIT(16), .OUT_WIDTH(16)) u_round(...)
// When to use   : 乘法输出截位、累加器输出截位、任意宽→窄的有符号数转换
//                 ** 有符号数四舍五入时必须使用本模板 **
//
// NOTE:
//   TRUNC_BIT <= IN_WIDTH - 2
//   OUT_WIDTH <= IN_WIDTH - TRUNC_BIT
// ============================================================================

module sign_rnd_sat #(
    // ========================================================================
    // 参数定义 (UPPERCASE)
    // ========================================================================
    parameter IN_WIDTH   = 8,             // 输入位宽
    parameter TRUNC_BIT  = 3,             // 截断位: 丢弃 [TRUNC_BIT-1 : 0], 保留 [IN_WIDTH-1 : TRUNC_BIT]
    parameter OUT_WIDTH  = 5              // 输出位宽 (OUT_WIDTH <= IN_WIDTH - TRUNC_BIT, 超出部分做饱和)
)(
    // ========================================================================
    // 端口 (纯组合逻辑，无 clk/rst)
    // ========================================================================
    input  wire [IN_WIDTH-1:0]             din,
    output wire [OUT_WIDTH-1:0]            dout
);

    // ========================================================================
    // wire 声明
    // ========================================================================
    wire [IN_WIDTH-TRUNC_BIT-1:0]          nt_t;
    wire [IN_WIDTH-TRUNC_BIT-1:0]          nt;
    wire                                    nof;
    wire [OUT_WIDTH-1:0]                    sat;
    wire [IN_WIDTH-1:0]                     rnd_abs;
    wire [IN_WIDTH-TRUNC_BIT-1:0]          rnd_trunc;

    // ========================================================================
    // 组合逻辑: matlab round
    // ========================================================================

    // abs
    assign rnd_abs[IN_WIDTH-1:0] = din[IN_WIDTH-1] ?
                                   (~din[IN_WIDTH-1:0] + 1'b1) :
                                   din[IN_WIDTH-1:0];

    // abs round
    assign rnd_trunc[IN_WIDTH-TRUNC_BIT-1:0] =
        rnd_abs[IN_WIDTH-1:TRUNC_BIT] +
        {{(IN_WIDTH-TRUNC_BIT-1){1'b0}}, rnd_abs[TRUNC_BIT-1]};

    // abs to complementary code
    assign nt_t[IN_WIDTH-TRUNC_BIT:0] = din[IN_WIDTH-1] ?
        {1'b1, (~rnd_trunc[IN_WIDTH-TRUNC_BIT-1:0] + 1'b1)} :
        {1'b0, rnd_trunc[IN_WIDTH-TRUNC_BIT-1:0]};

    assign nt[IN_WIDTH-TRUNC_BIT:0] =
        (nt_t[IN_WIDTH-TRUNC_BIT:0] == {1'b1, {(IN_WIDTH-TRUNC_BIT){1'b0}}}) ?
        {(IN_WIDTH-TRUNC_BIT+1){1'b0}} :
        nt_t[IN_WIDTH-TRUNC_BIT:0];  // 10000...

    // ========================================================================
    // 组合逻辑: saturation
    // ========================================================================

    // not overflow =  all 1 or all 0.
    assign nof = (&nt[IN_WIDTH-TRUNC_BIT:OUT_WIDTH-1] == 1'b1) |
                 (|nt[IN_WIDTH-TRUNC_BIT:OUT_WIDTH-1] == 1'b0);

    // saturation
    assign sat[OUT_WIDTH-1:0] = nof ?
        nt[OUT_WIDTH-1:0] :
        {nt[IN_WIDTH-TRUNC_BIT], {(OUT_WIDTH-1){~nt[IN_WIDTH-TRUNC_BIT]}}};

    assign dout[OUT_WIDTH-1:0] = sat[OUT_WIDTH-1:0];

endmodule


// ============================================================================
// 参考模式 A：乘法输出四舍五入 + 饱和（最常用，内联模式）
// ============================================================================
// 场景：A (signed 16-bit) × B (unsigned 16-bit Q0.16) → 32-bit signed Q16.16
//       需要输出 16-bit signed，含四舍五入和饱和
//
// 直接复制以下代码到你的 module 中，替换 DATA_W 为你实际的位宽：
//
// module your_module (...);
//     localparam DATA_W  = 16;
//     localparam PROD_W  = 2 * DATA_W;  // 32
//
//     wire signed [PROD_W-1:0]    product;
//     wire [DATA_W:0]             result_ext;       // 17-bit, 扩展1bit检饱和
//     wire [DATA_W-1:0]           result_saturated;
//
//     // 第 1 步: 四舍五入 — product[31:16] + product[15] (加 0.5 LSB)
//     assign result_ext[DATA_W:0] = {product[PROD_W-1], product[PROD_W-1:DATA_W]}
//                                   + {{DATA_W{1'b0}}, product[DATA_W-1]};
//
//     // 第 2 步: 饱和 — 17-bit signed → 16-bit signed
//     //   result_ext[16:15] == 2'b01 → 正溢出 → 16'h7FFF
//     //   result_ext[16:15] == 2'b10 → 负溢出 → 16'h8000
//     //   其他                        → 正常，取 [15:0]
//     assign result_saturated[DATA_W-1:0] =
//         (result_ext[DATA_W:DATA_W-1] == 2'b01) ? {1'b0, {(DATA_W-1){1'b1}}} :
//         (result_ext[DATA_W:DATA_W-1] == 2'b10) ? {1'b1, {(DATA_W-1){1'b0}}} :
//         result_ext[DATA_W-1:0];
//
//     // 然后把这个 result_saturated 寄存输出即可
// endmodule


// ============================================================================
// 参考模式 B：无符号数四舍五入 + 饱和
// ============================================================================
// 场景：无符号数从宽位宽截到窄位宽，LSB 四舍五入，MSB 饱和
//
// module unsigned_round_saturate #(
//     parameter DATA_IN_WIDTH  = 24,
//     parameter DATA_OUT_WIDTH = 16
// )(
//     input  wire [DATA_IN_WIDTH-1:0]  data_in,
//     output wire [DATA_OUT_WIDTH-1:0] data_out
// );
//     localparam DROP_BITS = DATA_IN_WIDTH - DATA_OUT_WIDTH;
//     localparam MAX_VAL   = {DATA_OUT_WIDTH{1'b1}};  // 全 1 = 最大无符号值
//
//     // 四舍五入
//     wire [DATA_IN_WIDTH:0] rounded;
//     assign rounded[DATA_IN_WIDTH:0] =
//         {1'b0, data_in[DATA_IN_WIDTH-1:0]} +
//         {{(DATA_OUT_WIDTH+1){1'b0}}, 1'b1, {(DROP_BITS-1){1'b0}}};
//
//     // 饱和: 高位非0 → 溢出 → MAX_VAL
//     assign data_out[DATA_OUT_WIDTH-1:0] =
//         (|rounded[DATA_IN_WIDTH -: DROP_BITS+1]) ? MAX_VAL[DATA_OUT_WIDTH-1:0] :
//         rounded[DATA_IN_WIDTH-1 -: DATA_OUT_WIDTH];
// endmodule


// ============================================================================
// 参考模式 C：纯四舍五入（不饱和）— 仅丢弃低位
// ============================================================================
// 场景：已确定不会溢出（如 |系数| ≤ 1.0 的窗函数乘法），只需四舍五入
//
// module round_only #(
//     parameter DATA_IN_WIDTH  = 32,
//     parameter DATA_OUT_WIDTH = 16
// )(
//     input  wire [DATA_IN_WIDTH-1:0]  data_in,
//     output wire [DATA_OUT_WIDTH-1:0] data_out
// );
//     localparam DROP_BITS = DATA_IN_WIDTH - DATA_OUT_WIDTH;
//
//     wire [DATA_IN_WIDTH:0] rounded;
//     assign rounded[DATA_IN_WIDTH:0] =
//         {1'b0, data_in[DATA_IN_WIDTH-1:0]} +
//         {{(DATA_IN_WIDTH - DROP_BITS + 1){1'b0}}, 1'b1, {(DROP_BITS - 1){1'b0}}};
//
//     assign data_out[DATA_OUT_WIDTH-1:0] = rounded[DATA_IN_WIDTH-1 -: DATA_OUT_WIDTH];
// endmodule


// ============================================================================
// 参考模式 D：M×N 乘法 → K bit 输出（含四舍五入 + 饱和）完整内联代码
// ============================================================================
// 这是最常用的完整模式，适用于 DSP 数据通路。
// 参数: DATA_WIDTH=16 → 乘积 32-bit → 输出 16-bit, Q1.15 格式
//
// ```verilog
// // === 信号声明 ===
// wire signed [DATA_WIDTH-1:0]     mult_a;          // 有符号乘数 A
// wire [DATA_WIDTH-1:0]            mult_b;          // 无符号乘数 B (Q0.16)
// wire signed [2*DATA_WIDTH-1:0]   product;         // 32-bit 有符号乘积
// wire [DATA_WIDTH:0]              result_ext;      // 17-bit 中间值(检饱和)
// wire [DATA_WIDTH-1:0]            result_rounded;  // 最终 16-bit 结果
//
// // === 乘法 ===
// assign product[2*DATA_WIDTH-1:0] =
//     $signed(mult_a[DATA_WIDTH-1:0]) *
//     $signed({1'b0, mult_b[DATA_WIDTH-1:0]});
//
// // === 四舍五入: product[31:16] + product[15] ===
// assign result_ext[DATA_WIDTH:0] =
//     {product[2*DATA_WIDTH-1], product[2*DATA_WIDTH-1:DATA_WIDTH]} +
//     {{DATA_WIDTH{1'b0}}, product[DATA_WIDTH-1]};
//
// // === 饱和: 17-bit signed → 16-bit signed ===
// assign result_rounded[DATA_WIDTH-1:0] =
//     (result_ext[DATA_WIDTH:DATA_WIDTH-1] == 2'b01) ?
//         {1'b0, {(DATA_WIDTH-1){1'b1}}} :                // +32767
//     (result_ext[DATA_WIDTH:DATA_WIDTH-1] == 2'b10) ?
//         {1'b1, {(DATA_WIDTH-1){1'b0}}} :                // -32768
//     result_ext[DATA_WIDTH-1:0];                          // normal
// ```
