// ============================================================================
// Module Name   : synchronizer_template
// Description   : 跨时钟域同步器模板（完整参考实现，含三种常用模式）
//                 - 模式 A：基础两级触发器同步器（单 bit 电平信号）
//                 - 模式 B：翻转脉冲同步器（单 bit 脉冲跨 CDC）
//                 - 模式 C：参数化多级同步器（通用）
//                 - 不适用于多 bit 数据总线（请使用异步 FIFO）
// Usage         : 根据场景选择对应模式
// When to use   : 单 bit 控制信号跨时钟域（使能、复位、中断等）
// ============================================================================

module synchronizer_template #(
    parameter SYNC_STAGES = 2,         // 同步级数（推荐 2~3）
    parameter RESET_VALUE = 1'b0       // 复位默认值
)(
    // 目的时钟域
    input  wire  clk_dst,
    input  wire  rst_dst_n,

    // 异步输入（来自源时钟域）
    input  wire  async_in,

    // 同步输出（在目的时钟域使用）
    output wire  sync_out
);

    // ========================================================================
    // 模式 C：参数化多级同步器（通用，最常用）
    // ========================================================================
    reg [SYNC_STAGES-1:0] sync_chain;

    always @(posedge clk_dst or negedge rst_dst_n) begin
        if (!rst_dst_n) begin
            sync_chain[SYNC_STAGES-1:0] <= {SYNC_STAGES{RESET_VALUE}};
        end else begin
            sync_chain[SYNC_STAGES-1:0] <= {sync_chain[SYNC_STAGES-2:0], async_in};
        end
    end

    assign sync_out = sync_chain[SYNC_STAGES-1];

endmodule


// ============================================================================
// 参考模式 A：基础两级同步器（最简形式，用于电平信号）
// ============================================================================
// 适用于：复位使能、配置使能等慢变化电平信号
//
// module cdc_2ff_level (
//     input  wire  clk_dst,
//     input  wire  rst_dst_n,
//     input  wire  async_in,
//     output wire  sync_out
// );
//     reg sync1;
//     reg sync2;
//
//     always @(posedge clk_dst or negedge rst_dst_n) begin
//         if (!rst_dst_n) begin
//             sync1 <= 1'b0;
//             sync2 <= 1'b0;
//         end else begin
//             sync1 <= async_in;
//             sync2 <= sync1;
//         end
//     end
//     assign sync_out = sync2;
// endmodule


// ============================================================================
// 参考模式 B：翻转脉冲同步器（用于脉冲信号跨 CDC）
// ============================================================================
// 适用于：单 cycle 脉冲跨时钟域传输
// 原理：源域检测边沿→翻转 toggle→同步 toggle→目的域检测翻转→还原脉冲
//
// module cdc_pulse_sync (
//     // 源时钟域
//     input  wire  src_clk,
//     input  wire  src_rst_n,
//     input  wire  pulse_in,       // 单 cycle 脉冲
//
//     // 目的时钟域
//     input  wire  dst_clk,
//     input  wire  dst_rst_n,
//     output wire  pulse_out       // 还原的单 cycle 脉冲
// );
//     // 源域：脉冲 → 翻转
//     reg toggle_src;
//     always @(posedge src_clk or negedge src_rst_n) begin
//         if (!src_rst_n) begin
//             toggle_src <= 1'b0;
//         end else if (pulse_in) begin
//             toggle_src <= ~toggle_src;
//         end
//     end
//
//     // 目的域：两级同步
//     reg [1:0] sync_dst;
//     reg       sync_prev;
//     always @(posedge dst_clk or negedge dst_rst_n) begin
//         if (!dst_rst_n) begin
//             sync_dst[1:0] <= 2'b00;
//             sync_prev      <= 1'b0;
//         end else begin
//             sync_dst[1:0] <= {sync_dst[0], toggle_src};
//             sync_prev      <= sync_dst[1];
//         end
//     end
//
//     // 目的域：翻转 → 脉冲
//     assign pulse_out = sync_dst[1] ^ sync_prev;
// endmodule
