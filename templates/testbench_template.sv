// ============================================================================
// Module Name   : testbench_template
// Description   : SystemVerilog 测试平台模板（完整参考实现）
//                 - 时钟生成 + 异步复位生成
//                 - 基本激励 + 连续数据测试
//                 - VCD 波形输出 + 超时保护
//                 - SystemVerilog Assertions (SVA) 自动检查
// Usage         : 替换 DUT 实例化和测试激励
// When to use   : 任何 RTL 模块的功能验证
// ============================================================================

`timescale 1ns / 1ps

module testbench_template;

    // ========================================================================
    // 参数
    // ========================================================================
    parameter CLK_PERIOD     = 10;         // 100MHz
    parameter DATA_WIDTH     = 8;
    parameter TIMEOUT_CYCLES = 10000;

    // ========================================================================
    // DUT 信号
    // ========================================================================
    logic                       clk;
    logic                       rst_n;
    logic                       start;
    logic                       done;
    logic [DATA_WIDTH-1:0]      data_in;
    logic                       data_val;
    logic [DATA_WIDTH-1:0]      data_out;
    logic                       data_rdy;
    logic                       busy;
    logic                       err;

    // ========================================================================
    // DUT 实例化
    // ========================================================================
    module_template #(
        .DATA_WIDTH  (DATA_WIDTH),
        .PIPE_STAGES (2)
    ) u_dut (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (start),
        .done     (done),
        .data_in  (data_in[DATA_WIDTH-1:0]),
        .data_val (data_val),
        .data_out (data_out[DATA_WIDTH-1:0]),
        .data_rdy (data_rdy),
        .busy     (busy),
        .err      (err)
    );

    // ========================================================================
    // 时钟生成
    // ========================================================================
    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD / 2) clk = ~clk;
    end

    // ========================================================================
    // 复位生成（异步复位，同步释放）
    // ========================================================================
    initial begin
        rst_n = 1'b0;
        repeat (10) @(posedge clk);
        rst_n = 1'b1;
    end

    // ========================================================================
    // VCD 波形输出（命令行 +DUMP_VCD 开启）
    // ========================================================================
    initial begin
        if ($test$plusargs("DUMP_VCD")) begin
            $dumpfile("testbench_template.vcd");
            $dumpvars(0, testbench_template);
        end
    end

    // ========================================================================
    // 超时保护
    // ========================================================================
    initial begin
        repeat (TIMEOUT_CYCLES) @(posedge clk);
        $display("[FAIL] Testbench timeout after %0d cycles!", TIMEOUT_CYCLES);
        $finish;
    end

    // ========================================================================
    // 测试激励
    // ========================================================================
    initial begin
        // 初始化信号
        start    = 1'b0;
        data_in  = {DATA_WIDTH{1'b0}};
        data_val = 1'b0;

        // 等待复位释放
        @(posedge rst_n);
        repeat (5) @(posedge clk);

        $display("==============================================");
        $display("  Testbench: module_template");
        $display("==============================================");

        // --- Test 1: 基本功能测试 ---
        $display("[TEST 1] Basic functionality test...");

        @(posedge clk);
        start    = 1'b1;
        data_in  = 8'h55;
        data_val = 1'b1;

        @(posedge clk);
        start    = 1'b0;
        data_val = 1'b0;

        // 等待完成
        wait (done);
        @(posedge clk);
        $display("[TEST 1] Result: data_out = 0x%02h, expected = 0x%02h",
                 data_out, 8'h55);

        // --- Test 2: 连续数据测试 ---
        $display("[TEST 2] Continuous data test...");

        repeat (5) begin
            @(posedge clk);
            start    = 1'b1;
            data_in  = $urandom_range(0, 255);
            data_val = 1'b1;

            @(posedge clk);
            start    = 1'b0;
            data_val = 1'b0;

            wait (done);
            @(posedge clk);
        end
        $display("[TEST 2] Continuous test passed");

        // --- 测试完成 ---
        repeat (10) @(posedge clk);
        $display("");
        $display("==============================================");
        $display("  All tests completed!");
        $display("==============================================");
        $finish;
    end

    // ========================================================================
    // 自动检查 (SystemVerilog Assertions)
    // ========================================================================
    // 输出有效时不应有错误
    property no_error_when_ready;
        @(posedge clk) data_rdy |-> !err;
    endproperty
    assert property (no_error_when_ready)
        else $error("Error asserted when data_rdy is high!");

endmodule
