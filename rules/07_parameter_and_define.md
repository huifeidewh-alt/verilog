# 规则 7：parameter 与 define (Parameter & Define)

## 核心要求

| 条目 | 要求 | 说明 |
|------|------|------|
| 参数定义 | **优先使用 `parameter`** | 避免全局宏污染 |
| 常量命名 | **大写** | `DATA_WIDTH`, `MAX_DEPTH` |
| 作用域 | **模块级**（parameter）优于**全局**（define） | 模块化、可复用 |
| 内部常量 | 使用 `localparam` | 不可被外部重载 |

## 详细说明

### 7.1 parameter vs define

| 特性 | `parameter` | `` `define`` |
|------|-------------|-------------|
| 作用域 | 模块内部 | **全局**（整个编译单元） |
| 可重载 | ✅ 实例化时可通过 `#()` 覆盖 | ❌ 需要重新编译 |
| 类型安全 | ✅ 有数据类型 | ❌ 纯文本替换 |
| 调试 | ✅ 易追踪 | ❌ 宏展开后难以定位 |
| 命名空间 | ✅ 模块级隔离 | ❌ 全局污染 |

### 7.2 parameter 使用规范

#### 基本用法

```verilog
// ✅ 正确：模块参数化
module fifo_sync #(
    parameter DATA_WIDTH = 8,      // 数据位宽
    parameter FIFO_DEPTH  = 16,    // FIFO 深度
    parameter ALMOST_FULL_THRESHOLD = 12  // 几乎满阈值
)(
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  wr_en,
    input  wire [DATA_WIDTH-1:0] wr_data,
    input  wire                  rd_en,
    output wire [DATA_WIDTH-1:0] rd_data,
    output wire                  full,
    output wire                  empty,
    output wire                  almost_full
);
    // 内部常量使用 localparam（不能被外部重载）
    localparam ADDR_WIDTH = $clog2(FIFO_DEPTH);
    localparam IDLE = 2'b00;
    localparam WRITE = 2'b01;

    // ...
endmodule

// 实例化时覆盖参数
fifo_sync #(
    .DATA_WIDTH(16),
    .FIFO_DEPTH(64)
) u_fifo (
    .clk    (clk),
    .rst_n  (rst_n),
    // ...
);
```

#### 参数类型

```verilog
// ✅ 有类型的参数
module example #(
    parameter int       COUNT = 10,        // 整数
    parameter real      VOLTAGE = 3.3,     // 实数（仿真用）
    parameter bit       FEATURE_EN = 1'b1, // 位
    parameter string    VERSION = "1.0",    // 字符串
    parameter logic [7:0] DEFAULT_ID = 8'hA5 // 逻辑向量
) (...);
```

#### localparam 使用

```verilog
// localparam：模块内部常量，不能被外部重载
module counter #(
    parameter MAX_VALUE = 255
)(
    input  wire clk,
    input  wire rst_n,
    output wire [7:0] count
);
    // 从 parameter 派生，但不需要外部修改
    localparam COUNT_WIDTH = $clog2(MAX_VALUE + 1);
    localparam ZERO = '0;

    // 状态机编码（不应被外部修改）
    localparam S_IDLE  = 2'b00;
    localparam S_COUNT = 2'b01;
    localparam S_DONE  = 2'b10;
endmodule
```

### 7.3 define 的有限使用场景

`define 仅在以下场景可以接受：

1. **全局常量**（如芯片版本号）
2. **条件编译**（`ifdef / `ifndef）
3. **包含防护**（`ifndef ... define ... endif）

```verilog
// ✅ 可接受的 define 用法

// 1. 包含防护
`ifndef MY_MODULE_V
`define MY_MODULE_V
// module code here
`endif

// 2. 条件编译
`define SIMULATION
// `define FPGA_BUILD

module dpr_memory (
    // ...
);
`ifdef SIMULATION
    // 仿真用的大容量存储模型
    reg [DATA_WIDTH-1:0] mem [0:1023];
`else
    // FPGA 实际使用的存储
    (* ram_style = "block" *) reg [DATA_WIDTH-1:0] mem [0:255];
`endif
endmodule

// 3. 全局版本号
`define CHIP_VERSION 8'h03
`define BUILD_DATE   "2024-06-15"
```

### 7.4 define 应该避免的场景

```verilog
// ❌ 错误：用 define 定义模块参数
`define DATA_WIDTH 32
`define ADDR_WIDTH 16
`define FIFO_DEPTH 256

module fifo (
    input  wire [`DATA_WIDTH-1:0] data_in,   // 依赖全局 define！
    // ...
);
// 问题：如果在另一个文件修改了 DATA_WIDTH，这里的值也变了
// 正确做法：使用 parameter
```

### 7.5 参数化设计模板

```verilog
// ✅ 完整的参数化模块示例
module param_adder_tree #(
    parameter NUM_INPUTS = 8,               // 输入数量
    parameter DATA_WIDTH = 16,              // 数据位宽
    parameter PIPELINE_EN = 1,              // 流水线使能
    parameter SATURATION_EN = 1             // 饱和使能
)(
    input  wire                             clk,
    input  wire                             rst_n,
    input  wire [NUM_INPUTS*DATA_WIDTH-1:0] data_in,
    input  wire                             data_val,
    output wire [DATA_WIDTH-1:0]            data_out,
    output wire                             data_rdy
);
    // 派生参数
    localparam LEVEL_NUM    = $clog2(NUM_INPUTS);
    localparam SUM_WIDTH    = DATA_WIDTH + LEVEL_NUM;
    localparam PIPELINE_NUM = PIPELINE_EN ? LEVEL_NUM : 0;

    // 生成块
    generate
        if (PIPELINE_EN) begin : gen_pipe
            // 流水线实现
            // ...
        end else begin : gen_comb
            // 组合逻辑实现
            // ...
        end
    endgenerate
endmodule
```

### 7.6 constants package（SystemVerilog 推荐）

```verilog
// ✅ SystemVerilog 推荐：使用 package 管理常量
package my_chip_pkg;
    // 全局参数
    parameter DATA_WIDTH    = 32;
    parameter ADDR_WIDTH    = 16;
    parameter FIFO_DEPTH    = 256;

    // 枚举
    typedef enum logic [1:0] {
        STATE_IDLE,
        STATE_WORK,
        STATE_DONE,
        STATE_ERROR
    } fsm_state_t;

    // 结构体
    typedef struct packed {
        logic [7:0]  opcode;
        logic [23:0] addr;
    } instruction_t;
endpackage

// 使用 package
module cpu (
    import my_chip_pkg::*;  // 导入所有
    input  wire [DATA_WIDTH-1:0] data_in,
    // ...
);
```

## 检查清单

- [ ] 是否优先使用了 `parameter` 而非 `` `define``？
- [ ] `parameter` 和 `localparam` 是否使用大写命名？
- [ ] 模块是否支持通过参数配置？(parameterization)
- [ ] `` `define`` 是否仅用于条件编译和包含防护？
- [ ] 是否有重复定义（同一个值在多个模块中定义）？考虑提取到 package
