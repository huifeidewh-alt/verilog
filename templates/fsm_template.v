// ============================================================================
// Module Name   : fsm_template
// Description   : 标准三段式有限状态机模板（完整工作示例：最大值查找器）
//                 - 第一段：状态寄存器（时序逻辑）
//                 - 第二段：下一状态 + 数据通路逻辑（组合逻辑）
//                 - 第三段：输出逻辑（组合逻辑，Moore 风格）
//                 - 演示 case 语句 default 分支的正确用法
// Usage         : 替换状态定义、转换条件和输出逻辑
// When to use   : 控制器、协议解析、多步数据处理等需要状态机的场景
// ============================================================================

module fsm_template #(
    parameter DATA_WIDTH = 8
)(
    // 时钟与复位
    input  wire                     clk,
    input  wire                     rst_n,

    // 输入
    input  wire                     start,
    input  wire [7:0]               threshold,   // 比较阈值
    input  wire [DATA_WIDTH-1:0]    data_in,

    // 输出
    output wire                     done,
    output wire [DATA_WIDTH-1:0]    data_out,    // 计算结果（最大值）
    output wire                     busy
);

    // ========================================================================
    // 状态编码 (建议使用独热码以提高性能)
    // ========================================================================
    localparam S_IDLE  = 3'd0;
    localparam S_INIT  = 3'd1;
    localparam S_COMP  = 3'd2;
    localparam S_DONE  = 3'd3;
    localparam S_ERROR = 3'd4;

    // ========================================================================
    // reg 声明 — 时序逻辑寄存器
    // ========================================================================
    reg [2:0]              state;
    reg [2:0]              next_state;
    reg [7:0]              counter;
    reg [7:0]              next_counter;
    reg [DATA_WIDTH-1:0]   max_reg;
    reg [DATA_WIDTH-1:0]   next_max;

    // ========================================================================
    // 第一段：状态寄存器（时序逻辑）
    //   - 所有寄存器在此统一更新
    // ========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state[2:0]               <= S_IDLE;
            counter[7:0]             <= 8'd0;
            max_reg[DATA_WIDTH-1:0]  <= {DATA_WIDTH{1'b0}};
        end else begin
            state[2:0]               <= next_state[2:0];
            counter[7:0]             <= next_counter[7:0];
            max_reg[DATA_WIDTH-1:0]  <= next_max[DATA_WIDTH-1:0];
        end
    end

    // ========================================================================
    // 第二段：下一状态 + 数据通路逻辑（组合逻辑）
    //   - 必须先给所有输出赋默认值（防止 latch 的关键！）
    //   - 必须包含 default 分支
    // ========================================================================
    always @(*) begin
        // 默认值 —— 防止 latch
        next_state[2:0]              = state[2:0];
        next_counter[7:0]            = counter[7:0];
        next_max[DATA_WIDTH-1:0]     = max_reg[DATA_WIDTH-1:0];

        case (state)
            S_IDLE: begin
                if (start) begin
                    next_state[2:0]              = S_INIT;
                    next_counter[7:0]            = 8'd0;
                    next_max[DATA_WIDTH-1:0]     = {DATA_WIDTH{1'b0}};
                end
            end

            S_INIT: begin
                next_state[2:0] = S_COMP;
            end

            S_COMP: begin
                next_counter[7:0] = counter[7:0] + 1'b1;

                // 逐个比较，保存最大值
                if (data_in[DATA_WIDTH-1:0] > max_reg[DATA_WIDTH-1:0]) begin
                    next_max[DATA_WIDTH-1:0] = data_in[DATA_WIDTH-1:0];
                end

                // 达到阈值 → 完成
                if (counter[7:0] >= threshold[7:0]) begin
                    next_state[2:0] = S_DONE;
                end
            end

            S_DONE: begin
                next_state[2:0] = S_IDLE;
            end

            S_ERROR: begin
                next_state[2:0] = S_IDLE;
            end

            default: begin
                next_state[2:0] = S_IDLE;
            end
        endcase
    end

    // ========================================================================
    // 第三段：输出逻辑（组合逻辑，Moore —— 仅依赖状态）
    // ========================================================================
    assign done                  = (state[2:0] == S_DONE);
    assign busy                  = (state[2:0] == S_COMP);
    assign data_out[DATA_WIDTH-1:0] = max_reg[DATA_WIDTH-1:0];

endmodule
