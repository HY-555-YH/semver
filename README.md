# hy-555-yh/semver

> A small, well-tested Semantic Versioning (SemVer 2.0.0) library for MoonBit: parse, compare, and range-check version strings.

一个小而完整的 MoonBit 语义化版本（SemVer 2.0.0）库：解析、比较、范围判断，边界清晰、测试齐全、文档可运行。

## 功能

- **解析** `Version::parse`：解析 `major.minor.patch`，可选 `-prerelease`（预发布）和 `+build`（构建元数据）；非法输入返回 `Err(原因)`，原因是一句可读的英文说明（例如前导零、空标识符、非法字符）。
- **比较** `Version::compare`：严格按 SemVer 2.0.0 第 11 节的优先级（precedence）规则，包括预发布版本之间的比较；构建元数据不参与优先级比较。另有 `lt / le / gt / ge`、`equals`（忽略 build 的优先级相等）和 `identical`（连 build 也相同）。
- **字符串往返** `Version::to_string`：`parse(v.to_string())` 与原版本相等。
- **范围判断** `Version::satisfies`：支持精确版本、`=`、`>`、`>=`、`<`、`<=`、`^`（caret）、`~`（tilde），通配符 `*` / `x` / 空字符串，空格连接的 AND 组合（如 `>=1.0.0 <2.0.0`），连字符范围（如 `1.2.3 - 2.3.4`），以及部分版本与通配操作数（`1`、`1.2`、`1.x`、`1.2.*`，也可跟在 `^` / `~` 与比较符后面）。语义与 npm semver 对齐（见下方“简化说明”）。

## 快速开始

在你的 `moon.mod` 中添加依赖（发布到 mooncakes 后）：

```
moon add hy-555-yh/semver
```

在用到它的包的 `moon.pkg` 中导入：

```
import {
  "hy-555-yh/semver",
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
| `Version::satisfies(range) -> Result[Bool, String]` | 范围判断 |

## 运行演示与测试

需要先安装 MoonBit 工具链（`moon` 命令）。

```bash
# 运行演示（解析、比较、范围判断）
moon run cmd/main

# 运行全部测试（18 个测试）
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
- **范围语义的简化**（相对完整的 npm semver）：范围表达式已支持单比较符、空格连接的 AND 集合、连字符范围，以及 `1` / `1.2` / `1.2.x` 这类部分版本操作数；仍保留两处简化：
  1. 不支持 `||` 并集（npm 里用 `||` 连接多组范围取并集）；
  2. 不做 npm 的预发布“门控”规则（即同一组 core 版本才允许预发布命中），统一按优先级比较。
  
  这些简化都在 `range.mbt` 的文档注释中注明；已支持的形式覆盖了依赖声明里的绝大多数日常写法。

## 目录结构

```
moon.mod               模块声明（hy-555-yh/semver）
moon.pkg               根包（库本体）
semver.mbt             Version 类型、解析、to_string
compare.mbt            优先级比较与相等判断
range.mbt              范围表达式判断
semver_wbtest.mbt      测试（解析 / 比较链 / 范围 / 往返）
cmd/main/main.mbt      可运行演示
pkg.generated.mbti     moon info 生成的公开接口
.github/workflows/     CI：moon fmt --check / check / test
CHANGELOG.md           版本变更记录
```

## 许可证

MIT，见 [LICENSE](LICENSE)。
