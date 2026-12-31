# Codex Pace

<img src="Assets/AppIcon.png" width="112" alt="Codex Pace 图标：绿色额度环与蓝色时间环" />

极简 Codex 额度监控，支持 macOS 与 Windows。macOS 菜单栏仅显示两个数字，Windows 使用系统托盘；详情颜色帮助快速判断额度使用节奏，点击展开详细对比面板。

![额度使用进度示意（模拟数值）](docs/menubar.svg)

## 选择系统

- **macOS 26+**：原生菜单栏数字、Liquid Glass 系统弹层。下面是 Mac 的功能与安装说明。
- **Windows 10/11**：原生系统托盘与额度详情面板；查看 [Windows 安装说明](windows/README.md) 或 [下载 Windows v0.1.3](https://github.com/Eircssd/codex-pace/releases/tag/v0.1.3)。Windows 通知区域不是 Mac 菜单栏，不支持任意长文本。

## macOS 功能

- **`26/42%`**：左侧是已消耗额度（26%），右侧是当前额度周期已经过去的时间（42%）。数字随系统菜单栏自动配色，无图标、文字或菜单栏进度条，减少刘海屏占用。
- 详情页用绿色 / 橙色 / 红色表示正常 / 消耗超前 / 接近额度上限或严重超前。橙色：比时间进度超前至少 3 个百分点。红色：已用至少 95%，或超前至少 20 个百分点。这些是提示阈值，不代表 OpenAI 官方限制状态或预测。
- 展开：单一进度条，石墨灰填充为已用额度，银灰刻度为已过时间，状态提示保留颜色；剩余额度、重置日期、倒计时、每日参考预算。短周期单独展示剩余额度，而不是日均预算。
- 支持当前账号实际返回的主要/次要窗口，不写死周期长度。多个窗口时菜单栏选择已用比例最高的未过期窗口（平局取更早重置）；展开可查看另一个窗口。
- 每 5 分钟查询；时间百分比每分钟更新，唤醒与打开详情时也会按需刷新。可手动刷新。获取失败时，上次读数标为过期 `~`；没有额度时显示占位符，不会将未知值当作 0%。已过期窗口不会继续显示旧百分比。
- 适配系统浅色、深色、原生 Liquid Glass；菜单栏使用原生模板图像由 macOS 根据实际背景自动配色，多显示器的非活动屏菜单栏数字遵循系统淡出效果。右键或面板菜单可切换登录时启动、刷新或退出。

## macOS 环境要求

- macOS 26 或更高（使用系统原生 Liquid Glass `NSPopover`）。在 macOS 27.2.1 / Apple Silicon 上测试。Intel 架构可从源码编译，但未进行真实 Intel 机器验收。
- 已安装且已登录 ChatGPT Mac 客户端、Codex Mac 客户端或官方 Codex CLI。需要 CLI 支持 `app-server` 的 `account/rateLimits/read`。
- 支持 Pro / Plus 等账号的真实返回额度；Plus 的单窗口、5 小时+每周双窗口通过模拟数据测试，实际额度和可用性以账号服务端返回为准。只有 API key 或没有订阅额度的账号可能不显示额度。
- 从源码编译需要 macOS 26+ SDK 的 Xcode 或 Command Line Tools；无需第三方依赖。

### 下载与安装

[GitHub Releases（通用 ZIP + SHA-256 校验）](https://github.com/Eircssd/codex-pace/releases/latest)。如果希望最可靠地安装，推荐下面的本机源码构建方式。

### 从源码安装（推荐）

```sh
git clone https://github.com/Eircssd/codex-pace.git
cd codex-pace
./scripts/test.sh
./scripts/install.sh
```

安装到 `~/Applications/Codex Pace.app`，并自动打开。无需管理员权限，不修改 Codex 配置。登录时启动需由用户在菜单中开启。若菜单栏拥挤导致系统自动隐藏它，可尝试按住 Command 拖动菜单栏项目重新排序，或隐藏其他不常用项目。

实时检查（不启动 UI）：

```sh
"$HOME/Applications/Codex Pace.app/Contents/MacOS/CodexPace" --check
```

本地构建是 ad-hoc 签名，不是 Developer ID 签名/公证。若下载的二进制被 Gatekeeper 拒绝，推荐本地源码构建，不需要关闭系统安全保护。若 CLI 不在常见位置，终端可设置绝对路径 `CODEX_PACE_CLI=/path/to/codex` 后直接启动应用的 executable。

## 隐私和数据口径

工具仅调用已登录的本地官方 `codex app-server`，经 JSON-RPC `initialize`、`account/rateLimits/read` 获取额度。不启动 thread 或模型请求，不发送提示词，不读取/存储账号凭据、浏览器 Cookie、聊天记录或客户数据，不调用额度购买/重置接口。Codex CLI 自身按正常方式向 OpenAI 查询。工具不向自有服务器发送数据，无遥测和自动更新。额度数据仅在内存中保存。不提供网页登录或跳转入口，避免混淆默认浏览器与本机 Codex 账号。

时间进度 = `(1 - 距离重置秒数 / 周期秒数) × 100%`；额度来自 Codex 返回的 `usedPercent`。比较基准为自然时间平均消耗，不是假定个人工作时间或预测未来可用次数。周期长度、重置时间或额度未知时显示未知。每日参考预算按剩余天数计算，最后不足一天按一天计算。

`app-server` 协议仍可能随 Codex 版本改变，因此客户端更新后如果显示不可用，请更新 Codex Pace 或先检查 CLI 登录状态。

## macOS 开发

```sh
./scripts/test.sh
./scripts/build.sh
open "build/Codex Pace.app"
# 模拟数据预览（不查询真实账号）
"build/Codex Pace.app/Contents/MacOS/CodexPace" --demo
# 通用 binary（在支持该 SDK 的 Mac 上构建）
ARCHES="arm64 x86_64" ./scripts/build.sh
```

本项目独立实现，设计参考 [Claude Usage Tracker](https://github.com/hamed-elfayome/Claude-Usage-Tracker)、[Codex Meter Mini](https://github.com/sj-zetic/codex-meter-mini) 的菜单栏节奏与空间适配思路。未复制其专有图标，也未使用 OpenAI 品牌图标。Codex 和 ChatGPT 是 OpenAI 的产品，本项目为非官方独立工具。

MIT License.
