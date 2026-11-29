# AGENTS.md — 在 Bottega 目录里干活的 agent 须知

Bottega 在 Studiolo 仓库的 `bottega/` 目录里。Studiolo 仓库根的 `AGENTS.md`、`CLAUDE.md` 和 Max 的全局 CLAUDE.md 照常适用；下面只写这个目录特有的。来源和署名见 `README.md`。

## 编译、测试（只经 testbox 的 Mac 节点）

- **Bottega 的编译、测试交 testbox 的 Mac 节点 `macos-1`**（就是 Mac Studio 本机），在 Mac Studio 上站在工作树根目录交，整条放后台等：编 Debug 版 `testbox --remote testbox@testbox-ctl submit --arch macos --project bottega --memory 8G --cpu 8 --wait`，跑全部测试加 `--recipe full`，别的命令用 `--cmd 'scripts/bottega-local …'`。任务在你交的那个目录里原地跑，一律经仓库根的 `scripts/bottega-local`；它的 `build`、`test`、`xcodebuild`、`swift` 在 testbox 任务外拒跑（退 2，印出该交的命令）。不裸跑 `xcodebuild`、`swift`、`xcodegen`。依据是 Studiolo 的 vault ADR-048（取代 ADR-043 的本机直跑）和仓库根 `CLAUDE.md`「Bottega 的编译、测试只经 testbox 的 Mac 节点」一节；MacBook 交会被拒，如实写「这台编不了」，不改交 108（108 编不了 macOS App）。
- 只编 Debug；发布版签名由 Max 本人做，脚本拒绝 Release。
- 派出去的代理不编译、不测试、不交 testbox，把命令写进回执交主会话交。同一目录、同一项目同时只跑一个，testbox 自己排队，不用再在 vault TASKS 登记占用。
- `** BUILD SUCCEEDED **`、`** TEST SUCCEEDED **` 之前只能报「代码改完·未验证」。`xcodebuild` 日志尾部的 `(N failures)` 不含细节，`grep "error:"` 才看得到真正的错误。
- 改过 `project.yml` 或增删源文件不用手动 generate：`build`、`test` 每次都先生成工程。
- **编过不等于能跑**：testbox 编好后，在任务外 `scripts/bottega-local run` 打开（它不编译；编好以后源码又改过就拒绝打开），起来后确认进程还在，才算验收。启动即崩先看 `~/Library/Logs/DiagnosticReports/*.ips` 的 `termination` 段。

## 不要擅自重启装好的 App

`scripts/quick_run.sh` 把 testbox 编好的 Debug 版装进 `/Applications/Bottega Dev.app`（它不编译），并退出、重启正在跑的那份。只有 Max 明确说「装上 / 重启」才执行；平时验证用 `scripts/bottega-local run`（打开的是 `build.noindex` 里那份）。

## 分层

依赖单向：`BottegaKit` ← `BottegaLink` ← `App/Workshop`；`Shared`、`Core/Support` 不引用 `Workshop`（各目录放什么见 `README.md`「代码分层」）。能做成纯逻辑的放 `BottegaKit`，只在 Mac 上有意义的放 `Shared`，都写测试；App 目标测不到，放进去的逻辑越少越好。Tillerwright 那套界面（`App/Views`、`Services`、`UI`，启动参数 `-classic`）2026-11-29 整层删了（T-266），最后一版是 `d01e5a9`。

## 界面的规矩（`BottegaKit`、`App/Workshop`）

- 协议以 LMAS 的 `docs/bottega-protocol.md` 为准，和 `fixtures/bottega/` 对不上时以测试数据为准。这边不改协议，有问题找 LMAS 的会话。序号按事件编：接得上 = `seq` 等于上一条的 `through` 加 1。
- 别人写的字（信、卡、测试输出、会话名、`Why.text`）一律 `Text(verbatim: UntrustedText.clean(…))` 或 `.line(…)`，不渲染 Markdown、不做链接。批准单的 `text` 用 `UntrustedText.revealing(…)`：一字不删，看不见的字符写成 ⟨U+XXXX⟩；签的摘要按原文算。
- 要签名的动作只从 `WorkshopModel` 发，先过 `HumanInput`；不加环境变量、启动参数一类的绕过。
- 按当时情形定的意图（`IntentDraft.keeps` 为 false：批、拒、停一轮、换模型、加减项目）只在连上并追平时发：模型里先过 `canDecideNow()`，连接层 `LinkClient.submit` 没追平就当场抛 `ConnectionLost`，不留到重连以后。
- 连接不是 live 时在等什么（连接、追事件、登记、正在登记、重新登记、别的原因停住）由 `LinkClient.Status.wait(of:)` 判，有测试；界面只给每一种配一句话、一个动作（`Wording.notLive`、`notNow`，`canRegisterAgain`），不在界面里再按状态或 `why.code` 另分一遍。
- 线上来的数字（`UInt64`）不直接 `Int(x)`、不直接做加减：用来往下数的经 `decodeNumber`（上界 `Wire.farthest`，2^53），只拿来显示的在归约时 `min(…, Wire.farthest)`，界面里 `Int(clamping:)`。超了会当场崩。
- 不用指纹就能签的钥匙（`SoftwareKeys`）只在 `BottegaTestKeys` 里，给包的测试和 `bottega-probe` 用；`project.yml`、App 的源码、`BottegaKit`、`BottegaLink` 都不引用它（`TestKeysStayOutTests` 看着）。
- 红色只表示「等你」；失败用图标加橙色或次要色。界面文字英文。

## 几条本仓库的坑

- Debug 用临时签名、没有 Team ID：Debug 配置必须关 hardened runtime，否则 debug dylib 过不了 library validation。
- 所有落盘与 Keychain 走 `AppInfo.storageName` / `keychainService`，绝不走 `AppInfo.name`（那是显示名）。

## 新增一条命令 / 快捷键

在 `App/Workshop/WorkshopApp.swift` 的 `WorkshopCommands` 里，放进对应的 `CommandGroup` / `CommandMenu`：`Button(…) { … }.keyboardShortcut(…)`，不能用的时候 `.disabled(…)`。菜单和 ⌘K（`Vetro/WorkshopPalette.swift`）共用、不止一行的逻辑写成 `WorkshopModel` 的方法，两边各调一行。

## 提交

中文，说清根因、改法与验证结论；同一根因的同类实例一并修全。
