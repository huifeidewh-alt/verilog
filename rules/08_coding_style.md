# 规则 6+8：命名规范与编码风格

## 核心要求

| 条目 | 要求 |
|------|------|
| 模块/信号命名 | 全小写 + 下划线（`data_valid`, `spi_master`） |
| 参数/常量 | 全大写 + 下划线（`DATA_WIDTH`, `IDLE`） |
| 低电平有效 | 后缀 `_n`（`rst_n`, `cs_n`） |
| 时钟信号 | 模板 `clk_xxx`（`clk_sys`, `clk_spi`），单域时用 `clk` |
| 复位信号 | 模板 `rst_xxx_n`，与时钟名对应：`clk_sys` ↔ `rst_sys_n` |
| wire/reg 声明 | **分组放置，禁止交叉**（全部 wire → 全部 reg） |
| 位宽标注 | 显式 `[MSB:LSB]` 位宽值 + 位宽范围，禁止 `'0`/`'1` |
| 缩进 | 4 空格，禁止 Tab |
| 单文件单模块 | 每个文件一个 module |
| 注释 | 模块头含功能描述、参数说明、端口分组注释 |

---

## 命名规范

### 基本规则

```verilog
// ✅ 正确
module spi_master;          wire data_valid;      // 小写 + 下划线
parameter DATA_WIDTH = 32;  localparam IDLE = 0;  // 全大写
wire rst_n, cs_n;                                // _n = 低有效
input  wire clk_sys, clk_spi;                    // clk_xxx 格式
input  wire rst_sys_n, rst_spi_n;                // rst_xxx_n 格式

// ❌ 错误
module SPIMaster;           // 禁止大写/驼峰
wire DataInput, filterCoeff; // 禁止驼峰
parameter data_width = 32;   // 参数应大写
wire rst, cs;               // 低有效漏 _n
```

### 常用信号名缩写

| 缩写 | 全称 | 示例 | | 缩写 | 全称 | 示例 |
|------|------|------|---|------|------|------|
| `addr` | address | `addr_in` | | `dout` | data output | `dout_data` |
| `buf` | buffer | `data_buf` | | `en` | enable | `wr_en` |
| `cfg` | config | `cfg_reg` | | `err` | error | `parity_err` |
| `cnt` | counter | `byte_cnt` | | `nxt` | next | `nxt_state` |
| `din` | data in | `din_valid` | | `rd`/`wr` | read/write | `rd_en`, `wr_data` |
| `dly` | delay | `dly_s1` | | `sel` | select | `ch_sel` |
| `ptr` | pointer | `rd_ptr` | | `sync` | synchronizer | `sync_ff` |
| `req`/`ack` | request/ack | `dma_req` | | `val`/`rdy` | valid/ready | `data_val` |

### 信号名前缀/后缀

| 前后缀 | 含义 | 示例 |
|--------|------|------|
| `_n` | 低有效 | `rst_n`, `cs_n` |
| `_i` / `_o` | 输入/输出 | `data_i`, `data_o` |
| `_r` | 寄存器输出 | `data_r` |
| `_dN` | 延迟 N 拍 | `data_d1`, `data_d2` |
| `_next` / `_prev` | 下一/前一状态 | `state_next` |
| `_sync` | 同步后 | `async_in_sync` |

---

## 编码风格

### 代码结构模板

```verilog
// ============================================================================
// Module Name   : module_name
// Description   : 一句话功能描述
// Clock Domain  : clk_sys (100MHz)
// Reset Domain  : rst_sys_n (async active low)
// ============================================================================

module module_name #(
    parameter DATA_WIDTH = 8,
    parameter PIPE_STAGE = 2
)(
    // 时钟与复位
    input  wire                     clk,
    input  wire                     rst_n,
    // 输入接口
    input  wire [DATA_WIDTH-1:0]    data_in,
    input  wire                     data_val,
    // 输出接口
    output wire [DATA_WIDTH-1:0]    data_out,
    output wire                     data_rdy
);
    // ====================================================================
    // wire 声明（全部集中）
    // ====================================================================
    wire processing_done;

    // ====================================================================
    // reg 声明（全部集中）
    // ====================================================================
    reg [DATA_WIDTH-1:0] data_buf;

    // ====================================================================
    // 时序逻辑
    // ====================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            data_buf[DATA_WIDTH-1:0] <= {DATA_WIDTH{1'b0}};
        end else if (data_val) begin
            data_buf[DATA_WIDTH-1:0] <= data_in[DATA_WIDTH-1:0];
        end
    end

    // ====================================================================
    // 组合逻辑
    // ====================================================================
    assign processing_done = /* ... */;

    // ====================================================================
    // 输出赋值
    // ====================================================================
    assign data_out[DATA_WIDTH-1:0] = data_buf[DATA_WIDTH-1:0];
    assign data_rdy = processing_done;

endmodule
```

### 显式位宽（禁止隐式写法）

```verilog
// ❌
data_buf <= '0;                       // 位宽不明确
assign merged = {high, low};          // 拼接元素没范围
assign data_buf = data_in;            // 两端都没位宽

// ✅
data_buf[15:0] <= 16'd0;
assign merged[31:0] = {high[15:0], low[15:0]};
assign data_buf[15:0] = data_in[15:0];
```

### 端口声明

```verilog
// ✅ 每个端口一行，分组注释，方向明确
input  wire [7:0]  data_in,      // ❌ 端口不应挤在同一行
output wire [15:0] data_out,
```

### 参数与 `define`

```verilog
// ✅ parameter 优先
parameter DATA_WIDTH = 16;
localparam IDLE = 3'd0;

// ❌ 禁止用 `define 替代 parameter
`define DATA_WIDTH 16  // 全局污染，难以覆盖
```

---

## 检查清单

- [ ] 模块名/信号名全小写+下划线？参数/常量全大写？
- [ ] 低有效信号用 `_n` 后缀？时钟 `clk_xxx` / 复位 `rst_xxx_n` 对应？
- [ ] wire 和 reg 声明分区，无交叉混合？
- [ ] 所有赋值显式位宽 `[MSB:LSB]`？无 `'0`/`'1`？
- [ ] 拼接元素均标位宽范围？
- [ ] 4 空格缩进？单文件单模块？
- [ ] 用 `parameter`/`localparam`，无 `` `define`` 替代？
