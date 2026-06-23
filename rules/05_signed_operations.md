# 规则 5：有符号运算 (Signed Operations)

## 核心要求

| 条目 | 要求 | 说明 |
|------|------|------|
| 符号扩展 | **必须手动** | 禁止依赖工具自动推断 |
| `$signed()` | 谨慎使用 | 显式声明，明确范围 |
| 混合符号运算 | **禁止** | 统一转为有符号或无符号 |
| 比较运算 | 注意符号 | 有符号和无符号比较结果不同 |

## 详细说明

### 5.1 为什么必须手动符号扩展？

Verilog 的类型系统对有符号/无符号的处理存在隐患：

1. **默认无符号**：未声明 `signed` 的 `wire`/`reg` 默认为 `unsigned`
2. **运算时推断不确定**：两个不同位宽的操作数运算时，结果位宽和符号由上下文决定
3. **不同工具行为可能不同**：不同综合/仿真工具对符号扩展的处理可能存在细微差异

**核心原则：永远自己控制符号扩展，不依赖工具。**

### 5.2 手动符号扩展的正确方式

#### 加法运算

```verilog
// ✅ 正确：加法前手动符号扩展
wire signed [7:0] a, b;
wire signed [8:0] sum;

// 方法 1：使用拼接运算符（最推荐，意图明确）
assign sum = {a[7], a} + {b[7], b};

// 方法 2：使用 $signed 配合扩展
assign sum = $signed({a[7], a}) + $signed({b[7], b});

// ❌ 错误：依赖工具推断
assign sum = a + b;  // 可能不按预期符号扩展
```

#### 乘法运算

```verilog
// ✅ 正确：乘法前符号扩展
wire signed [7:0]  a, b;
wire signed [15:0] product;

// 手动扩展
wire signed [15:0] a_ext, b_ext;
assign a_ext = {{8{a[7]}}, a};  // 符号位复制 8 次
assign b_ext = {{8{b[7]}}, b};
assign product = a_ext * b_ext;
```

**乘法位宽规则表：**

| 输入A | 输入B | 输出（无符号）| 输出（有符号）|
|-------|-------|--------------|--------------|
| N bit | M bit | N+M bit | N+M bit |
| 8 bit | 8 bit | 16 bit | 16 bit（但有效范围 -32768~32767） |

#### 移位运算

```verilog
// 有符号数的算术右移（保留符号位）
wire signed [15:0] data_in;
wire signed [15:0] data_out;

// 算术右移（>>>），高位补符号位
assign data_out = data_in >>> 3;  // SystemVerilog 中可用
// Verilog-2001: 需手动实现
assign data_out = {{3{data_in[15]}}, data_in[15:3]};


// ❌ 错误：逻辑右移（>>）对有符号数不保留符号
assign data_out = data_in >> 3;  // 高位补 0，破坏负数
```

### 5.3 有符号与无符号混合运算

```verilog
// ❌ 危险：有符号和无符号混合
wire signed [7:0] signed_a;
wire [7:0] unsigned_b;
wire [8:0] result;
assign result = signed_a + unsigned_b;  // unsigned_b 会被当做有符号还是无符号？不确定！

// ✅ 正确：统一类型
assign result = signed_a + $signed({1'b0, unsigned_b});  // 明确转为有符号
// 或
assign result = $unsigned({signed_a[7], signed_a}) + {1'b0, unsigned_b};  // 明确转为无符号
```

### 5.4 比较运算中的符号陷阱

```verilog
wire signed [7:0] a = -8'd1;   // 位模式: 11111111 = 255 (如果当做无符号)
wire [7:0] b = 8'd1;           // 位模式: 00000001 = 1

// 比较结果完全不同！
wire cmp1 = a > b;   // 无符号比较: 255 > 1 → 1 (true)  ← 错误理解
wire cmp2 = $signed(a) > $signed(b);  // 有符号比较: -1 > 1 → 0 (false) ← 正确
```

### 5.5 常见场景的符号扩展模板

```verilog
// 通用模块：有符号加法（防溢出）
module signed_adder #(
    parameter WIDTH = 8
)(
    input  wire signed [WIDTH-1:0] a,
    input  wire signed [WIDTH-1:0] b,
    output wire signed [WIDTH:0]   sum      // 扩展到 WIDTH+1 bit
);
    assign sum = {a[WIDTH-1], a} + {b[WIDTH-1], b};
endmodule

// 通用模块：有符号比较器
module signed_comparator #(
    parameter WIDTH = 8
)(
    input  wire signed [WIDTH-1:0] a,
    input  wire signed [WIDTH-1:0] b,
    output wire                    a_gt_b,
    output wire                    a_eq_b,
    output wire                    a_lt_b
);
    assign a_gt_b = $signed(a) > $signed(b);
    assign a_eq_b = a == b;           // 等号与符号无关
    assign a_lt_b = $signed(a) < $signed(b);
endmodule
```

### 5.6 SystemVerilog 的改进

```verilog
// SystemVerilog 中推荐使用 'signed 和类型安全特性
typedef logic signed [15:0] sample_t;

sample_t a, b;
logic signed [16:0] sum;

// always_comb 更安全
always_comb begin
    sum = signed'(a) + signed'(b);  // 强制转换
end
```

## 检查清单

- [ ] 所有有符号加法前是否手动扩展了符号位？
- [ ] 乘法是否扩展了足够的位宽？
- [ ] 是否有有符号和无符号混合运算？（应避免）
- [ ] 比较运算是否考虑了符号问题？
- [ ] `>>`（逻辑右移）是否应该用 `>>>`（算术右移）？
