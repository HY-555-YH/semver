# DEVLOG — hy-555-yh/semver 开发记录

为 2026 MoonBit 黑客松（12 月赛季）准备的 SemVer 2.0.0 库，目标是验收要求的
“小而完整”：MoonBit 为主要语言、公开仓库可追溯提交、README 带可运行示例、
必要测试、开源许可证（MIT）。

## 最终结构

```
moonbit-semver/
├── moon.mod               # 模块声明：hy-555-yh/semver（版本 0.2.0）
├── moon.pkg               # 根包（库本体）
├── semver.mbt             # Version 类型、parse、to_string、is_prerelease、Show 实现
├── compare.mbt            # SemVer §11 优先级比较、equals / identical / lt/le/gt/ge、Eq / Compare 实现
├── range.mbt              # Range 编译与匹配、satisfies：exact / > >= < <= / ^ / ~ / 通配符 / AND 集合 / 连字符范围 / 部分版本 / || 并集
├── semver_wbtest.mbt      # 白盒测试（与黑盒合计 29 个 test）
├── semver_test.mbt        # 黑盒测试：只经 @semver 公开 API 调用
├── pkg.generated.mbti     # moon info 生成的公开接口（已提交）
├── cmd/main/
│   ├── moon.pkg           # pkgtype(kind: "executable")，import "hy-555-yh/semver"
│   └── main.mbt           # 演示：解析（含非法输入）、比较、范围判断
├── README.md              # 中文文档（顶部英文一句话简介），示例已实测可编译运行
├── LICENSE                # MIT
├── .gitignore             # _build/、.moon/、*.wasm
└── DEVLOG.md              # 本文件
```

工具链：`moon 0.1.20261126 (ccd306a 2026-11-26)`，命令前需
`export PATH="$HOME/.moon/bin:$PATH"`。

## 已验证的命令与输出

在项目根目录执行（2026-12-05 实测）：

```bash
moon check
# Finished. moon: ran 6 tasks, now up to date

moon test
# Total tests: 29, passed: 29, failed: 0.

moon run cmd/main
# == hy-555-yh/semver demo ==
# parse 1.2.3 -> 1.2.3
# parse 1.3.0-alpha.1 -> 1.3.0-alpha.1
# parse 2.0.0-rc.1+build.5 -> 2.0.0-rc.1+build.5
# parse 01.2.3 -> error: major must not contain a leading zero, got '01'
# compare 1.2.3 vs 1.3.0-alpha.1 = -1
# compare 1.3.0-alpha.1 vs 2.0.0-rc.1+build.5 = -1
# 1.3.0-alpha.1 is_prerelease = true
# parse 1.4.2 -> 1.4.2
# 1.4.2 satisfies '^1.2.3' = true
# 1.4.2 satisfies '~1.4.0' = true
# 1.4.2 satisfies '>=2.0.0' = false
# 1.4.2 satisfies '1.4.2' = true
# 1.4.2 satisfies '*' = true
# 1.4.2 satisfies '>=1.0.0 <2.0.0' = true
# 1.4.2 satisfies '^1.0.0 || ^2.0.0' = true
# 1.4.2 satisfies '^2.0.0 || ^3.0.0' = false
# == sorting via the Compare trait ==
# sorted: 0.9.9, 1.0.0-alpha, 1.0.0-rc.1, 1.0.0, 2.0.0
# == compiled Range, matched against several versions ==
# range '^1.2.3 || ~2.0.0' compiled once
#   1.5.0 matches = true
#   2.0.7 matches = true
#   2.1.0 matches = false
#   3.0.0 matches = false

moon fmt   # 已执行，格式化后 check/test/run 再次全部通过
```

测试覆盖：有效/无效解析（18 个非法样本）、SemVer 官方示例优先级链
（1.0.0-alpha < … < 1.0.0-rc.1 < 1.0.0）、core 数字比较、build 元数据
忽略规则、to_string 往返（10 个样本）、exact/比较符/^/~ 范围、畸形范围报错、
AND 组合集（`>=1.0.0 <2.0.0` 等）、连字符范围（含预发布端点与部分版本
端点）、部分/通配操作数（`1`、`1.2`、`1.x`、`1.2.*` 及 `^1.2`、`~1` 等）。

后续扩展（2026-12-05）：范围表达式补齐 AND 集合与连字符范围、部分/通配
操作数（含 `^`/`~` 带部分版本）；新增 GitHub Actions CI
（fmt --check / check / test）与 CHANGELOG.md（0.1.0）；本地提交数增至 11 个。

0.2.0 完善轮次（2026-12-06，源于一次外部评审 Gemini 的建议清单，逐条核实后
落地）：修复 `^0.0.x` / `^0.0` 上界 bug（原先误封顶 <1.0.0，实为 <0.1.0，
已加回归测试）；支持 `||` 并集与运算符后空白；`RangeOp` 改为 `priv` 移出
公开接口；为 `Version` 实现 Show / Eq / Compare；新增编译型 `Range`
（`Range::parse` / `Range::matches`，`satisfies` 改为基于它实现，整表先
校验——畸形比较符即使排在已判假的比较符之后也会报错，与 npm 先解析后
匹配的模型一致）；溢出上限由 100_000_000 放宽到 2_147_483_646 并加边界
测试；新增黑盒测试 `semver_test.mbt`（经 `semver.blackbox_test.exe`
运行确认）；演示扩充排序 / 编译型 Range / 并集 / AND 集合，CI 增加
`moon run cmd/main` 步骤。测试增至 29 个（白盒 25 + 黑盒 4），全过。
内部类型可见性的一处工具链约束：`pub struct Range` 的字段不能使用
`priv` 类型，故 `RangeBranch` 只能用抽象（不透明）类型出现在接口中，
`RangeComparator` 则可完全 `priv`；两者构造器与字段均不对外暴露。

README 中的代码示例单独建了临时可执行包实测，输出
`-1 / true / 2.0.0-rc.1+build.5 / true`，与注释一致，测后已删除临时包。

## 踩到的 MoonBit 语法坑

1. **`String::compare` 不是 SemVer 需要的字典序**：实测
   `"alpha".compare("beta")` 返回 `1`（疑似先比长度），而 SemVer 要求纯
   ASCII 字典序应为负数。因此 `compare.mbt` 里自己按 `Char::to_int`
   逐字符实现 `compare_ascii`；数字标识符利用“禁止前导零”规则先比长度。
2. **`String::split` 返回 `Iter[StringView]`**，不能直接下标访问；
   需要 `.to_array()` 后对每个元素 `.to_owned()`。
3. **字符串没有 `to_int()`**：数字解析是手写的（逐字符累加 + 溢出保护），
   同时顺便实现了前导零检查。
4. **`fail()` / `assert_eq` 会抛错**：测试辅助函数签名必须标注 `raise`，
   否则报 `[4122] Function with error can only be used inside a function
   with error types`。
5. **`let mut` 的数组多余会变成错误**：`Array` 的 `push` 是引用突变，
   给只 push 不重赋值的绑定加 `mut` 会触发 `unused_mut` 并使
   `moon check` 失败。
6. **`-` / `+` 的切分不能用 split**：预发布标识符内部可含连字符
   （如 `1.0.0-x-y-z.-`），解析器是按字符扫描第一个 `-`（且在 `+` 之前）
   和第一个 `+` 来切 core / prerelease / build 的。
7. 当前工具链用新格式 **`moon.mod` / `moon.pkg`**（非 JSON）；
   可执行包用 `pkgtype(kind: "executable")`，旧 `is-main` 已弃用。
   顶层项之间用 `///|` 分隔。

## 设计取舍

- 错误处理用 `Result[Version, String]`（不用异常/suberror），原因字符串
  可直接展示、测试友好。
- 范围已支持单比较符、AND 集合、连字符范围、部分版本操作数
  （含 `^1.2`、`~1`）与 `||` 并集；唯一明确不支持的是 npm 的预发布
  门控——已写进 README 的“支持边界”表。

## AI 辅助与人工把关记录

- 本项目代码由 AI 辅助编写——赛事官网 FAQ 明确允许使用 AI 编程工具，
  前提是参赛者能解释技术选择并对最终质量负责；本节与仓库内的设计注释
  即为此准备。
- 关键设计决策均经人工复核并由测试锁定：错误处理用 `Result` 而非异常；
  预发布标识符因内置 `String::compare` 不符合 SemVer 字典序而手写逐字
  符比较（见“踩到的 MoonBit 语法坑”第 1 条）；范围语义逐项对照
  node-semver 官方文档的对照表核实。
- 0.2.0 轮次的外部评审（Gemini）建议没有照单全收：逐条对照代码与
  npm 文档核实——`^0.0.x` 上界确认为真 bug 并修复；`||` 并集、运算符
  空白、`RangeOp` 暴露面确认为真实缺口并补齐；溢出上限一条按“放宽到
  Int32 上限减 1”调整落地而非简单删除，因为范围边界运算需要 +1 的
  余量。每项改动都以 `moon check` + 全部测试通过为合入条件。

## 当前状态（2026-12-06）

- **模块名**：`hy-555-yh/semver`，按项目所有者的 GitHub ID `HY-555-YH`
  命名（MoonBit 模块名用小写形式）。
- **仓库**：已推送到 GitHub 公开仓库（0.1.0 的 11 个提交在线，CI 绿）；
  本轮 0.2.0 的 5 个新提交在本地（合计 16 个），待推送后由 CI 复验
  （工作流已含新增的演示步骤）。
- **git 署名**：本轮起新提交的作者邮箱改为所有者的 GitHub noreply
  邮箱，使提交与 GitHub 账号关联；更早的提交未改写历史。
- **版本**：`moon.mod` 已升至 0.2.0；尚未在 mooncakes.io 发布，
  参赛提交时按官方通知确认是否需要发布。
