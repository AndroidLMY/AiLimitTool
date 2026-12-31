<h1 align="center">AiLimitTool</h1>

<p align="center">在 macOS 菜单栏查看 Codex 套餐、剩余额度和重置时间。</p>
<p align="center"><strong>简体中文</strong> · <a href="README.en.md">English</a> · <a href="LICENSE">MIT</a></p>
<p align="center"><a href="https://github.com/AndroidLMY/AiLimitTool/releases/download/v1.0.0/AiLimitTool-1.0.0-universal.dmg"><strong>下载 macOS 通用版 DMG · 1.0.0</strong></a> · <a href="https://github.com/AndroidLMY/AiLimitTool/releases/tag/v1.0.0">版本说明</a></p>

<p align="center">
  <img src="docs/images/preview.png" width="536" alt="AiLimitTool 菜单栏显示 Pro 和 5 小时剩余 34%，展开后可见每周剩余 72% 和各自的重置时间">
  <br>
  <sub>原生界面示意图，使用虚构额度与时间。玻璃背景为模拟效果。</sub>
</p>

写代码时，抬头就能看到当前还剩多少 Codex 额度。点击菜单栏，查看每个周期的剩余百分比、下次重置时间和倒计时。应用常驻菜单栏，不占用 Dock。

## 下载安装

1. [下载 AiLimitTool 1.0.0](https://github.com/AndroidLMY/AiLimitTool/releases/download/v1.0.0/AiLimitTool-1.0.0-universal.dmg)。同一个 DMG 适用于 Apple Silicon 和 Intel Mac，需 macOS 13 或更高版本。
2. 打开 DMG，将 **AiLimitTool** 拖到 **Applications（应用程序）**，然后推出磁盘映像。
3. 从「应用程序」启动 AiLimitTool，在屏幕顶部的菜单栏查看额度。安装 DMG 版无需 Xcode。

此版本采用临时签名，尚未通过 Apple 公证，macOS 可能阻止首次打开。可查看 [Apple 安全说明](https://support.apple.com/zh-cn/102445)，或自行从源码构建。

如需校验下载文件，将 [SHA-256 校验文件](https://github.com/AndroidLMY/AiLimitTool/releases/download/v1.0.0/AiLimitTool-1.0.0-universal.dmg.sha256) 和 DMG 放在同一目录，在该目录运行 `shasum -a 256 -c AiLimitTool-1.0.0-universal.dmg.sha256`。

## 使用前准备

- macOS 26 及以上使用原生液态玻璃，较早版本使用系统毛玻璃。当前应用界面为简体中文。
- 安装 [Codex CLI](https://developers.openai.com/codex/cli/)，使用 ChatGPT 账号登录。应用也会查找桌面应用内附的 CLI。仅使用 API 密钥无法查询 ChatGPT 套餐额度。

如果通过终端安装了 Codex CLI，可运行 `codex login status` 查看登录状态。尚未登录时运行 `codex login`，选择 ChatGPT 登录。

## 从源码构建

需要 Xcode 26 或更高版本及其 macOS SDK。工程使用 Swift、SwiftUI 和 AppKit，没有第三方 Swift 包依赖。

通过 GitHub 的 **Code → Download ZIP** 下载并解压源码，或用 Git 克隆仓库。在包含 `Package.swift` 的工程根目录运行以下命令。

```sh
./Scripts/build-app.sh
open dist/AiLimitTool.app
```

脚本会生成本机临时签名的应用并校验签名。若要登录时自动启动，建议先将应用移到「应用程序」，再从该位置打开并启用开关。开发时可直接用 Xcode 打开 `Package.swift`。

运行 `./Scripts/build-dmg.sh` 可在 `dist/` 中生成通用版 DMG 和 SHA-256 校验文件。

## 选择菜单栏显示的周期

点击菜单栏中的额度，再点右上角齿轮，找到「菜单栏显示周期」。选择立即生效并在重启后保留。

| 选项 | 菜单栏显示 |
| --- | --- |
| 自动（默认） | 显示剩余百分比最低的周期。相同时优先较短周期 |
| 5 小时 | 优先显示 `5h` 和对应的剩余量 |
| 每周 | 优先显示 `周` 和对应的剩余量 |

**所有百分比都表示剩余量。** 例如 `Pro | 5h 34%` 表示当前 5 小时周期还剩 34%。如果账号只返回每周额度，菜单栏会临时显示每周数据。所选周期恢复后自动切回，展开面板始终列出实际返回的周期。

- **刷新**　默认每 5 分钟查询一次，也可选 1 或 15 分钟。点击刷新按钮可立即查询。到达重置时间后重新获取数据。
- **提醒**　剩余量不超过 20% 时显示橙色，不超过 10% 时显示红色。低额度系统通知和登录时启动默认关闭，可分别开启。
- **收起**　再次点击菜单栏项目、点击外部或按 Esc。

## 数据与隐私

AiLimitTool 通过本机 [Codex App Server](https://developers.openai.com/codex/app-server/) 的 `account/read` 和 `account/rateLimits/read` 只读查询，网络访问由 Codex CLI 完成。应用不要求粘贴密钥，不直接解析登录凭据文件，不读取对话，也没有自建后端或分析服务。

CLI 可能返回用户 ID、邮箱和工作区名称。应用只在内存中使用这些信息生成账号标识，以免账号切换后显示旧数据。额度快照和提醒去重记录只保存在内存中，显示偏好保存在本机。启用通知后，macOS 可能在通知中心显示剩余额度。

## 常见问题

| 现象 | 处理方式 |
| --- | --- |
| 显示 `—` | 暂无有效数据。检查网络和 CLI 登录状态后重试。`0%` 才表示已用完 |
| 百分比后有 `!` | 刷新失败，暂时显示已确认属于同一账号的上次结果。展开查看更新时间 |
| 与桌面端显示不一致 | 核对 CLI 和桌面端是否登录了同一账号及工作区。应用以 CLI 返回值为准 |
| 找不到 CLI 或接口不兼容 | 安装或更新 Codex CLI，重新登录后再试 |

在工程根目录运行 `./dist/AiLimitTool.app/Contents/MacOS/AiLimitTool --check` 可单次查询并退出。输出包含套餐、额度和重置时间，公开反馈问题前请先脱敏。

## 开发与许可

运行 `swift test` 执行离线测试，测试使用模拟 CLI 和虚构账号。更多细节见[行为说明与验收场景](REQUIREMENTS.md)。

本项目采用 [MIT 许可证](LICENSE)，由社区独立开发，与 OpenAI 无隶属关系。
