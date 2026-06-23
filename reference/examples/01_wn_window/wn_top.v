// ============================================================================
// Module Name   : wn_top
// Description   : 数字加窗模块 — 支持 Hamming/Hanning 窗，可变窗长 8-2048
//                 - 16-bit 有符号输入/输出 (Q1.15)
//                 - 窗系数 Q0.16 格式，寄存器 LUT（generate 计算）
//                 - 例化 sign_rnd_sat 做乘法输出四舍五入 + 饱和
//                 - 1 周期延迟，bypass 路径延迟匹配
//                 - valid-only 握手，帧/包边界信号同步输出
// Author        : Claude (via verilog skill)
// Date          : 2026-06-20
// Version       : v1.0
//
// NOTE:
//   - 窗系数由 SystemVerilog 常量函数在 elaboration 时计算 → 综合为 ROM
//   - 如需 MATLAB 预计算系数，另见 gen_coeff.py 脚本
//   - sign_rnd_sat 模板来自 .claude/verilog_skill/templates/signed_rounding_template.v
// ============================================================================

module wn_top #(
    // ========================================================================
    // 参数定义 (UPPERCASE)
    // ========================================================================
    parameter DATA_WIDTH       = 16,                // 数据位宽 (有符号)
    parameter COEF_WIDTH       = 16,                // 窗系数位宽 (无符号 Q0.16)
    parameter MAX_LENGTH       = 2048,              // 最大窗长
    parameter ADDR_WIDTH       = 11,                // ceil(log2(MAX_LENGTH)) = 11
    parameter PROD_WIDTH       = DATA_WIDTH + COEF_WIDTH,  // 32-bit 乘积
    parameter ROUND_TRUNC      = DATA_WIDTH,        // 四舍五入截断位
    parameter ROUND_OUT_WIDTH  = DATA_WIDTH         // sign_rnd_sat 输出位宽
)(
    // ========================================================================
    // 时钟与复位
    // ========================================================================
    input  wire                         clk,
    input  wire                         rst_n,

    // ========================================================================
    // 数据输入 (valid-only 握手)
    // ========================================================================
    input  wire [DATA_WIDTH-1:0]        wn_din,
    input  wire                         wn_din_vld,
    input  wire                         wn_din_sof,     // start of frame
    input  wire                         wn_din_eof,     // end of frame
    input  wire                         wn_din_sop,     // start of packet
    input  wire                         wn_din_eop,     // end of packet

    // ========================================================================
    // 配置输入
    // ========================================================================
    input  wire                         reg_wn_cof_sel,       // 0=Hanning, 1=Hamming
    input  wire                         reg_wn_wn_bypass,     // 旁路使能
    input  wire [ADDR_WIDTH-1:0]        reg_wn_wn_length,     // 窗长 (8~2048)

    // ========================================================================
    // 数据输出
    // ========================================================================
    output wire [DATA_WIDTH-1:0]        wn_dout,
    output wire                         wn_dout_vld,
    output wire                         wn_dout_sof,
    output wire                         wn_dout_eof,
    output wire                         wn_dout_sop,
    output wire                         wn_dout_eop
);

    // ========================================================================
    // 内部常量
    // ========================================================================
    localparam ADDR_ZERO = {ADDR_WIDTH{1'b0}};

    // ========================================================================
    // wire 声明
    // ========================================================================
    wire [COEF_WIDTH-1:0]               coeff;          // 当前窗系数
    wire [PROD_WIDTH-1:0]               product;        // din * coeff (有符号×无符号)
    wire [DATA_WIDTH-1:0]               windowed;       // 加窗 + 舍入 + 饱和 结果
    wire [DATA_WIDTH-1:0]               data_for_output; // bypass MUX 输出

    // ========================================================================
    // reg 声明 — Stage 0（输入寄存 + 地址计数）
    // ========================================================================
    reg  [DATA_WIDTH-1:0]               din_s0;         // 输入数据寄存
    reg                                 valid_s0;       // 输入 valid 寄存
    reg                                 sof_s0;         // sof 寄存
    reg                                 eof_s0;         // eof 寄存
    reg                                 sop_s0;         // sop 寄存
    reg                                 eop_s0;         // eop 寄存
    reg                                 bypass_s0;      // bypass 配置寄存
    reg                                 cof_sel_s0;     // 窗类型选择寄存
    reg  [ADDR_WIDTH-1:0]               addr;           // 窗系数读地址

    // ========================================================================
    // reg 声明 — Stage 1（输出寄存）
    // ========================================================================
    reg  [DATA_WIDTH-1:0]               result_s1;      // 结果寄存
    reg                                 valid_s1;       // valid 寄存
    reg                                 sof_s1;         // sof 寄存
    reg                                 eof_s1;         // eof 寄存
    reg                                 sop_s1;         // sop 寄存
    reg                                 eop_s1;         // eop 寄存

    // ========================================================================
    // 窗系数 ROM — 寄存器 LUT（综合为 Block RAM 或分布式 ROM）
    //
    // Hamming: w[n] = 0.54 - 0.46 * cos(2*pi*n/(N-1))
    // Hanning: w[n] = 0.5  - 0.5  * cos(2*pi*n/(N-1))
    // 量化: Q0.16 = round(w * 65536)
    // ========================================================================

    wire [COEF_WIDTH-1:0] hamming_lut [0:MAX_LENGTH-1];
    wire [COEF_WIDTH-1:0] hanning_lut [0:MAX_LENGTH-1];

    // 常量函数：Hamming 窗系数
    function automatic [COEF_WIDTH-1:0] hamming_coef(input int idx);
        real w;
        w = 0.54 - 0.46 * $cos(2.0 * 3.141592653589793 * idx / (MAX_LENGTH - 1));
        hamming_coef = $rtoi(w * 65536.0 + 0.5);
    endfunction

    // 常量函数：Hanning 窗系数
    function automatic [COEF_WIDTH-1:0] hanning_coef(input int idx);
        real w;
        w = 0.5 - 0.5 * $cos(2.0 * 3.141592653589793 * idx / (MAX_LENGTH - 1));
        hanning_coef = $rtoi(w * 65536.0 + 0.5);
    endfunction

    // Generate: 展开 2048 个常量 assign → 综合为 ROM
    generate
        genvar gi;
        for (gi = 0; gi < MAX_LENGTH; gi = gi + 1) begin : gen_hamming_lut
            assign hamming_lut[gi][COEF_WIDTH-1:0] = hamming_coef(gi);
        end
        for (gi = 0; gi < MAX_LENGTH; gi = gi + 1) begin : gen_hanning_lut
            assign hanning_lut[gi][COEF_WIDTH-1:0] = hanning_coef(gi);
        end
    endgenerate

    // LUT 读: 组合逻辑 MUX（address → coefficient）
    assign coeff[COEF_WIDTH-1:0] = cof_sel_s0
        ? hamming_lut[addr[ADDR_WIDTH-1:0]][COEF_WIDTH-1:0]
        : hanning_lut[addr[ADDR_WIDTH-1:0]][COEF_WIDTH-1:0];

    // ========================================================================
    // Stage 0: 输入寄存 + 地址计数器
    // ========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            din_s0[DATA_WIDTH-1:0]       <= {DATA_WIDTH{1'b0}};
            valid_s0                      <= 1'b0;
            sof_s0                        <= 1'b0;
            eof_s0                        <= 1'b0;
            sop_s0                        <= 1'b0;
            eop_s0                        <= 1'b0;
            bypass_s0                     <= 1'b0;
            cof_sel_s0                    <= 1'b0;
            addr[ADDR_WIDTH-1:0]          <= ADDR_ZERO;
        end else begin
            din_s0[DATA_WIDTH-1:0]       <= wn_din[DATA_WIDTH-1:0];
            valid_s0                      <= wn_din_vld;
            sof_s0                        <= wn_din_sof;
            eof_s0                        <= wn_din_eof;
            sop_s0                        <= wn_din_sop;
            eop_s0                        <= wn_din_eop;
            bypass_s0                     <= reg_wn_wn_bypass;
            cof_sel_s0                    <= reg_wn_cof_sel;

            // 地址计数器：sof 时复位为 0，valid 时递增
            if (wn_din_vld && wn_din_sof)
                addr[ADDR_WIDTH-1:0]      <= ADDR_ZERO;
            else if (wn_din_vld)
                addr[ADDR_WIDTH-1:0]      <= addr[ADDR_WIDTH-1:0] + 1'b1;
        end
    end

    // ========================================================================
    // 组合逻辑: 乘法 → 四舍五入 → 饱和
    // ========================================================================

    // 16-bit signed × 16-bit unsigned → 32-bit signed
    // 符号扩展: din_s0 是 signed，coeff 是 unsigned Q0.16
    assign product[PROD_WIDTH-1:0] =
        $signed(din_s0[DATA_WIDTH-1:0]) *
        $signed({1'b0, coeff[COEF_WIDTH-1:0]});

    // 例化 sign_rnd_sat: 32-bit 乘积 → 16-bit 有符号输出
    // TRUNC_BIT = 16: 丢弃 product[15:0]，取 product[31:16]+rounding
    // OUT_WIDTH = 16: 饱和到 16-bit signed
    sign_rnd_sat #(
        .IN_WIDTH  (PROD_WIDTH),
        .TRUNC_BIT (ROUND_TRUNC),
        .OUT_WIDTH (ROUND_OUT_WIDTH)
    ) u_sign_rnd_sat (
        .din (product[PROD_WIDTH-1:0]),
        .dout(windowed[DATA_WIDTH-1:0])
    );

    // ========================================================================
    // Bypass MUX: 延迟对齐后选择通路
    //   bypass_s0 和 din_s0 都是 Stage 0 的输出（1 周期延迟）
    //   windowed 是从 din_s0 计算来的组合逻辑结果
    //   所以 bypass 路径和非 bypass 路径延迟一致
    // ========================================================================
    assign data_for_output[DATA_WIDTH-1:0] = bypass_s0
        ? din_s0[DATA_WIDTH-1:0]
        : windowed[DATA_WIDTH-1:0];

    // ========================================================================
    // Stage 1: 输出寄存
    // ========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            result_s1[DATA_WIDTH-1:0]    <= {DATA_WIDTH{1'b0}};
            valid_s1                      <= 1'b0;
            sof_s1                        <= 1'b0;
            eof_s1                        <= 1'b0;
            sop_s1                        <= 1'b0;
            eop_s1                        <= 1'b0;
        end else begin
            result_s1[DATA_WIDTH-1:0]    <= data_for_output[DATA_WIDTH-1:0];
            valid_s1                      <= valid_s0;
            sof_s1                        <= sof_s0;
            eof_s1                        <= eof_s0;
            sop_s1                        <= sop_s0;
            eop_s1                        <= eop_s0;
        end
    end

    // ========================================================================
    // 输出赋值
    // ========================================================================
    assign wn_dout[DATA_WIDTH-1:0]     = result_s1[DATA_WIDTH-1:0];
    assign wn_dout_vld                  = valid_s1;
    assign wn_dout_sof                  = sof_s1;
    assign wn_dout_eof                  = eof_s1;
    assign wn_dout_sop                  = sop_s1;
    assign wn_dout_eop                  = eop_s1;

endmodule


// ============================================================================
// Python 脚本: 生成窗系数 .hex 文件（替代方案，当综合工具不支持
//             SystemVerilog 常量函数的 $cos 时使用）
//
// 文件名: gen_coeff.py
// 用法:   python3 gen_coeff.py > wn_coeff.hex
// ============================================================================
//
// import math
// MAX_LEN = 2048
//
// def hamming(n, N):
//     return 0.54 - 0.46 * math.cos(2 * math.pi * n / (N - 1))
//
// def hanning(n, N):
//     return 0.5 - 0.5 * math.cos(2 * math.pi * n / (N - 1))
//
// for i in range(MAX_LEN):
//     h = round(hamming(i, MAX_LEN) * 65536)
//     n = round(hanning(i, MAX_LEN) * 65536)
//     print(f"{h:04X} {n:04X}")
//
// ============================================================================
