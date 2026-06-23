# 规则 1：复位与时钟 (Reset & Clock)

## 核心要求

| 条目 | 要求 | 说明 |
|------|------|------|
| 复位存在性 | **必须** | 所有寄存器必须有复位逻辑 |
| 复位命名 | `rst_n` / `hresetn` / `presetn` / `rst_xxx_n` | 低电平有效，后缀 `_n`；默认用 `rst_n`，多域时用 `rst_xxx_n`（如 `rst_sys_n`） |
| 时钟命名 | `clk` / `hclk` / `pclk` / `clk_xxx` | 默认用 `clk`，多域时用 `clk_xxx`（如 `clk_sys`、`clk_spi`） |
| 时钟边沿 | **必须使用 posedge** | 禁止 negedge 除非绝对必要 |
| 敏感列表 | 必须包含复位信号 | `posedge clk or negedge rst_n` |

## 详细说明

### 1.1 为什么所有寄存器都需要复位？

- **仿真确定性**：未复位的寄存器在仿真中为 `x`（未知态），导致不可预测的行为
- **芯片可靠性**：上电后寄存器初始值不确定，可能导致功能错误或死锁
- **可测试性**：DFT（Design For Test）扫描链需要明确的复位状态

### 1.2 复位策略选择

#### 异步复位（推荐用于大多数 FPGA 设计）

```verilog
// 异步复位，同步释放（推荐模式）
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        data <= '0;
    end else begin
        data <= next_data;
    end
end
```

**优点**：
- 不依赖时钟即可复位
- 综合工具容易推断

**注意事项**：
- 复位释放时需要与时钟沿对齐，避免亚稳态
- 建议使用复位同步器：

```verilog
// 复位同步器 — 异步输入，同步输出
module reset_sync (
    input  wire clk,
    input  wire rst_n_async,   // 外部异步复位
    output wire rst_n_sync     // 内部同步复位
);
    reg rst_sync1, rst_sync2;

    always @(posedge clk or negedge rst_n_async) begin
        if (!rst_n_async) begin
            rst_sync1 <= 1'b0;
            rst_sync2 <= 1'b0;
        end else begin
            rst_sync1 <= 1'b1;
            rst_sync2 <= rst_sync1;
        end
    end

    assign rst_n_sync = rst_sync2;
endmodule
```

#### 同步复位（可选，ASIC 偏好）

```verilog
// 同步复位 — 仅依赖时钟
always @(posedge clk) begin
    if (!rst_n_sync) begin
        data <= '0;
    end else begin
        data <= next_data;
    end
end
```

### 1.3 时钟边沿选择

**禁止使用下降沿（negedge）的原因：**

1. 降低时钟占空比要求
2. 简化静态时序分析（STA）
3. FPGA 中下降沿触发可能导致额外的路由延迟
4. 与 IP 核接口兼容性更好

**例外场景**（需用户明确要求）：
- DDR（双倍数据速率）接口
- 某些高速串行接口的特殊时序要求

### 1.4 多时钟域处理

同一模块中存在多个时钟时，命名必须明确区分：

```verilog
// ✅ 正确 — 时钟命名区分域
module multi_clk_domain (
    input  wire clk_sys,      // 系统时钟 100MHz
    input  wire clk_spi,      // SPI 时钟 25MHz
    input  wire clk_mem,      // 存储器时钟 200MHz
    input  wire rst_sys_n,
    input  wire rst_spi_n,
    input  wire rst_mem_n
);
```

### 1.5 常见错误

```verilog
// ❌ 错误 1：无复位信号
always @(posedge clk) begin
    counter <= counter + 1'b1;  // 上电后 counter 值不确定
end

// ❌ 错误 2：复位命名不规范
always @(posedge clk or posedge RESET) begin  // RESET 应为 rst_n，且通常用 negedge
    if (RESET) begin  // 含义混淆
        data <= 0;
    end
end

// ❌ 错误 3：敏感列表遗漏复位
always @(posedge clk) begin  // 缺少 or negedge rst_n
    if (!rst_n) begin
        data <= 0;
    end
end
```

## 检查清单

- [ ] 模块中每个 `always @(posedge clk...)` 块是否都有复位分支？
- [ ] 复位信号名是否以 `_n` 结尾（低电平有效）？
- [ ] 时钟信号名是否清晰（`clk`/`hclk`/`pclk`）？
- [ ] 是否有 `negedge clk`？（如有，是否确有必要？）
- [ ] 多时钟域是否通过不同复位信号区分？
