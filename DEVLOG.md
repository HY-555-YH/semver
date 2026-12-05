# DEVLOG — hy-555-yh/semver 开发记录

为 2026 MoonBit 黑客松（12 月赛季）准备的 SemVer 2.0.0 库，目标是验收要求的
“小而完整”：MoonBit 为主要语言、公开仓库可追溯提交、README 带可运行示例、
必要测试、开源许可证（MIT）。

## 最终结构

```
moonbit-semver/
├── moon.mod               # 模块声明：hy-555-yh/semver
├── moon.pkg               # 根包（库本体）
├── semver.mbt             # Version 类型、parse、to_string、is_prerelease
├── compare.mbt            # SemVer §11 优先级比较、equals / identical / lt/le/gt/ge
├── range.mbt              # satisfies：exact / > >= < <= / ^ / ~ / 通配符 / AND 集合 / 连字符范围 / 部分版本
├── semver_wbtest.mbt      # 白盒测试，18 个 test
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
# Total tests: 18, passed: 18, failed: 0.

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
- 范围已支持单比较符、AND 集合、连字符范围与部分版本操作数
  （含 `^1.2`、`~1`）；仍不支持 `||` 并集，且不做 npm 的预发布
  门控——均已写进 README。

## 待办

- **模块名已定**：`hy-555-yh/semver`，按 Yang 的真实 GitHub ID `HY-555-YH`
  命名（MoonBit 模块名用小写形式），已改 `moon.mod`、`cmd/main/moon.pkg`、
  README，并重新 `moon check` / `moon test` 验证通过（12/12）。
- git 作者邮箱为占位 `yang@example.com`（本地 git config，仅影响本地提交署名）。
- 尚未 `git remote` / push：等 Yang 在 GitHub 建好公开仓库后推送即可（历史已按
  scaffold → parser → compare → ranges+tests → docs → rename 拆成小提交）。
- 尚未在 mooncakes.io 发布；参赛提交时按官方通知确认是否需要发布。
