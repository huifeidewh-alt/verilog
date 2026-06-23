// ============================================================================
// Module Name   : module_template
// Description   : 标准模块模板（完整参考实现）
//                 - 三段式结构：wire声明 → reg声明 → 逻辑实现
//                 - 含完整的时钟、复位、参数化接口
//                 - 附录含常用参考模式：同步复位桥、符号扩展、饱和截位
// Usage         : 替换 MODULE_NAME、参数和端口列表
// When to use   : 通用模块、数据通路、控制器等
// ============================================================================

module module_template #(
    // ========================================================================
    // 参数定义 (UPPERCASE)
    // ========================================================================
    parameter DATA_WIDTH  = 8,              // 数据位宽
    parameter ADDR_WIDTH  = 8,              // 地址位宽
    parameter PIPE_STAGES = 2,              // 流水线级数
    parameter FEATURE_EN  = 1               // 功能使能 (0 = disabled, 1 = enabled)
)(
    // ========================================================================
    // 时钟与复位
    // ========================================================================
    input  wire                     clk,
    input  wire                     rst_n,

    // ========================================================================
    // 控制信号
    // ========================================================================
    input  wire                     start,
    output wire                     done,

    // ========================================================================
    // 数据输入
    // ========================================================================
    input  wire [DATA_WIDTH-1:0]    data_in,
    input  wire                     data_val,

    // ========================================================================
    // 数据输出
    // ========================================================================
    output wire [DATA_WIDTH-1:0]    data_out,
    output wire                     data_rdy,

    // ========================================================================
    // 状态标志
    // ========================================================================
    output wire                     busy,
    output wire                     err
);

    // ========================================================================
    // 内部常量 (localparam)
    // ========================================================================
    localparam IDLE   = 2'd0;
    localparam WORK   = 2'd1;
    localparam DONE_S = 2'd2;
    localparam ERROR  = 2'd3;

    // ========================================================================
    // wire 声明 — 组合逻辑连线
    // ========================================================================
    wire processing_done;
    wire processing_err;

    // ========================================================================
    // reg 声明 — 时序逻辑寄存器
    // ========================================================================
    reg  [1:0]                        state;
    reg  [1:0]                        next_state;
    reg  [DATA_WIDTH-1:0]             data_buf;
    reg  [DATA_WIDTH-1:0]             result_reg;
    reg  [$clog2(PIPE_STAGES+1)-1:0]  pipe_cnt;

    // ========================================================================
    // 时序逻辑：状态寄存器
    // ========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state[1:0] <= IDLE;
        end else begin
            state[1:0] <= next_state[1:0];
        end
    end

    // ========================================================================
    // 时序逻辑：数据缓冲
    // ========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            data_buf[DATA_WIDTH-1:0] <= {DATA_WIDTH{1'b0}};
        end else if (data_val && state[1:0] == IDLE) begin
            data_buf[DATA_WIDTH-1:0] <= data_in[DATA_WIDTH-1:0];
        end
    end

    // ========================================================================
    // 时序逻辑：流水线计数器
    // ========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pipe_cnt[$clog2(PIPE_STAGES+1)-1:0] <= {$clog2(PIPE_STAGES+1){1'b0}};
        end else if (state[1:0] == WORK) begin
            pipe_cnt[$clog2(PIPE_STAGES+1)-1:0] <= pipe_cnt[$clog2(PIPE_STAGES+1)-1:0] + 1'b1;
        end else begin
            pipe_cnt[$clog2(PIPE_STAGES+1)-1:0] <= {$clog2(PIPE_STAGES+1){1'b0}};
        end
    end

    // ========================================================================
    // 时序逻辑：结果寄存器
    // ========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            result_reg[DATA_WIDTH-1:0] <= {DATA_WIDTH{1'b0}};
        end else if (processing_done) begin
            result_reg[DATA_WIDTH-1:0] <= data_buf[DATA_WIDTH-1:0];
        end
    end

    // ========================================================================
    // 组合逻辑：下一状态
    // ========================================================================
    always @(*) begin
        next_state[1:0] = state[1:0];
        case (state)
            IDLE: begin
                if (data_val && start) begin
                    next_state[1:0] = WORK;
                end
            end
            WORK: begin
                if (processing_err) begin
                    next_state[1:0] = ERROR;
                end else if (processing_done) begin
                    next_state[1:0] = DONE_S;
                end
            end
            DONE_S: begin
                next_state[1:0] = IDLE;
            end
            ERROR: begin
                next_state[1:0] = IDLE;
            end
            default: begin
                next_state[1:0] = IDLE;
            end
        endcase
    end

    // ========================================================================
    // 组合逻辑：处理完成/错误检测
    // ========================================================================
    assign processing_done = (state[1:0] == WORK) && (pipe_cnt == PIPE_STAGES);
    assign processing_err  = 1'b0;  // 替换为实际错误条件

    // ========================================================================
    // 输出赋值
    // ========================================================================
    assign data_out[DATA_WIDTH-1:0] = result_reg[DATA_WIDTH-1:0];
    assign data_rdy = (state[1:0] == DONE_S);
    assign busy     = (state[1:0] == WORK);
    assign done     = (state[1:0] == DONE_S);
    assign err      = (state[1:0] == ERROR);

endmodule


// ============================================================================
// 参考模式 A：异步复位同步释放桥（规则 1）
// ============================================================================
// 当外部复位是异步的，但内部逻辑需要同步复位时使用：
//
// module reset_bridge (
//     input  wire  clk,
//     input  wire  rst_n_async,    // 外部异步复位
//     output wire  rst_n_sync      // 内部同步复位
// );
//     reg rst_sync1;
//     reg rst_sync2;
//
//     always @(posedge clk or negedge rst_n_async) begin
//         if (!rst_n_async) begin
//             rst_sync1 <= 1'b0;
//             rst_sync2 <= 1'b0;
//         end else begin
//             rst_sync1 <= 1'b1;
//             rst_sync2 <= rst_sync1;
//         end
//     end
//     assign rst_n_sync = rst_sync2;
// endmodule


// ============================================================================
// 参考模式 B：手动符号位扩展（规则 5）
// ============================================================================
// 有符号运算前必须手动扩展符号位，禁止依赖工具推断：
//
// wire signed [7:0] a, b;
// wire signed [8:0] sum;
// assign sum = {a[7], a} + {b[7], b};     // 手动扩展 1bit 符号位
//
// wire signed [15:0] a_ext, b_ext, prod;
// assign a_ext = {{8{a[7]}}, a};          // 8bit → 16bit 符号扩展
// assign b_ext = {{8{b[7]}}, b};
// assign prod = a_ext * b_ext;
//
// // 比较运算显式声明 $signed()
// wire a_gt_b;
// assign a_gt_b = $signed(a) > $signed(b);


// ============================================================================
// 参考模式 C：MSB 饱和截位（规则 4）
// ============================================================================
// 从宽位宽截到窄位宽时，必须包含饱和逻辑，禁止直接丢弃高位：
//
// module saturate #(
//     parameter DATA_IN_WIDTH  = 12,
//     parameter DATA_OUT_WIDTH = 8
// )(
//     input  wire [DATA_IN_WIDTH-1:0]   data_in,
//     output wire [DATA_OUT_WIDTH-1:0]  sat_out,
//     output wire                       overflow
// );
//     localparam EXTRA_BITS = DATA_IN_WIDTH - DATA_OUT_WIDTH;
//     localparam MAX_VAL = {DATA_OUT_WIDTH{1'b1}};
//     localparam MIN_VAL = {1'b1, {(DATA_OUT_WIDTH-1){1'b0}}};
//
//     wire positive_overflow = |data_in[DATA_IN_WIDTH-1 -: EXTRA_BITS+1];
//     wire negative_overflow = data_in[DATA_IN_WIDTH-1] &&
//                               !(&data_in[DATA_IN_WIDTH-1 -: EXTRA_BITS+1]);
//
//     assign sat_out = positive_overflow ? MAX_VAL :
//                      negative_overflow ? MIN_VAL :
//                      data_in[DATA_OUT_WIDTH-1:0];
//     assign overflow = positive_overflow | negative_overflow;
// endmodule
