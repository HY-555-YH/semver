# HY-555-YH/semver · 0.4.0

A MoonBit library and native CLI for SemVer 2.0.0 range algebra, cross-syntax constraint analysis and explainable diagnostics, built on [moonbitstack/moonsver](https://github.com/moonbitstack/moonsver).

基于 `moonbitstack/moonsver` 的 SemVer 2.0.0 范围集合代数、跨语法约束分析与可解释诊断库，附原生 CLI。将 Ruby 的 `~> 1.2` 换成 npm 的 `~1.2` 会丢掉哪些版本？`diff` 给出完整差集和第一个反例 `1.3.0`。

| 能力 | [moonbitstack/moonsver](https://github.com/moonbitstack/moonsver) | HY-555-YH/semver | [python123-ops/moondepsolve](https://github.com/python123-ops/moondepsolve) |
| --- | --- | --- | --- |
| 版本解析、优先级、范围匹配 | 提供 BigInt 版本、四套语法和预发布策略 | 直接依赖并复用左侧接口 | 在依赖求解中使用版本约束 |
| 同一包的范围集合分析 | 提供解析后的比较符组 | 交、并、差、补、等价、反例与跨语法差异 | 根据可用候选版本求解 |
| 冲突与诊断 | 判断候选版本是否匹配 | 极小不可满足核、逐分支归因、上下最近版本 | 依赖图冲突报告 |
| 注册表、锁文件与升级计划 | 版本与范围工具 | 不处理 | 依赖求解、锁定结果与升级计划 |

## 快速开始

首次在新环境运行时，在仓库根目录执行 `moon update` 初始化注册表索引，再用 `moon run cmd/main` 查看演示。

使用本库的 MoonBit 包需要导入以下两个包。0.4.0 的接口与 0.3.2 不兼容，升级时请把版本和范围类型改用 `@moonsver.Version` 与 `@moonsver.Range`。字符串解析失败会抛出 `@moonsver.Refused`。

```text
import {
  "HY-555-YH/semver",
  "moonbitstack/moonsver",
}
```

以下示例是使用公开接口的 MoonBit 黑盒测试，可以放入使用方的 `_test.mbt` 文件。

### 交集、差集与最小反例

```moonbit
test "intersection and one excluded version" {
  let a = @semver.VersionSet::parse("^1.0.0")
  let b = @semver.VersionSet::parse(
    ">=1.0.0 <2.0.0 !=1.5.0",
    syntax=@moonsver.Syntax::ruby(),
  )
  let v = @moonsver.Version::parse("1.5.0")
  assert_true(a.intersection(b) == b)
  assert_true(a.difference(b) == @semver.VersionSet::singleton(v))
  assert_eq(a.witness_outside(b), Some(v))
}
```

### 从 Ruby 迁移到 npm

```moonbit
test "first version lost in migration" {
  let d = @semver.diff_range_strings(
    "~> 1.2", "~1.2",
    old_syntax=@moonsver.Syntax::ruby(),
    new_syntax=@moonsver.Syntax::npm(),
  )
  assert_true(d.kind == Narrowed)
  assert_eq(d.removed_example, Some(@moonsver.Version::parse("1.3.0")))
  assert_eq(d.added_example, None)
}
```

`diff_sets`、`diff_ranges` 和 `diff_range_strings` 分别接受集合、解析后的范围和字符串。结果按旧范围到新范围的方向计算。`added`、`removed`、`overlap` 分别表示新增、移除和共有的版本，三个 `_example` 字段提供各部分的最小元素。变化类型为 `Identical`、`Widened`、`Narrowed`、`Disjoint` 或 `Changed`。

### 定位极小不可满足核

```moonbit
test "which requirements conflict" {
  let constraints = [
    @semver.NamedConstraint::parse("app", "^1.0.0"),
    @semver.NamedConstraint::parse("lib-a", ">=1.5.0"),
    @semver.NamedConstraint::parse("lib-b", "<1.4.0"),
    @semver.NamedConstraint::parse("lib-c", ">=1.0.0"),
  ]
  match @semver.analyze_constraints(constraints) {
    Satisfiable(combined~, min_version~) =>
      fail("Unexpected intersection \{combined} starting at \{min_version}")
    Unsatisfiable(minimal_core~) =>
      assert_eq(minimal_core.map(c => c.label), ["lib-a", "lib-b"])
  }
}
```

`analyze_constraints` 处理同一包上的多条约束。交集非空时返回交集和最小版本，空输入对应全集与 `0.0.0-0`。交集为空时按输入顺序试删约束，得到一个极小不可满足核（MUC）。从核中再删任意一条，余下约束就可满足。多个核并存时，输入顺序可能改变结果，算法不保证核的条数最少。

### 解释匹配结果

```moonbit
test "prerelease gating and nearest accepted versions" {
  let ex = @semver.explain_str("^1.2.3", "1.5.0-beta")
  assert_false(ex.matched)
  assert_true(ex.branches[0].gated_by_prerelease)
  assert_true(ex.branches[0].failed_comparators.is_empty())
  assert_eq(ex.nearest_above, Some(@moonsver.Version::parse("1.5.0")))
  assert_eq(ex.nearest_below, None)
  let r = @moonsver.Range::parse("^1.2.3")
  let v = @moonsver.Version::parse("1.5.0-beta")
  assert_true(@semver.explain(r, v, policy=Always).matched)
}
```

分支从 0 编号。匹配成功时返回第一个命中分支，两侧建议均为 `None`。失败时，每个分支列出失败的比较符。只有全部比较符通过且预发布策略拒绝该版本时，`gated_by_prerelease` 才为真。

## CLI

需要 MoonBit 工具链和原生 C 编译环境。Windows 下使用 MSVC 和 Windows SDK。请用引号包裹范围，避免命令行解释器处理 `>`、`<`、`*` 和 `||`。

```sh
moon run cmd/main
moon run cmd/main -- help
moon run cmd/main -- --help
moon run cmd/main -- intersect "^1.2.3" "~1.4.0"
moon run cmd/main -- diff --syntax1 ruby "~> 1.2" --syntax2 npm "~1.2"
moon run cmd/main -- equiv --syntax1 cargo "1.2.3" --syntax2 npm "^1.2.3"
moon run cmd/main -- conflict "app=^1.0.0" "lib-a=>=1.5.0" "lib-b=<1.4.0" "lib-c=>=1.0.0"
moon run cmd/main -- explain "1.5.0-beta" "^1.2.3"
moon run cmd/main -- intersect --policy always ">=1.2.3-alpha <1.2.3" "^1.0.0"
```

| 命令 | 参数与输出 |
| --- | --- |
| `intersect` | 至少两个范围，输出交集和最小版本 |
| `diff` | 旧范围、新范围，输出变化类型和三个示例 |
| `equiv` | 两个范围，输出 `true` 或 `false` |
| `conflict` | 一个或多个 `label=range`，按第一个等号分隔，输出交集和最小版本或冲突核 |
| `explain` | 先版本、后范围，输出诊断和失败时的上下建议 |

`--syntax` 指定通用语法，取 `npm`（默认）、`cargo`、`ruby` 或 `strict`。多个范围可用 `--syntax1`、`--syntax2` 分别覆盖前两个范围的语法。`--policy` 接受 `same-tuple`、`always`、`never`，省略时沿用范围自身的策略。正常分析结果的退出码为 0，包括不匹配、空交集和冲突。参数或解析错误会写入标准错误并以非零码退出。

## 集合与边界语义

- `VersionSet::parse` 使用上游范围解析器。已有 `Range` 可用 `from_range`，也可以用 `from_range_with(range, policy)` 覆盖策略。每个 `ComparatorSet` 先求交，应用策略后再对分支求并。`SameTuple` 仅允许本分支中有预发布比较符的三元组，`Always` 保留预发布版，`Never` 只保留正式版。
- 集合按 SemVer 优先级区分版本，忽略构建元数据。正式版本号、接纳全部预发布版的版本号、仅接纳部分预发布版的版本号分别存储。每个区间左闭右开，重叠或相邻的区间合并。`to_string()` 用于展示区间，不能作为范围字符串重新解析。
- `empty`、`universal`、`releases_only`、`singleton`、`greater_than` 和 `less_than` 用于构造集合。`union`、`intersection`、`difference`、`symmetric_difference`、`complement` 返回新集合。补集以包含预发布版的全集为基准，默认策略的 `*` 只含正式版。
- `contains`、`is_empty`、`is_universal`、`is_subset_of`、`is_superset_of`、`is_equivalent_to`、`is_disjoint` 可直接查询。`witness_outside` 给出左侧独有的最小版本。`min_release` 只考虑正式版，`min_version` 也考虑预发布版。
- `max_version` 只返回确实存在的最大元。例如仅看正式版时，`<1.2.4` 的最大元是 `1.2.3`，但 `<2.0.0` 没有最大元，因为 `1.x.y` 仍可继续增大。同理，`<1.0.0-alpha.0` 在 `Always` 下有最大元 `1.0.0-alpha`。最近建议基于优先级，无需已发布版本清单，无法保证注册表中存在该版本。

## 结构与验证

| 路径 | 用途 |
| --- | --- |
| `moon.mod`、`moon.pkg` | 模块和库依赖 |
| `half_open.mbt`、`version_set.mbt` | 泛型半开区间与按版本号划分的预发布集合 |
| `diff.mbt`、`conflict.mbt`、`explain.mbt` | 差异分析、极小冲突核与匹配诊断 |
| `version_set_test.mbt`、`analysis_test.mbt`、`explain_test.mbt` | 7 项集合测试、8 项分析测试、6 项诊断测试 |
| `cmd/main/` | 原生 CLI 入口和可执行包配置 |
| `pkg.generated.mbti`、`cmd/main/pkg.generated.mbti` | `moon info` 生成的公开接口 |
| `.github/workflows/test.yml` | 格式、编译、测试、演示和命令行冒烟检查 |

原生和 wasm-gc 后端各通过 **21 项黑盒测试**。其中一项对照测试在每种语法下取 24 个范围、3 种策略和 132 个样本版本，共 38,016 次比较 `contains` 与上游 `Range::satisfies_with`。命令输出见 [DEVLOG](DEVLOG.md)。

```sh
moon fmt --check
moon check --deny-warn
moon test
moon test --target wasm-gc
moon info
```

## 许可证与依赖

本项目使用 [MIT 许可证](LICENSE)。唯一外部模块依赖是 [moonbitstack/moonsver](https://github.com/moonbitstack/moonsver) 0.2.2，采用 [Apache-2.0 许可证](https://github.com/moonbitstack/moonsver/blob/70ff93c0f3dcbd29d4dc5347ff5fa63eea2068ea/LICENSE)。本库直接复用其版本解析、优先级、范围语法、比较符和预发布策略。上游源码及许可证可在 Moon 安装的 `.mooncakes/moonbitstack/moonsver/` 下查看。`python123-ops/moondepsolve` 仅用于说明能力边界。
