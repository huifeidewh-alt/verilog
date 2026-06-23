# 规则 3：case 语句规范 (Case Statement)

## 核心要求

| 条目 | 要求 | 说明 |
|------|------|------|
| `default` 分支 | **必须存在** | 每个 `case`/`casez`/`casex` 都必须有 `default` |
| 默认值设定 | 安全值 | `default` 应赋安全值（全0或保持） |
| `casex` 使用 | **禁止** | 使用 `casez` 替代，或在 SystemVerilog 中使用 `case (...) inside` |
| `full_case` / `parallel_case` | 避免 | 使用 `default` 替代综合指令 |

## 详细说明

### 3.1 为什么必须添加 default？

**无 `default` 的后果：**

```verilog
// ❌ 错误 — 无 default，综合出 latch
always @(*) begin
    case (sel)
        2'b00: out = a;
        2'b01: out = b;
        2'b10: out = c;
        // 当 sel = 2'b11 时，out 保持原值 → 综合出 latch！
    endcase
end
```

综合工具在没有 `default` 时，会推断需要"保持"当前值——这就产生了 latch，而 latch 在数字设计中通常是要避免的（时序难分析、对毛刺敏感）。

### 3.2 正确的写法

```verilog
// ✅ 正确 — 包含 default，不会产生 latch
always @(*) begin
    case (sel)
        2'b00: out = a;
        2'b01: out = b;
        2'b10: out = c;
        default: out = '0;   // 所有未覆盖的情况输出 0
    endcase
end
```

### 3.3 default 赋什么值？

根据场景选择合适的默认值：

```verilog
// 场景 1：数据通路 → 默认全 0
always @(*) begin
    case (opcode)
        ADD: result = a + b;
        SUB: result = a - b;
        default: result = '0;
    endcase
end

// 场景 2：控制状态机 → 默认保持当前状态
always @(*) begin
    next_state = state;  // 默认保持
    case (state)
        IDLE: if (start) next_state = PROC;
        PROC: if (done)  next_state = DONE;
        DONE: if (ack)   next_state = IDLE;
        default: next_state = IDLE;  // 异常情况回到 IDLE
    endcase
end

// 场景 3：独热码状态机 → 默认回到安全状态
always @(*) begin
    case (1'b1)  // 独热码 case（reverse case）
        state[0]: next_state = condition_a ? STATE1 : STATE0;
        state[1]: next_state = condition_b ? STATE2 : STATE1;
        state[2]: next_state = STATE0;
        default:   next_state = STATE0;  // 无效状态恢复到 IDLE
    endcase
end
```

### 3.4 case 变体的使用约束

| 变体 | 使用建议 | 说明 |
|------|----------|------|
| `case` | ✅ 推荐 | 精确匹配 |
| `casez` | ✅ 可用 | 处理无关位（`?`/`z`），需加 `default` |
| `casex` | ❌ 禁止 | `x` 会匹配任何值，容易隐藏 bug |
| `case (...) inside` | ✅ 推荐 (SV) | SystemVerilog 推荐替代方案 |

```verilog
// casez 的正确用法（优先级编码器）
always @(*) begin
    casez (irq_req)
        4'b???1: irq_num = 2'd0;  // bit0 最高优先级
        4'b??10: irq_num = 2'd1;
        4'b?100: irq_num = 2'd2;
        4'b1000: irq_num = 2'd3;
        default: irq_num = 2'd0;
    endcase
end
```

```verilog
// SystemVerilog: case inside 替代 casex
always_comb begin
    case (state) inside
        IDLE:           next_state = start ? WORK : IDLE;
        [WORK:DONE]:    next_state = STATE_MACHINE_LOGIC;  // 范围匹配
        default:        next_state = IDLE;
    endcase
end
```

### 3.5 常见错误

```verilog
// ❌ 错误 1：遗漏 default
always @(*) begin
    case (state)
        2'd0: out = 8'h00;
        2'd1: out = 8'hFF;
        // 缺少 default！
    endcase
end

// ❌ 错误 2：default 为空
always @(*) begin
    case (state)
        2'd0: out = 8'h00;
        2'd1: out = 8'hFF;
        default: ;  // 空操作 → 仍然产生 latch！
    endcase
end

// ❌ 错误 3：使用 casex 导致过度匹配
always @(*) begin
    casex (control)
        4'b01xx: out = mode1;  // 匹配 0100~0111，但也会匹配 01x0（x为不定态）！
        default:  out = mode0;
    endcase
end
```

### 3.6 综合指令的替代

有些设计者使用 `// synopsys full_case parallel_case` 等综合指令，这些应被 `default` 替代：

```verilog
// ❌ 不推荐：依赖综合指令
always @(*) begin
    case (sel)  // synopsys full_case parallel_case
        2'b00: out = a;
        2'b01: out = b;
        2'b10: out = c;
    endcase
end

// ✅ 推荐：使用 default 完成等价功能
always @(*) begin
    case (sel)
        2'b00: out = a;
        2'b01: out = b;
        2'b10: out = c;
        default: out = '0;  // 实现 full_case 语义
    endcase
end
```

## 检查清单

- [ ] 每个 `case`/`casez` 是否都有 `default`？
- [ ] `default` 是否赋予了有意义的安全值（而非空操作）？
- [ ] 是否使用了 `casex`？（应替换为 `casez` 或 `case inside`）
- [ ] 是否依赖综合指令（`full_case`/`parallel_case`）而非 `default`？
