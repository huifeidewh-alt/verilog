# Bug 修复记录

> **目的**：记录每次真实的设计/编码 bug，积累"症状 → 根因 → 修复"的 pattern matching 数据。
> **用法**：每修复一个 bug 追加一条记录。格式：症状 → 根因分类 → 修复 → 教训。

---

## BUG-001：窗口函数初始地址计数不匹配

**日期**：2026-06-XX
**来源**：round 2 functional check / testbench
**根因类型**：手误 / 粗心

### 症状
窗口函数输出的第一个数据使用了 coeff[1] 而非 coeff[0]，导致帧头和窗系数错位 1 拍。

### 根因
地址计数器在 `din_vld && din_sof` 的同一周期就 `+1` 了，而不是先用 coeff[0] 处理 sof 数据、下一周期再 +1。

### 错误代码
```verilog
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        addr <= 11'd0;
    else if (din_vld && din_sof)
        addr <= 11'd1;          // ❌ sof 当拍就跳到了地址 1
    else if (din_vld)
        addr <= addr + 11'd1;
end
```

### 修复
```verilog
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        addr[10:0] <= 11'd0;
    else if (din_vld && din_sof)
        addr[10:0] <= 11'd0;    // ✅ sof 拍用地址 0，下一拍再 +1
    else if (din_vld)
        addr[10:0] <= addr[10:0] + 11'd1;
end
```

### 教训
- 帧头信号和地址计数器初始值的关系要画波形确认
- sof 当拍：addr = 0（第一个数据对应 coeff[0]），下一拍 addr = 1

---

## BUG-002：bypass 切换后第一拍输出旧通路数据

**日期**：2026-06-XX
**来源**：round 3 adversarial / 配置切换
**根因类型**：设计缺陷

### 症状
bypass 从 0→1 切换后，第一个输出数据是旧通路的计算结果（窗函数结果），而非新通路的直通数据。

### 根因
bypass MUX 放在寄存器输出端。bypass 信号改变时，寄存器里还存着上一拍的旧通路计算结果，导致第一个输出拍用错了数据源。

### 错误代码
```verilog
// 计算通路
reg [15:0] result_s1;  // 窗函数结果，已有 1 拍延迟

// bypass MUX（在输出处）
assign dout = bypass ? din : result_s1;
// bypass 切换当拍：result_s1 是上一拍窗函数结果 → 错误输出
```

### 修复
```verilog
// bypass 信号也延迟，与数据通路对齐
reg bypass_s1;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        bypass_s1 <= 1'b0;
    else
        bypass_s1 <= bypass;
end

assign dout = bypass_s1 ? din_s1 : result_s1;  // ✅ 延迟对齐
```

### 教训
- 任何配置/控制切换点都要检查切换后第一拍的输出正确性
- 控制信号延迟链和数据信号延迟链的拍数必须一致
- 对抗性审查"配置切换"维度必须覆盖

---

## BUG-003：乘法输出饱和方向错误

**日期**：2026-06-XX
**来源**：round 2 functional check / testbench
**根因类型**：手误 / 粗心

### 症状
有符号乘法饱和逻辑中，正溢出和负溢出的条件写反了，导致正溢出钳位到最小值、负溢出钳位到最大值。

### 根因
正/负溢出检测条件容易搞混。`result_ext[MSB:MSB-1] == 2'b01` 是正溢出（两个正数相加，符号位变了），`== 2'b10` 是负溢出。

### 错误代码
```verilog
assign result_saturated = 
    (result_ext[DATA_W:DATA_W-1] == 2'b01) ? MIN_VAL :   // ❌ 正溢出 → 错误地给了最小值
    (result_ext[DATA_W:DATA_W-1] == 2'b10) ? MAX_VAL :   // ❌ 负溢出 → 错误地给了最大值
    result_ext[DATA_W-1:0];
```

### 修复
```verilog
// 扩展 bit 的含义：
// result_ext[DATA_W:DATA_W-1]
//   2'b00: 正数，没溢出
//   2'b01: 正溢出 → 最大正值
//   2'b10: 负溢出 → 最小负值  
//   2'b11: 负数，没溢出
assign result_saturated[DATA_W-1:0] = 
    (result_ext[DATA_W:DATA_W-1] == 2'b01) ? {1'b0, {(DATA_W-1){1'b1}}} :   // +MAX ✅
    (result_ext[DATA_W:DATA_W-1] == 2'b10) ? {1'b1, {(DATA_W-1){1'b0}}} :   // -MAX ✅
    result_ext[DATA_W-1:0];
```

### 教训
- 饱和逻辑要用 testbench 打最大值/最小值验证
- 检查清单：正溢出 → 最大正数，负溢出 → 最小负数
- 直接参考 sign_rnd_sat 模板，禁止手写饱和逻辑

---

## 记录模板（新 bug 时复制）

```markdown
## BUG-XXX：[简短描述]

**日期**：YYYY-MM-DD
**来源**：round 1 / round 2 / round 3 / 实际测试
**根因类型**：理解错 spec / 手误粗心 / 设计缺陷 / 模板没例化

### 症状
[具体现象：什么输入？什么输出？预期是什么？实际是什么？]

### 根因
[为什么出错：是理解问题、笔误、架构问题还是遗漏？]

### 错误代码
```verilog
// ❌ 出问题的代码片段
```

### 修复
```verilog
// ✅ 修复后的代码片段
```

### 教训
- [这条 bug 揭示的设计原则]
- [下次如何避免]
- [是否需要在规则文档中添加检查项]
```

---

## 统计

| 轮次 | Bug 数 |
|------|--------|
| Round 1 (lint) | 0 |
| Round 2 (functional) | 2 |
| Round 3 (adversarial) | 1 |
| 实际测试 | 0 |
| **总计** | **3** |

> 注：统计随实际项目进展更新。
