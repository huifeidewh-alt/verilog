# 规则 2：always 块使用规范 (Always Block Usage)

## 核心要求

| 条目 | 要求 | 说明 |
|------|------|------|
| 寄存器粒度 | 一个 always 块控制一个寄存器（或紧密相关组） | 禁止大杂烩 |
| 组合/时序分离 | 组合逻辑和时序逻辑必须在不同 always 块 | 清晰可读 |
| 阻塞/非阻塞 | 时序逻辑用 `<=`，组合逻辑用 `=` | 避免仿真-综合不匹配 |

## 详细说明

### 2.1 一个寄存器一个 always 块

**核心原则**：每个 always 块应只描述**一个寄存器的行为**，除非多个寄存器间有紧密的逻辑关联。

**允许合并的情况（紧密相关）：**

```verilog
// ✅ 允许 — 同步链（功能相同，级联关系）
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        sync1 <= 1'b0;
        sync2 <= 1'b0;
    end else begin
        sync1 <= async_in;
        sync2 <= sync1;
    end
end

// ✅ 允许 — 延迟链（功能相同，级联关系）
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        dly1 <= '0;
        dly2 <= '0;
        dly3 <= '0;
    end else begin
        dly1 <= data_in;
        dly2 <= dly1;
        dly3 <= dly2;
    end
end

// ✅ 允许 — 计数器和其溢出标志（紧密关联）
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        cnt <= '0;
        cnt_max <= 1'b0;
    end else begin
        {cnt_max, cnt} <= cnt + 1'b1;  // 利用进位链
    end
end
```

**禁止合并的情况：**

```verilog
// ❌ 禁止 — 三个完全不相关的功能混在一起
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        uart_tx_data <= '0;
        spi_cs       <= 1'b1;
        filter_coeff <= 16'h3FFF;
        led_state    <= 2'b00;
    end else begin
        // UART、SPI、滤波器、LED — 属于四个不同的功能域
        uart_tx_data <= /* UART逻辑 */;
        spi_cs       <= /* SPI逻辑 */;
        filter_coeff <= /* 滤波器逻辑 */;
        led_state    <= /* LED逻辑 */;
    end
end
```

### 2.2 时序逻辑与组合逻辑分离

```verilog
// ✅ 正确的三段式状态机结构

// 第一段：状态寄存器（时序逻辑）
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state <= IDLE;
    end else begin
        state <= next_state;
    end
end

// 第二段：下一状态逻辑（组合逻辑）
always @(*) begin
    next_state = state;  // 默认保持
    case (state)
        IDLE: if (start) next_state = WORK;
        WORK: if (done)  next_state = IDLE;
        default: next_state = IDLE;
    endcase
end

// 第三段：输出逻辑（组合逻辑）
always @(*) begin
    data_out = '0;
    done     = 1'b0;
    case (state)
        WORK: begin
            data_out = processed_data;
            done     = processing_done;
        end
        default: ;
    endcase
end
```

### 2.3 阻塞赋值 vs 非阻塞赋值

| 场景 | 赋值方式 | 原因 |
|------|----------|------|
| `always @(posedge clk ...)` | `<=` (非阻塞) | 正确描述寄存器行为 |
| `always @(*)` (组合逻辑) | `=` (阻塞) | 正确描述组合逻辑行为 |
| `assign` (连续赋值) | `=` | 本身就是阻塞语义 |

```verilog
// ❌ 错误：时序逻辑中使用阻塞赋值
always @(posedge clk) begin
    a = b;        // 错误！应使用 a <= b
    c = a;        // 这会导致 b 的值直接传到 c，跳过了寄存器
end

// ✅ 正确：时序逻辑使用非阻塞赋值
always @(posedge clk) begin
    a <= b;       // a 在下个时钟沿才更新
    c <= a;       // c 得到的是 a 上一个周期的值
end
```

### 2.4 综合 vs 仿真差异

非阻塞赋值 `<=` 和阻塞赋值 `=` 在仿真中的行为差异：

```verilog
// 示例说明差异
reg [7:0] a, b, c;

// 使用阻塞赋值（组合逻辑风格）
always @(*) begin
    a = data_in;
    b = a;
    c = b;
end
// 结果: a = data_in, b = data_in, c = data_in（同时更新）

// 使用非阻塞赋值（时序逻辑风格）
always @(posedge clk) begin
    a <= data_in;
    b <= a;
    c <= b;
end
// 结果: a = data_in(t-1), b = a(t-1), c = b(t-1)（移位寄存器）
```

## 检查清单

- [ ] 是否每个 always 块只控制功能相关的一组寄存器？
- [ ] 是否有时序逻辑和组合逻辑混合在同一 always 块的情况？
- [ ] 时序逻辑是否使用非阻塞赋值 `<=`？
- [ ] 组合逻辑是否使用阻塞赋值 `=`？
- [ ] 是否避免了在同一个 always 块中混用 `<=` 和 `=`？
