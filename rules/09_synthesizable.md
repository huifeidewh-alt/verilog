# 规则 9：可综合性 (Synthesizability)

## 核心要求

| 条目 | 要求 | 说明 |
|------|------|------|
| 文件类型判断 | **必须先确认** | 读取设计规格书中的"文件类型"字段，区分设计文件与验证文件 |
| 设计文件 | **必须 100% 可综合** | 禁止任何仿真专用语法 |
| 验证文件 | 可使用仿真语法 | testbench / 仿真模型可使用 `initial`、`$readmemh` 等 |
| 不可综合语法 | **设计文件中严禁** | 见下方详细列表 |

## 详细说明

### 9.1 文件类型判断（最重要）

在生成代码前，**必须**先读取设计规格书 (design_spec_template.md) 中"模块元信息"的"文件类型"字段：

```
| 文件类型 (必填) | [x] 设计文件 (可综合)    [ ] 验证文件 (testbench/仿真) |
```

- **设计文件 (可综合)**：将用于 FPGA 综合 / ASIC 流片，必须严格遵守可综合性规则
- **验证文件 (testbench/仿真)**：仅用于仿真验证，可以使用仿真专用语法

> ⚠️ 如果设计规格书中**未填写**文件类型，**默认视为设计文件**，严格按可综合规则执行。

### 9.2 不可综合语法（设计文件中禁止）

以下语法在**设计文件**中**严禁使用**：

#### 9.2.1 `initial` 块

```verilog
// ❌ 禁止：initial 块不可综合（设计文件中）
initial begin
    data <= 8'd0;
    $readmemh("init.hex", mem);
end

// ✅ 正确：用复位实现初始化
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        data[7:0] <= 8'd0;
    end else begin
        data[7:0] <= next_data[7:0];
    end
end
```

#### 9.2.2 `$readmemh` / `$readmemb` / 文件操作

```verilog
// ❌ 禁止：$readmemh 依赖外部文件，综合工具不支持（设计文件中）
initial $readmemh("rom_init.hex", rom);

// ✅ 正确方案 1：case 语句实现 ROM（适用于小规模 LUT）
always @(*) begin
    case (addr)
        4'd0: data = 16'h7FFF;
        4'd1: data = 16'h7FFE;
        // ...
        default: data = 16'h0000;
    endcase
end

// ✅ 正确方案 2：利用信号对称性压缩存储（如 cos 四分之一波对称）
// 仅存储 1/4 周期，通过象限译码恢复全周期

// ✅ 正确方案 3：使用综合约束文件（.coe / .mif）
// 在综合工具中通过 IP 核或约束文件加载 ROM 初值，
// RTL 中只声明 ROM 阵列但不包含 initial/$readmemh
```

#### 9.2.3 仿真系统函数

```verilog
// ❌ 禁止（设计文件中）
$display("...");     // 显示
$monitor("...");     // 监视
$time / $realtime;   // 时间查询
$stop / $finish;     // 停止/结束仿真
$random;             // 随机数
$fopen / $fclose;    // 文件操作
$dumpvars;           // VCD 波形
$assert;             // 断言（设计文件中通常不用）
```

#### 9.2.4 仿真时序控制

```verilog
// ❌ 禁止（设计文件中）
#5 data = 8'd0;      // 延迟
@(posedge clk);      // 事件等待
wait (ready);        // 条件等待
forever #10 clk=~clk;// 无限循环延迟
```

#### 9.2.5 不可综合的循环

```verilog
// ❌ 禁止：循环边界不可静态确定（设计文件中）
for (i = 0; i < runtime_val; i = i + 1) begin
    // 迭代次数依赖变量 → 不可综合
end

// ✅ 正确：循环边界为编译时常量
for (i = 0; i < 8; i = i + 1) begin
    // 迭代次数固定 → 可综合（展开为组合逻辑）
end
```

#### 9.2.6 分层引用 (Hierarchical Reference)

```verilog
// ❌ 禁止：跨模块层次引用（设计文件中）
assign flag = top.sub_module.internal_signal;  // XMR（跨模块引用）
```

### 9.3 特殊情况：ROM/RAM 初始化

ROM/RAM 初始化是设计文件中需要存储初值的常见场景：

| 方案 | 可综合性 | 适用场景 |
|------|----------|----------|
| `initial $readmemh` | ❌ 大部分综合工具不支持 | 仅仿真 |
| `always @(*) case` | ✅ 通用 | 小规模 LUT (< 512 条目) |
| 信号对称压缩 | ✅ 推荐 | cos/sin 等有对称性的函数 |
| `.coe` / `.mif` + IP 核 | ✅ 工具相关 | 大规模 ROM (BRAM) |
| `generate` + 函数计算 | ✅ (SV) | 可用数学公式表达的初值 |
| 寄存器复位默认值 | ✅ 通用 | 简单的初始状态 |

#### 9.3.1 存储方案选择指南：寄存器 vs BRAM

设计 LUT/ROM 时，首先根据存储总量选择实现方式：

| 存储总量 | 推荐方案 | 读取延迟 | FPGA 资源 | ASIC 等效 |
|----------|----------|----------|-----------|-----------|
| **< 1 Kbit** (≤64×16) | 寄存器阵列 / 分布式 RAM | 0 cycle (组合读) | 少量 LUT | DFF + MUX |
| **1 ~ 16 Kbit** | 分布式 RAM / `case` 语句 | 0 cycle | 几十到 256 LUT | DFF + 大 MUX (面积大) |
| **16 ~ 128 Kbit** | **Block RAM (BRAM)** | 1 cycle (寄存输出) | 1-4 BRAM36 | SRAM macro |
| **> 128 Kbit** | 多个 BRAM / 外部存储 | 1-2 cycle | 多个 BRAM | 大 SRAM / 外部 DRAM |

**面积效率参考**（以 Xilinx 7-series 为例）：

| 条目数 × 位宽 | 总 bit 数 | 寄存器 (FF) | 分布式 RAM (LUT) | BRAM |
|---------------|-----------|-------------|------------------|------|
| 64 × 16 | 1 Kbit | 1,024 FF | 16 LUT | 浪费，用 LUTRAM |
| 256 × 16 | 4 Kbit | 4,096 FF | 64 LUT | 浪费，用 LUTRAM |
| **512 × 16** | **8 Kbit** | 8,192 FF | 128 LUT | 1 BRAM18 (可接受) |
| **1024 × 16** | **16 Kbit** | 16,384 FF | 256 LUT | **1 BRAM18 (推荐)** |
| **2048 × 16** | **32 Kbit** | 32,768 FF | 512 LUT | **1 BRAM36 (强烈推荐)** |
| 4096 × 16 | 64 Kbit | 65,536 FF | 1024 LUT | 2 BRAM36 |

**关键原则**：

1. **组合读 vs 寄存读**：寄存器/分布式 RAM 是组合读（同周期出数据），BRAM 是寄存读（下一周期出数据）。选择 BRAM 意味着数据通路**多加 1 cycle 延迟**，下游逻辑需要相应调整。

2. **BRAM 推断写法**（FPGA 综合工具自动推断）：

```verilog
// ✅ BRAM 推断模板：寄存读
reg [15:0] rom [0:2047];
reg [15:0] rom_out;

always @(posedge clk) begin
    rom_out <= rom[addr];  // 同步读 → 推断为 BRAM
end

// ✅ 分布式 RAM 推断模板：组合读
reg [15:0] rom [0:255];
wire [15:0] rom_out;

assign rom_out = rom[addr];  // 组合读 → 推断为 LUTRAM
```

3. **RTL 代码不需要改结构，只改读时序**：从 `assign dout = rom[addr]`（组合读）改为 `dout <= rom[addr]`（寄存读）即可切换存储类型。

4. **．coe / .mif 初始化**：当使用 BRAM IP 核时，初始值通过 `.coe` (Xilinx) 或 `.mif` (Intel) 文件指定，RTL 中不出现 `initial`。

### 9.4 验证文件中的例外

验证文件（testbench）中**允许**使用：

```verilog
// ✅ 验证文件允许
module tb_top;
    reg clk;
    reg rst_n;
    
    // initial 块生成时钟/复位
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end
    
    initial begin
        rst_n = 0;
        #100 rst_n = 1;
    end
    
    // 加载测试数据
    initial $readmemh("test_data.hex", test_mem);
    
    // 使用系统函数
    initial begin
        $dumpfile("wave.vcd");
        $dumpvars(0, tb_top);
        $monitor("time=%0t data=%h", $time, data);
    end
    
    // SVA 断言
    assert property (@(posedge clk) data_valid |=> data_out == $past(data_in));
endmodule
```

## 检查清单

- [ ] 是否已读取设计规格书中的"文件类型"字段？
- [ ] 如果是**设计文件**：是否**完全没有** `initial` 块？
- [ ] 如果是**设计文件**：是否**完全没有** `$readmemh`/`$readmemb`？
- [ ] 如果是**设计文件**：是否**完全没有** `$display`/`$monitor`/`$time` 等仿真函数？
- [ ] 如果是**设计文件**：是否**完全没有** `#` 延迟 / `@` 事件等待？
- [ ] ROM 初始化是否使用了可综合的方案（case/symmetry/.coe）？
- [ ] 如果是**验证文件**：是否合理使用了仿真语法？
- [ ] 循环边界是否都是编译时常量（非变量）？
