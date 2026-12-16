# DEVLOG — HY-555-YH/semver 开发记录

## 0.4.0 · 2026-12-15

基线为 `ed8648a`（0.3.2）。本轮删除独立的版本解析、比较和范围匹配实现，改为使用 `moonbitstack/moonsver@0.2.2`。区间层使用 BigInt 三元组和上游标识符数组。数组使用 `lexical_compare`，因此 `alpha.1` 排在 `beta` 前。预发布策略在每个分支内执行，之后才合并分支。

冲突分析按输入顺序试删，复用已保留约束的交集与未处理约束的后缀交集。推荐版本从接受集与候选版本两侧开区间的交集求得。若上界没有直接前驱，则下方建议可能为 `None`。

### 验证环境

- Windows x64，`moon 0.1.20261207 (454d7df 2026-12-07)`，`moonc v1.0.0-rc2+ca74ebe6d`。
- 原生后端使用 MSVC 19.44 和 Windows SDK 10.0.26100.0。首次调用未找到编译器，GCC 编译运行库时报告 `Currently only MSVC is supported on Windows`。以下配置仅在本次 PowerShell 进程生效。按本机安装位置替换路径即可复验，[Moon 的编译器选择代码](https://github.com/moonbitlang/moon/blob/454d7df/crates/moonutil/src/compiler_flags.rs)支持通过 `MOON_CC` 指定可执行文件。

```powershell
$rootKit='D:\tools\msvc-kit\toolchain'
$vc="$rootKit\VC\Tools\MSVC\14.44.35207"
$sdk="$rootKit\Windows Kits\10"
$kitVer='10.0.26100.0'
$env:Path="$vc\bin\Hostx64\x64;$sdk\bin\$kitVer\x64;$env:Path"
$env:INCLUDE="$vc\include;$sdk\Include\$kitVer\ucrt;$sdk\Include\$kitVer\shared;$sdk\Include\$kitVer\um;$sdk\Include\$kitVer\winrt"
$env:LIB="$vc\lib\x64;$sdk\Lib\$kitVer\ucrt\x64;$sdk\Lib\$kitVer\um\x64"
$env:MOON_CC=(Get-Command cl.exe).Source
```

### 1 · 接入依赖与清理

删除旧文件后，空根包与占位入口首次触发 `5 warnings, 0 errors`（E0029）。在获得确认后提前加入版本构造函数，由占位入口调用。CLI 完成后该函数已收回为私有函数。全程未关闭警告。

```text
> moon add moonbitstack/moonsver
Registry index updated successfully
Using cached moonbitstack/moonsver@0.2.2
> moon check
Finished. moon: ran 5 tasks, now up to date
> git status -s
 D algebra.mbt
 D algebra_test.mbt
 M cmd/main/main.mbt
 M cmd/main/moon.pkg
 M cmd/main/pkg.generated.mbti
 D compare.mbt
 M moon.mod
 M moon.pkg
 M pkg.generated.mbti
 D range.mbt
 D semver.mbt
 D semver_test.mbt
 D semver_wbtest.mbt
?? .mooncakes/
?? version_set.mbt
```

### 2–4 · 按阶段运行原生检查和测试

每行均为该阶段通过后复验的输出。第三阶段的数量包含第二阶段，第四阶段包含前两阶段。

| 阶段 | `moon check` | `moon test` |
| --- | --- | --- |
| 2 · 集合 | `Finished. moon: no work to do` | `Total tests: 7, passed: 7, failed: 0.` |
| 3 · 差异与冲突 | `Finished. moon: no work to do` | `Total tests: 15, passed: 15, failed: 0.` |
| 4 · 诊断 | `Finished. moon: no work to do` | `Total tests: 21, passed: 21, failed: 0.` |

范围匹配逐点对照共 4 × 24 × 3 × 132 = 38,016 次。另有 5 × 3 × 132 = 1,980 组诊断对照，检查推荐方向、上游是否接受及候选与建议之间是否还存在可接受的版本。

### 5 · 原生演示与五个子命令

以下六条命令均返回 0。

```text
> moon run cmd/main
Cargo 1.2.3 vs npm ^1.2.3
true
Ruby ~> 1.2 to npm ~1.2
kind = Narrowed
added_example = None
removed_example = 1.3.0
overlap_example = 1.2.0
Conflicting requirements
minimal_core = [lib-a, lib-b]
Prerelease policy
1.5.0-beta matches no branch
branch 0 [>=1.2.3, <2.0.0] prerelease blocked by SameTuple
nearest_above = 1.5.0
nearest_below = None
Gap between two branches
2.0.1 matches no branch
branch 0 [>=1.0.0, <=2.0.0] failed <=2.0.0
branch 1 [>=10.0.0] failed >=10.0.0
nearest_above = 10.0.0
nearest_below = 2.0.0

> moon run cmd/main -- intersect "^1.2.3" "~1.4.0"
intersection = releases [1.4.0, 1.5.0)
min_version = 1.4.0

> moon run cmd/main -- diff --syntax1 ruby "~> 1.2" --syntax2 npm "~1.2"
kind = Narrowed
added_example = None
removed_example = 1.3.0
overlap_example = 1.2.0

> moon run cmd/main -- equiv --syntax1 cargo "1.2.3" --syntax2 npm "^1.2.3"
true

> moon run cmd/main -- conflict "app=^1.0.0" "lib-a=>=1.5.0" "lib-b=<1.4.0" "lib-c=>=1.0.0"
minimal_core = [lib-a, lib-b]

> moon run cmd/main -- explain "1.5.0-beta" "^1.2.3"
1.5.0-beta matches no branch
branch 0 [>=1.2.3, <2.0.0] prerelease blocked by SameTuple
nearest_above = 1.5.0
nearest_below = None
```

非法输入的标准错误首行和 Windows 退出码如下。`abort("")` 还会打印 `PanicError` 和运行时栈，栈地址随进程变化。CI 校验非零退出和错误文本。

```text
> moon run cmd/main -- explain "1.0.0" ">=bad"
semver: invalid range '>=bad' — expected a decimal major number here (at 2)
exit -1073740791
```

### 6 · 接口、格式与双后端验收

`moon info` 生成了根包与可执行包的接口。可执行包没有导出声明，重新生成的接口与基线内容相同。下面列出格式化和复验的实际输出。

```text
> moon info
Finished. moon: no work to do
> moon fmt
Finished. moon: ran 12 tasks, now up to date
> moon fmt --check
Finished. moon: ran 12 tasks, now up to date
> moon check
Finished. moon: ran 5 tasks, now up to date
> moon test
Total tests: 21, passed: 21, failed: 0.
> moon test --target wasm-gc
Total tests: 21, passed: 21, failed: 0.
```

从 README 提取 4 个 MoonBit 示例，在临时目录以独立黑盒测试运行 `moon test`，得到 `Total tests: 4, passed: 4, failed: 0.`。这 4 项不计入仓库的 21 项。演示与 CLI 命令在格式化后复验通过。以上为本地结果，Ubuntu 运行记录见 [GitHub Actions](https://github.com/HY-555-YH/semver/actions/workflows/test.yml)。

---

<details>
<summary>0.1.0–0.2.0 历史记录（旧目录、接口和测试数据）</summary>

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

</details>
