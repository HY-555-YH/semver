# HY-555-YH/semver

> A small, well-tested Semantic Versioning (SemVer 2.0.0) library for MoonBit: parse, compare, and range-check version strings.

一个小而完整的 MoonBit 语义化版本（SemVer 2.0.0）库：解析、比较、范围判断，边界清晰、测试齐全、文档可运行。

## 功能

- **解析** `Version::parse`：解析 `major.minor.patch`，可选 `-prerelease`（预发布）和 `+build`（构建元数据）；非法输入返回 `Err(原因)`，原因是一句可读的英文说明（例如前导零、空标识符、非法字符）。
- **比较** `Version::compare`：严格按 SemVer 2.0.0 第 11 节的优先级（precedence）规则，包括预发布版本之间的比较；构建元数据不参与优先级比较。另有 `lt / le / gt / ge`、`equals`（忽略 build 的优先级相等）和 `identical`（连 build 也相同）。
- **字符串往返** `Version::to_string`：`parse(v.to_string())` 与原版本相等。
- **标准 trait**：`Version` 实现了 `Show`（字符串插值 `"\{v}"` 输出规范形式）、`Eq`（优先级相等，忽略 build）和 `Compare`（第 11 节优先级），因此可以直接用 `==`、`<` 等运算符，也能对 `Array[Version]` 调用 `.sort()` 等通用算法。
- **范围判断** `Version::satisfies`：支持精确版本、`=`、`>`、`>=`、`<`、`<=`、`^`（caret）、`~`（tilde），通配符 `*` / `x` / 空字符串，空格连接的 AND 组合（如 `>=1.0.0 <2.0.0`），连字符范围（如 `1.2.3 - 2.3.4`），`||` 并集，以及部分版本与通配操作数（`1`、`1.2`、`1.x`、`1.2.*`，也可跟在 `^` / `~` 与比较符后面）；运算符与版本之间可留空白（`>= 1.0.0`）；范围操作数可带 `v` 前缀（`^v1.2.3`）。默认启用 npm 的预发布门控：带预发布的版本只在所在 `||` 分支点名了同 core 的预发布时才命中，可用 `include_prerelease=true` 关闭。语义与 npm semver 对齐（边界见下方“支持边界”）。
- **编译型范围** `Range::parse` / `Range::matches`：把范围表达式解析一次（整表先校验，任一分支畸形都会报错），再反复匹配多个版本，适合依赖求解等高频场景；`satisfies` 本身就是基于它实现的。
- **范围代数** `Range::intersection` / `is_subset_of` / `is_equivalent_to` / `is_empty`：把每个分支脱糖为优先级区间后做集合运算——两个范围的交集、一个范围是否被另一个包含、两种写法是否等价（如 `1.2.x` 与 `>=1.2.0 <1.3.0-0`）、范围是否为空（如 `>=2.0.0 <1.0.0`）。`Range::to_string` 输出规范化形式且可重新解析。代数在优先级区间上运算，不建模 npm 预发布门控（门控是匹配期规则）。
- **可解释匹配** `Range::explain` / `Version::explain`：不只给 true/false，而是逐比较符说明版本为何被拒（卡在哪个条件、还是被预发布门控拦下），并给出最近的被接受边界。

## 快速开始

在你的 `moon.mod` 中添加依赖（发布到 mooncakes 后）：

```
moon add HY-555-YH/semver
```

在用到它的包的 `moon.pkg` 中导入：

```
import {
  "HY-555-YH/semver",
}
```

使用示例（与 `cmd/main` 中的演示代码一致，均可编译运行）：

```moonbit
fn main {
  // 解析 + 比较
  match @semver.Version::parse("1.2.3") {
    Ok(x) => {
      match @semver.Version::parse("2.0.0-rc.1+build.5") {
        Ok(y) => {
          println(x.compare(y)) // -1 : 1.2.3 < 2.0.0-rc.1
          println(y.is_prerelease()) // true
          println(y.to_string()) // "2.0.0-rc.1+build.5"
        }
        Err(e) => println(e)
      }
    }
    Err(e) => println(e)
  }
  // 范围判断
  match @semver.Version::parse("1.4.2") {
    Ok(v) => {
      match v.satisfies("^1.2.3") {
        Ok(ok) => println(ok) // true
        Err(e) => println(e)
      }
    }
    Err(e) => println(e)
  }
}
```

核心 API 一览：

| API | 说明 |
| --- | --- |
| `Version::parse(String) -> Result[Version, String]` | 解析版本字符串 |
| `Version::new(major, minor, patch, prerelease~, build~)` | 直接构造（不校验） |
| `Version::to_string() -> String` | 渲染为规范字符串 |
| `Version::compare(other) -> Int` | 优先级比较：负 / 0 / 正 |
| `Version::equals(other) -> Bool` | 优先级相等（忽略 build） |
| `Version::identical(other) -> Bool` | 完全相同（包括 build） |
| `Version::lt/le/gt/ge(other) -> Bool` | 便捷比较 |
| `Version::is_prerelease() -> Bool` | 是否为预发布版本 |
| `Version::satisfies(range, include_prerelease~) -> Result[Bool, String]` | 范围判断（默认开启 npm 预发布门控） |
| `Range::parse(String) -> Result[Range, String]` | 把范围表达式编译成可复用的 `Range` |
| `Range::matches(Version, include_prerelease~) -> Bool` | 用编译好的 `Range` 匹配一个版本 |
| `Range::intersection(other) -> Range` | 两范围交集（规范化区间并集） |
| `Range::is_subset_of(other) -> Bool` | 本范围接受集是否被另一范围包含 |
| `Range::is_equivalent_to(other) -> Bool` | 两范围接受集是否相同 |
| `Range::is_empty() -> Bool` | 范围是否不接受任何版本 |
| `Range::to_string() -> String` | 规范化渲染，可重新解析 |
| `Range::explain(Version, include_prerelease~) -> Explanation` | 逐比较符解释匹配结果与最近边界 |
| `Version::explain(range, include_prerelease~) -> Result[Explanation, String]` | 同上，入参为范围字符串 |
| trait `Show` / `Eq` / `Compare` | 插值输出 / `==` 等运算符 / 排序等通用算法 |

## 与同类库的差异

基础解析/比较/npm 范围与 mooncakes 上的 `moonbitstack/moonsver` 重合（它还支持 Cargo/Ruby 语法、大整数版本、版本递增）；依赖求解/冲突报告则有 `python123-ops/moondepsolve`。本库的实质扩展是两者都没有的**纯范围代数**（交集/子集/等价/空集）与**逐比较符可解释匹配**（依据两者截至 2026-12-15 的公开 mooncakes 文档）。

## 运行演示与测试

需要先安装 MoonBit 工具链（`moon` 命令）。

```bash
# 运行演示（解析、比较、范围判断）
moon run cmd/main

# 运行全部测试（53 个测试：白盒 + 黑盒）
moon test

# 类型检查与格式化
moon check
moon fmt
```

演示输出节选：

```
parse 2.0.0-rc.1+build.5 -> 2.0.0-rc.1+build.5
parse 01.2.3 -> error: major must not contain a leading zero, got '01'
compare 1.2.3 vs 1.3.0-alpha.1 = -1
1.4.2 satisfies '^1.2.3' = true
1.4.2 satisfies '>=2.0.0' = false
```

## 设计说明

- **错误处理用 `Result` 而不是异常**：解析是本库最容易失败的操作，`Result[Version, String]` 让调用方能把失败原因直接展示给用户，测试也更容易写。
- **预发布标识符的字典序自己实现**：MoonBit 内置的 `String::compare` 并不给出 SemVer 要求的纯 ASCII 字典序，所以 `compare.mbt` 中按字符逐个比较；数字标识符按数值比较（利用“禁止前导零”这一规则，先比长度再比字典序）。
- **范围先编译后匹配**：`satisfies` 与 `Range::parse` 共用同一套解析与校验，整个表达式在匹配前完整校验，任何一处畸形都会返回 `Err`，与 npm 先解析后匹配的模型一致。支持与不支持的边界见下方“支持边界”。

## 支持边界

范围表达式（语义对齐 npm semver）：

| 形式 | 状态 |
| --- | --- |
| 单个比较符：精确、`=`、`>`、`>=`、`<`、`<=`、`^`、`~` | ✅ 支持 |
| 运算符与版本之间留空白（`>= 1.0.0`，含 Tab） | ✅ 支持 |
| 部分 / 通配操作数：`1`、`1.2`、`1.x`、`1.2.*`（含 `^1.2`、`~1` 等） | ✅ 支持 |
| 空格连接的 AND 集合：`>=1.0.0 <2.0.0` | ✅ 支持 |
| 连字符范围：`1.2.3 - 2.3.4`（端点可为部分版本；分隔符两侧任意空白，含 Tab） | ✅ 支持 |
| `||` 并集（每个分支都会被校验） | ✅ 支持 |
| 空的 `||` 分支（如 `1.2.3 ||`） | ✅ 与 npm 一致：空分支按通配处理（`validRange("1.2.3 ||")` 即 `"1.2.3||*"`） |
| 排他上界的 `-0` 哨兵：`^1.2.3` := `>=1.2.3 <2.0.0-0`（含 `~`、部分版本窗口、连字符范围的部分上端） | ✅ 支持：上界自身的预发布版（如 `2.0.0-alpha.1`）不会穿透命中 |
| 范围操作数的 `v` 前缀（`v1.2.3`、`^v1.2.3`、连字符端点） | ✅ 支持（仅限范围操作数；`Version::parse` 本身仍严格拒绝 `v` 前缀） |
| `~>` 操作符 | ❌ 不支持，返回 `Err` |
| `>*` / `<*` | ❌ 不支持：返回 `Err`（npm 将其脱糖为恒不匹配，本库选择显式报错） |
| 编译型范围：`Range::parse` + `Range::matches` | ✅ 支持 |
| npm 预发布“门控”（带预发布的版本仅在所在分支点名同 core 的预发布时可命中） | ✅ 支持：默认开启，`include_prerelease=true` 可关闭（关闭后所有版本统一按优先级比较） |

其他边界：版本号各分量上限为 2,147,483,646（Int32 最大值减 1，保证范围边界的 +1 运算不溢出），超出会返回明确的报错。

## 目录结构

```
moon.mod               模块声明（HY-555-YH/semver）
moon.pkg               根包（库本体）
semver.mbt             Version 类型、解析、to_string、Show 实现
compare.mbt            优先级比较、相等判断、Eq / Compare 实现
range.mbt              范围表达式：解析、编译型 Range、匹配
semver_wbtest.mbt      白盒测试（解析 / 比较链 / 范围 / trait / 边界）
semver_test.mbt        黑盒测试（只用公开 API，模拟外部使用者）
cmd/main/main.mbt      可运行演示
pkg.generated.mbti     moon info 生成的公开接口
.github/workflows/     CI：moon fmt --check / check / test / run 演示
CHANGELOG.md           版本变更记录
```

## 开源合规与参考来源

- 本库为**原创实现**，未移植或拷贝任何第三方项目的代码。
- 语义依据仅作规范与行为参考：SemVer 2.0.0 规范（[semver.org](https://semver.org)，采用 CC BY 3.0 许可）与 npm `node-semver` 公开文档中的范围语义（含其 caret 对照表）。
- 本项目许可证为 MIT，见 [LICENSE](LICENSE)。

## 许可证

MIT，见 [LICENSE](LICENSE)。
