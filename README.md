# QuotaBar

把鼠标移到 Mac 菜单栏的仪表图标上，就能看到 Codex 的 **5 小时额度、每周额度和下次重置时间**。面板随系统切换深浅色，支持简体中文和英文。

[下载 macOS 应用](https://github.com/ZWY631/QuotaBar/releases/latest/download/QuotaBar-macOS.zip) · [版本与校验值](https://github.com/ZWY631/QuotaBar/releases/latest) · [本地编译](#本地编译) · [English](#english)

<p>
  <img src="Docs/light.png" width="45%" alt="浅色模式下的剩余额度与倒计时">
  <img src="Docs/dark.png" width="45%" alt="深色模式下的剩余额度与倒计时">
</p>

图中使用演示数据。实际窗口、套餐名称和重置时间由你的账号决定。

## 安装

1. 使用 macOS 13 或更新版本。先在含 Codex 的 ChatGPT 桌面版或 [Codex CLI](https://developers.openai.com/codex/cli/) 中使用 ChatGPT 账号登录。
2. 下载并解压 [QuotaBar-macOS.zip](https://github.com/ZWY631/QuotaBar/releases/latest/download/QuotaBar-macOS.zip)，将 QuotaBar 拖入“应用程序”后打开。
3. 在菜单栏右上角找仪表图标。应用不在程序坞显示。如果菜单栏空间不足，双击应用即可再次打开面板，然后将显示方式改为“仅图标”。

应用采用本地临时签名，未经 Apple 开发者 ID 签名和公证。系统可能会拦截下载的应用。请先核对发布页上的 SHA-256，也可以直接按下文从源码构建。无需关闭系统安全功能。

## 怎么看

| 操作 | 效果 |
| --- | --- |
| 悬停 | 展开面板。移走指针后自动收起 |
| 单击图标 | 保持面板打开。再次单击或点到外面即可关闭 |
| 右键单击或点齿轮 | 调整菜单栏数字、刷新间隔、悬停、语言、通知和登录启动 |
| 点击刷新 | 立即查询最新数据 |
| 点击「官方用量页」 | 打开 [ChatGPT 用量页](https://chatgpt.com/codex/settings/usage) 核对 |

点击打开面板后还可使用 ⌘R 刷新、⌘, 进入设置、Esc 关闭面板、⌘Q 退出。

- **数字表示剩余比例**。菜单栏默认显示最短周期。切换为「两项」后按周期从短到长排列。仅有一个额度窗口时只画一个圆环。
- **倒计时** 显示到下次重置的时间。下方的日期与时刻使用 Mac 的本地时区。到点后会再次查询，确认之前显示「等待更新」。
- **本周用量节奏** 里，彩条表示已用比例，竖线表示本周期已经过去的时间。日均可用等于剩余百分比除以剩余天数，最后不足一天按一天算。它是均匀分配的参考值，服务端没有设置这项每日限额。
- **自动刷新** 可选 1、3、5 或 15 分钟。默认每 3 分钟一次，唤醒、到达重置时间及打开超过 30 秒未查询的面板时会复查。联网失败会显示上次读数和提示，并逐步延长重试间隔。
- **可选提醒** 仅当运行期间检测到额度从 10% 以上降至 10% 或以下，或从该范围恢复时发送。通知和登录启动默认关闭。

## 数据与隐私

QuotaBar 通过本机的 [Codex App Server](https://learn.chatgpt.com/docs/app-server) 调用 `account/rateLimits/read`。它显示该接口返回的额度组，通常是 Codex 使用额度。普通聊天中单个模型的消息次数、API 账单和充值余额不在面板内。另有多个额度组时可在设置里切换。

- 优先使用“应用程序”内 ChatGPT 或 Codex 附带的命令行工具，也识别 Homebrew、npm 及常见 nvm 安装路径。
- 账号登录与联网查询由 Codex 负责。QuotaBar 不直接读取认证文件、浏览器 Cookie 或对话记录，不发送模型提示词，不接入第三方统计服务。
- 额度读数保存在内存里。偏好设置保存在本机。发布的示意图由固定测试数据渲染。
- 如果出现「未能读取」或「尚未同步」，请检查网络和 Codex 登录状态，更新客户端后再试。仅 API Key 登录可能无法获取订阅额度。可以用 Codex 的 `/status` 或官方用量页核对。
- 卸载时先在设置中关闭「登录时启动」，退出应用后移到废纸篓即可。

## 本地编译

需要 macOS 和较新的 Xcode Command Line Tools。首次安装工具可运行 `xcode-select --install`。不需要额外 Swift 包、Node.js 构建工具或第三方服务。

```bash
git clone https://github.com/ZWY631/QuotaBar.git
cd QuotaBar
bash Scripts/test.sh
ARCHS="$(uname -m)" bash Scripts/build.sh
open dist/QuotaBar.app
```

已经下载源码 ZIP 的用户，可以在终端进入解压后的目录，从测试命令开始执行。

| 命令 | 用途 |
| --- | --- |
| `bash Scripts/test.sh` | 离线检查额度计算和接口异常处理 |
| `bash Scripts/test-panel.sh` | 在图形桌面上使用模拟指针位置测试菜单栏面板 |
| `bash Scripts/preview.sh` | 用演示数据生成中英文截图 |
| `bash Scripts/package.sh` | 测试、构建 arm64 和 x86_64 通用版本，生成 ZIP 和 SHA-256 |

## English

QuotaBar is a native macOS menu bar monitor for the limits reported by your signed-in Codex account. Hover to see remaining allowances and reset times. Click to keep the panel open. Right-click for settings, including the language switch, optional notifications and launch at login.

[Download for macOS 13+](https://github.com/ZWY631/QuotaBar/releases/latest/download/QuotaBar-macOS.zip) or run the build commands above. The universal binary is ad hoc signed and has no Apple notarization. The app delegates authentication and network requests to the local Codex CLI. It keeps readings in memory, stores preferences locally, and includes no third-party analytics.

<img src="Docs/english.png" width="376" alt="QuotaBar with sample data in English">

QuotaBar 是独立开发的第三方工具，与 OpenAI 无隶属关系。This project is independent and is not affiliated with OpenAI.
