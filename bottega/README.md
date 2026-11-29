# Bottega

Max 自用的 macOS 原生 App：在本机聊天、管 Agent。Swift 6 + SwiftUI + Liquid Glass，Apple silicon、macOS 26 起。设计在 Studiolo 的 vault `项目/Studiolo-Docs/01-框架/Bottega/`（入口 `Bottega-入口.md`）。

**来历**：代码从 Tillerwright 原样搬来、只改了名（Studiolo T-225，2026-11-22，来源是冻结的本地仓库 `~/All-Project/1-Max_Workflow` 的 main `cd4cb8b`，历史留在那里）。

**P1（T-240 起）**：只当 LMAS 的窗口，经 `ui.sock` 直连本机的 LMAS，自己不起任何 Agent 的 CLI（协议在 LMAS 仓库 `docs/bottega-protocol.md`，版本 1）。Tillerwright 那套界面（自己起各家 CLI、Crew，原来用启动参数 `-classic` 打开）2026-11-29 整层删掉了（T-266）；要看去 git 历史，删之前的最后一版是 `d01e5a9`。

## 出处

Bottega 是 [Droppy Code](https://getdroppycode.app) 1.6.0 的修改版（经 Tillerwright 魔改，再改名重做）。**Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app**，以 GNU AGPL v3 加署名附加条款发布，它本身源自 T3 Tools Inc. 的 T3 Code（MIT）。终端是 Miguel de Icaza 的 SwiftTerm（MIT）。

这是一个**修改版**，不是 Droppy Code，也不由 Droppy 或 Jordy Spruit 发布、背书。只自用、不分发、不给别人经网络用（vault Bottega-6 第 4 节）。

照 [LICENSE](LICENSE) 第 7(a) 条，署名放在这几处：App 的版权字段（Bottega › About Bottega 面板里显示）、本 README、每个源文件的第一行（或 shebang 下一行）。第三方声明 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 和商标政策 [TRADEMARK.md](TRADEMARK.md) 取自 Droppy Code 1.6.0 原样（Tillerwright 曾按它的 ADR-003 删掉，搬进 Studiolo 时补回），和 LICENSE 一起打进 App（`Contents/Resources`）。新加的源文件也照第一行的写法带上署名。[CHANGELOG.md](CHANGELOG.md) 是上游 Droppy Code 的。

## 编译、测试、运行

**编译、测试只交 testbox 的 Mac 节点 `macos-1`（就是 Mac Studio 本机），一律经仓库根的 `scripts/bottega-local`**（Studiolo 的 vault ADR-048）。在 Mac Studio 上站在工作树根目录交，任务在这个目录里原地跑，产物留在原处；`build`、`test`、`xcodebuild`、`swift` 在 testbox 任务外拒跑。不裸跑 `xcodebuild`、`swift`。

编 Debug 版（配方默认 `scripts/bottega-local build`）：

```bash
testbox --remote testbox@testbox-ctl submit --arch macos --project bottega --memory 8G --cpu 8 --wait
```

编并跑全部测试（`scripts/bottega-local test`）：

```bash
testbox --remote testbox@testbox-ctl submit --arch macos --project bottega --memory 8G --cpu 8 --recipe full --wait
```

testbox 编好以后，在本机打开看（不编译）：

```bash
scripts/bottega-local run
```

- `build`／`test` 先按 `project.yml` 用 xcodegen 重新生成 `Bottega.xcodeproj`（**不要手改工程**），再编 Debug 版 `Bottega Dev.app`，产物在 `bottega/build.noindex/dev`（每个 worktree 一份），成功后记一个「编好了」的戳 `build.noindex/dev/testbox-built`（内容是任务号）。
- `run` 只在 testbox 任务外跑：不编译，打开 testbox 编好的那份，不装进 `/Applications`；戳之后 `bottega/` 下的源文件又改过就拒绝（`.md`、构建目录、生成的工程不算）。testbox 收不到 `open` 起的 App，所以不在任务里起 App。
- `test` 跑 `BottegaTests`（不进 App，只看编出来的包）和核心包的 `BottegaKitTests`、`BottegaLinkTests`，都是 Swift Testing。只跑核心包：`testbox --remote testbox@testbox-ctl submit --arch macos --project bottega --memory 8G --cpu 8 --cmd 'scripts/bottega-local swift test --package-path BottegaKit' --wait`。
- 只编 Debug，Debug 用临时签名（ad hoc，不碰钥匙串）。**发布版由用户本人签**：脚本拒绝 Release 和 archive。
- `scripts/quick_run.sh` 把 testbox 编好的 Debug 版装进 `/Applications/Bottega Dev.app` 并重启（它不编译，源码比编好的新就拒绝），会退出正在跑的那份，只在 Max 说「装上」时用。

## 连 LMAS

- Settings 里选 LMAS 的运行目录（里面有 `ui.sock` 的那个）。第一次连要登记：在 Secure Enclave 里做两把钥匙（日常、批准），批准那把每次签都要 Touch ID；一个 LMAS 只收一台设备，换钥匙要等 LMAS 片 8。每个 LMAS 各用一套钥匙；回执丢了或设备号丢了，用原来的钥匙再登记一遍拿回同一个号。
- 事件不落盘，每次连上从头取，断线只在内存里接着取。落盘的只有 Application Support 下 `lmas/`：钥匙的密文（Debug 版；发布版放钥匙串）、这台 Mac 在那个 LMAS 的设备号、还没发出去的话。
- 凡是要签名的（说话、答、批、拒、登记）只认前台窗口里真键盘、真鼠标的操作，别的程序发来的按键、点击、辅助功能按压都不认，一次按压只算一次，没有绕过的开关。
- 键位：Return 换行，⌘Return 发送；框空时 ⌘Return 打开等得最久的批准单，看完全文再按一次 ⌘Return 弹 Touch ID。J、K 在时间线、泳道、卡板里移动。⌘1～⌘5 切固定的五页。
- 批准单：App 连着、在跟事件，Mac 弹窗先让 2 分钟（LMAS 那边定的）；先点的算，后到的写「已经答过了」。签的摘要照 LMAS 发来的字节算，一个字节不改。
- 连真的 LMAS 试：在 LMAS 仓库里 `scripts/lmas-local demo`（假的 CLI，不花额度；`--dir <短路径>` 停了留着），Bottega 这边 `open --env BOTTEGA_RUN_DIRECTORY=<它打印的 ui.sock 所在的目录> "bottega/build.noindex/dev/Build/Products/Debug/Bottega Dev.app"`。
- 不用界面、不用指纹地验连接（交 testbox：`--cmd 'scripts/bottega-local swift run --package-path Probe bottega-probe …'`）：`scripts/bottega-local swift run --package-path Probe bottega-probe <运行目录> <放钥匙的临时目录> [<把事件和一轮里的细节录成文件>]`，一行一个命令（`register <名字>`、`state`、`reconnect`、`reload`、`forget`、`seen`、`say <会话> <话>`、`interject`／`tell <线|last> <会话> <话>`、`answer <信|last> <话>`、`file <会话> <字节数>`、`asks`、`approve`／`decline <单|last>`、`approve-unread <单|last>`（带错的摘要）、`cut`（下一条意图的答复丢掉）、`flood <会话> <条数>`、`name <线> <标题>`、`pin`／`unpin`／`archive`／`unarchive <线>`、`read <线> [<号>]`、`add-project <名字> <路径>`、`remove-project <名字>`、`open <项目> <哪家> <角色> <模型|-> <强度|-> [<第一句话>]`、`model <线> <会话> <模型> [<强度>]`、`stop <轮>`、`lines`、`models`、`mail`、`overview`、`turns`、`turn <轮>`（取回来的和推来的对一遍，不一样就印出来）、`wait <毫秒>`、`quit`）。`Probe/` 是单独一个包，进不了 App；它登记的钥匙是软件做的，**只对演示用的 LMAS 用**。测试跑不了这件事：测试进程是 Apple 签的，LMAS 不认。
- LMAS 正式的 `--bottega` 不认带 `get-task-allow`、关了库校验之类 entitlements 的程序（协议第 2 节）。发布版编好后先看一眼：`codesign -d --entitlements - Bottega.app` 里没有这几样；有 `get-task-allow` 就在 `project.yml` 的 Release 里加 `CODE_SIGN_INJECT_BASE_ENTITLEMENTS: NO`。
- 只看界面、不连 LMAS：Debug 版 File › Open Recording…，开 `samples/waiting.jsonl`、`samples/turns.jsonl`（一轮里的细节，含 `live` 那些行）或 `BottegaKit/Tests/BottegaKitTests/Fixtures/events.jsonl`。只有 Debug 版认这几个环境变量：`BOTTEGA_RECORDING`（事件流文件）、`BOTTEGA_RUN_DIRECTORY`（这一次连哪个运行目录）、`BOTTEGA_PAGE`（`dispatcher`、`waiting`、`board`、`activity`、`devices`、`line:<号>`）、`BOTTEGA_DETAIL`（`card:<号>`、`message:`、`merge:`、`test:`、`turn:`）、`BOTTEGA_LANES=0`。
- 测试数据是 LMAS `fixtures/bottega/` 的复制品，不手改：`bottega/scripts/sync_lmas_fixtures.sh` 比对，`--apply` 更新。

## 数据

Debug 与 Release、以及本机若装有上游 Droppy Code，三者的数据完全分开：

| build | Application Support | bundle id |
|---|---|---|
| Bottega Dev | `Bottega Dev/` | `me.studiolo.bottega.dev` |
| Bottega | `Bottega/` | `me.studiolo.bottega` |
| 上游 Droppy Code | `Droppy Code/` | `iordv.droppycode` |

现在只用 Application Support 下的 `lmas/`（见「连 LMAS」）。旧界面留下的（同一个目录里的 `threads/`、`attachments/`、`mcp/`、`theme/`，`~/.bottega-dev/`、`~/.bottega/`，钥匙串里各家账号的条目）不读也不删。

## 终端和项目脚本

- 有工作树的线（任务卡的线、你发起的直连线）各有终端：标题栏的终端按钮或 ⌘J，开在那条线的工作树里、以你的身份跑、不经 LMAS（vault Bottega-6 D7，做法在 Bottega-5 第 7 节）。
- 脚本写在工作树根上的 `bottega.json`（没有就认 `droppy-code.json`）。Agent 写得到这个文件，所以每条命令都要你看完全文、亲手点 Run 才跑；同一工作树同一条命令，App 开着的时候不再问：

```json
{ "scripts": [ { "name": "Build", "command": "scripts/quick_run.sh", "icon": "hammer.fill" } ] }
```

- `icon` 写任意 SF Symbol 名，旧的 test / lint / configure / build / debug 也认。
- 同一脚本再次运行会在它上次的终端标签里重新开始。
- 脚本里 `$BOTTEGA_PROJECT_ROOT`（兼容 `$DROPPY_CODE_PROJECT_ROOT`）是那条线的工作树。

## 代码分层

| 目录 | 内容 |
|---|---|
| `BottegaKit/Sources/BottegaKit` | 纯逻辑，不碰窗口和网络：线上类型、签名原文和验签、事件归约、发件箱、草稿发给谁、不可信文字的处理。P3 的 iPhone App 共用 |
| `BottegaKit/Sources/BottegaLink` | 连接：unix socket、握手、登记、跟事件、断线重连、发意图、Secure Enclave 的钥匙 |
| `Shared` | App 和 `BottegaTests` 都编进去的纯代码：外观、尺寸、终端的环境和规矩 |
| `Bottega/Core/Support` | App 自己的几样底子：`AppInfo`（叫什么、东西放哪）、`Shell`（起进程、读登录 shell 的环境）、`HangWatchdog`（主线程卡住时留下现场） |
| `Bottega/App/Workshop` | 界面：`Model` 是页面状态和唯一的发送口，`Views` 是各页，`Vetro` 是玻璃外观的控件和面板，`Terminal` 是终端 |

依赖只有一个方向：`BottegaKit` ← `BottegaLink` ← `Workshop`；`Shared`、`Core/Support` 不引用 `Workshop`。新代码放依赖得起的最低层，能做成纯逻辑的放 `BottegaKit` 或 `Shared` 并写测试。
