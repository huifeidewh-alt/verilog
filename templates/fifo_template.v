// ============================================================================
// Module Name   : fifo_template
// Description   : 可配置同步/异步 FIFO 模板（完整参考实现）
//                 - 支持同步 FIFO（读写同一时钟域）
//                 - 支持异步 FIFO（读写不同时钟域，Gray 码指针 + 两级同步器）
//                 - 参数化位宽和深度
//                 - 满/空/几乎满/几乎空标志
// Usage         : 设置 FIFO_MODE = "sync" 或 "async"
// When to use   : 跨时钟域多 bit 数据总线传输、数据缓冲、流水线解耦
// ============================================================================

module fifo_template #(
    parameter DATA_WIDTH            = 8,
    parameter FIFO_DEPTH            = 16,
    parameter FIFO_MODE             = "sync",  // "sync" or "async"
    parameter ALMOST_FULL_THRESHOLD  = 14,
    parameter ALMOST_EMPTY_THRESHOLD = 2,
    parameter ENABLE_ALMOST_FLAGS    = 1
)(
    // 写时钟域
    input  wire                  wr_clk,
    input  wire                  wr_rst_n,
    input  wire                  wr_en,
    input  wire [DATA_WIDTH-1:0] wr_data,
    output wire                  full,
    output wire                  almost_full,

    // 读时钟域
    input  wire                  rd_clk,
    input  wire                  rd_rst_n,
    input  wire                  rd_en,
    output wire [DATA_WIDTH-1:0] rd_data,
    output wire                  empty,
    output wire                  almost_empty,

    // 状态
    output wire [$clog2(FIFO_DEPTH):0] wr_count,  // 写入字数
    output wire [$clog2(FIFO_DEPTH):0] rd_count   // 可读字数
);
    localparam ADDR_WIDTH = $clog2(FIFO_DEPTH);

    // ========================================================================
    // reg 声明 — 存储器与指针
    // ========================================================================
    reg [DATA_WIDTH-1:0] mem [0:FIFO_DEPTH-1];

    // 写指针
    reg [ADDR_WIDTH:0] wr_ptr_bin;
    reg [ADDR_WIDTH:0] wr_ptr_bin_next;
    reg [ADDR_WIDTH:0] wr_ptr_gray;

    // 读指针
    reg [ADDR_WIDTH:0] rd_ptr_bin;
    reg [ADDR_WIDTH:0] rd_ptr_bin_next;
    reg [ADDR_WIDTH:0] rd_ptr_gray;

    // ========================================================================
    // wire 声明 — 跨时钟域同步后的指针
    // ========================================================================
    wire [ADDR_WIDTH:0] wr_ptr_gray_sync;   // 写 Gray 同步到读时钟域
    wire [ADDR_WIDTH:0] rd_ptr_gray_sync;   // 读 Gray 同步到写时钟域

    // ========================================================================
    // 格雷码转换函数
    // ========================================================================
    function [ADDR_WIDTH:0] bin_to_gray;
        input [ADDR_WIDTH:0] bin;
        begin
            bin_to_gray = bin ^ (bin >> 1);
        end
    endfunction

    function [ADDR_WIDTH:0] gray_to_bin;
        input [ADDR_WIDTH:0] gray;
        integer i;
        begin
            gray_to_bin[ADDR_WIDTH] = gray[ADDR_WIDTH];
            for (i = ADDR_WIDTH-1; i >= 0; i = i - 1) begin
                gray_to_bin[i] = gray_to_bin[i+1] ^ gray[i];
            end
        end
    endfunction

    // ========================================================================
    // 时序逻辑：写指针寄存器
    // ========================================================================
    always @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            wr_ptr_bin[ADDR_WIDTH:0]  <= {ADDR_WIDTH+1{1'b0}};
            wr_ptr_gray[ADDR_WIDTH:0] <= {ADDR_WIDTH+1{1'b0}};
        end else begin
            wr_ptr_bin[ADDR_WIDTH:0]  <= wr_ptr_bin_next[ADDR_WIDTH:0];
            wr_ptr_gray[ADDR_WIDTH:0] <= bin_to_gray(wr_ptr_bin_next[ADDR_WIDTH:0]);
        end
    end

    // ========================================================================
    // 时序逻辑：读指针寄存器
    // ========================================================================
    always @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rd_ptr_bin[ADDR_WIDTH:0]  <= {ADDR_WIDTH+1{1'b0}};
            rd_ptr_gray[ADDR_WIDTH:0] <= {ADDR_WIDTH+1{1'b0}};
        end else begin
            rd_ptr_bin[ADDR_WIDTH:0]  <= rd_ptr_bin_next[ADDR_WIDTH:0];
            rd_ptr_gray[ADDR_WIDTH:0] <= bin_to_gray(rd_ptr_bin_next[ADDR_WIDTH:0]);
        end
    end

    // ========================================================================
    // 时序逻辑：写 RAM（块 RAM 推断，无复位）
    // ========================================================================
    always @(posedge wr_clk) begin
        if (wr_en && !full) begin
            mem[wr_ptr_bin[ADDR_WIDTH-1:0]] <= wr_data[DATA_WIDTH-1:0];
        end
    end

    // ========================================================================
    // 组合逻辑：写指针递增
    // ========================================================================
    always @(*) begin
        wr_ptr_bin_next[ADDR_WIDTH:0] = wr_ptr_bin[ADDR_WIDTH:0];
        if (wr_en && !full) begin
            wr_ptr_bin_next[ADDR_WIDTH:0] = wr_ptr_bin[ADDR_WIDTH:0] + 1'b1;
        end
    end

    // ========================================================================
    // 组合逻辑：读指针递增
    // ========================================================================
    always @(*) begin
        rd_ptr_bin_next[ADDR_WIDTH:0] = rd_ptr_bin[ADDR_WIDTH:0];
        if (rd_en && !empty) begin
            rd_ptr_bin_next[ADDR_WIDTH:0] = rd_ptr_bin[ADDR_WIDTH:0] + 1'b1;
        end
    end

    // ========================================================================
    // 读数据输出（组合逻辑）
    // ========================================================================
    assign rd_data[DATA_WIDTH-1:0] = mem[rd_ptr_bin[ADDR_WIDTH-1:0]];

    // ========================================================================
    // 满/空标志
    // ========================================================================
    assign full  = (wr_ptr_gray[ADDR_WIDTH:ADDR_WIDTH-1] == ~rd_ptr_gray_sync[ADDR_WIDTH:ADDR_WIDTH-1]) &&
                   (wr_ptr_gray[ADDR_WIDTH-2:0] ==  rd_ptr_gray_sync[ADDR_WIDTH-2:0]);
    assign empty = (rd_ptr_gray[ADDR_WIDTH:0] == wr_ptr_gray_sync[ADDR_WIDTH:0]);

    // ========================================================================
    // 几乎满/空标志
    // ========================================================================
    generate
        if (ENABLE_ALMOST_FLAGS) begin : gen_almost
            wire [ADDR_WIDTH:0] wr_count_int;
            wire [ADDR_WIDTH:0] rd_count_int;

            assign wr_count_int[ADDR_WIDTH:0] = wr_ptr_bin[ADDR_WIDTH:0] - gray_to_bin(rd_ptr_gray_sync[ADDR_WIDTH:0]);
            assign rd_count_int[ADDR_WIDTH:0] = gray_to_bin(wr_ptr_gray_sync[ADDR_WIDTH:0]) - rd_ptr_bin[ADDR_WIDTH:0];

            assign wr_count[ADDR_WIDTH:0] = wr_count_int[ADDR_WIDTH:0];
            assign rd_count[ADDR_WIDTH:0] = rd_count_int[ADDR_WIDTH:0];

            assign almost_full  = (wr_count_int[ADDR_WIDTH:0] >= ALMOST_FULL_THRESHOLD);
            assign almost_empty = (rd_count_int[ADDR_WIDTH:0] <= ALMOST_EMPTY_THRESHOLD);
        end else begin : gen_no_almost
            assign wr_count[ADDR_WIDTH:0]     = {ADDR_WIDTH+1{1'b0}};
            assign rd_count[ADDR_WIDTH:0]     = {ADDR_WIDTH+1{1'b0}};
            assign almost_full  = 1'b0;
            assign almost_empty = 1'b0;
        end
    endgenerate

    // ========================================================================
    // 跨时钟域同步（仅异步模式使用）
    // ========================================================================
    generate
        if (FIFO_MODE == "async") begin : gen_async
            // ---- 读指针 Gray → 写时钟域 ----
            reg [ADDR_WIDTH:0] rd_gray_sync1;
            reg [ADDR_WIDTH:0] rd_gray_sync2;

            always @(posedge wr_clk or negedge wr_rst_n) begin
                if (!wr_rst_n) begin
                    rd_gray_sync1[ADDR_WIDTH:0] <= {ADDR_WIDTH+1{1'b0}};
                end else begin
                    rd_gray_sync1[ADDR_WIDTH:0] <= rd_ptr_gray[ADDR_WIDTH:0];
                end
            end

            always @(posedge wr_clk or negedge wr_rst_n) begin
                if (!wr_rst_n) begin
                    rd_gray_sync2[ADDR_WIDTH:0] <= {ADDR_WIDTH+1{1'b0}};
                end else begin
                    rd_gray_sync2[ADDR_WIDTH:0] <= rd_gray_sync1[ADDR_WIDTH:0];
                end
            end

            assign rd_ptr_gray_sync[ADDR_WIDTH:0] = rd_gray_sync2[ADDR_WIDTH:0];

            // ---- 写指针 Gray → 读时钟域 ----
            reg [ADDR_WIDTH:0] wr_gray_sync1;
            reg [ADDR_WIDTH:0] wr_gray_sync2;

            always @(posedge rd_clk or negedge rd_rst_n) begin
                if (!rd_rst_n) begin
                    wr_gray_sync1[ADDR_WIDTH:0] <= {ADDR_WIDTH+1{1'b0}};
                end else begin
                    wr_gray_sync1[ADDR_WIDTH:0] <= wr_ptr_gray[ADDR_WIDTH:0];
                end
            end

            always @(posedge rd_clk or negedge rd_rst_n) begin
                if (!rd_rst_n) begin
                    wr_gray_sync2[ADDR_WIDTH:0] <= {ADDR_WIDTH+1{1'b0}};
                end else begin
                    wr_gray_sync2[ADDR_WIDTH:0] <= wr_gray_sync1[ADDR_WIDTH:0];
                end
            end

            assign wr_ptr_gray_sync[ADDR_WIDTH:0] = wr_gray_sync2[ADDR_WIDTH:0];

        end else begin : gen_sync
            assign wr_ptr_gray_sync[ADDR_WIDTH:0] = rd_ptr_gray[ADDR_WIDTH:0];
            assign rd_ptr_gray_sync[ADDR_WIDTH:0] = wr_ptr_gray[ADDR_WIDTH:0];
        end
    endgenerate

endmodule
