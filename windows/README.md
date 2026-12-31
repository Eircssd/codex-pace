# Codex Pace for Windows

Windows 的原生 WinForms 系统托盘工具，建议受支持版本的 Windows 11；Windows 10 仅限微软仍支持的 LTSC/Enterprise 版本（[.NET 支持矩阵](https://learn.microsoft.com/en-us/dotnet/core/install/windows#supported-versions)）。已在 macOS 上通过 .NET 10 LTS（SDK 10.0.405）逻辑测试、本地官方 CLI 接口测试及 win-x64 交叉构建，尚未在真实 Windows 环境验证界面与托盘显示。右下角显示绿色、橙色、红色或灰色的已用额度数字徽标（灰色未知显示 —）（Windows 原生托盘没有 macOS 的任意文字显示区域），悬停查看“额度/时间”，点击展开完整详情，蓝色刻度代表时间进度。

- 5 分钟更新额度，1 分钟更新周期时间；点击详情、手动刷新可提前查询；失败显示灰色、旧值带 `~`。不将未知额度当作零。
- 读取已登录的本地官方 Codex CLI 的 JSON-RPC `account/rateLimits/read`，不会发起对话、读取认证文件、上传凭据或主动进行登录。不需管理员权限，不设置启动项。工具不打开浏览器或切换账号。
- 安装 Codex CLI 并登录；能在命令行运行 `codex --version`。支持 PATH 中的 `codex.exe`、官方 npm 的 `codex.cmd`；也可设置环境变量 `CODEX_PACE_CLI` 指向官方 CLI 绝对路径。如果使用仅有 ChatGPT 应用、CLI 尚未出现在 PATH 的安装，请另行安装官方 CLI。
- Plus 等账户实际返回的主要/次要窗口分别展示；菜单栏兼容一个窗口、多个窗口、未知或已过期额度。
- 自包含 Windows x64 发布包附带 .NET 10.0.16 运行时，无需另装 .NET。双击发布目录中的 `CodexPace.exe`，运行后从 Windows 系统托盘（可能在折叠图标内）访问。未经代码签名的构建可能触发 SmartScreen，请优先按源码自行构建，并核对来源。

[下载 Windows v0.1.3（自包含 x64 ZIP）](https://github.com/Eircssd/codex-pace/releases/tag/v0.1.3)。macOS v0.1.4 仅更新 Mac 界面，Windows 版本未变。

## 从源码构建
在 Windows 上使用官方 .NET 10 LTS SDK：
```powershell
dotnet run --project windows/Tests/PaceTests.csproj
dotnet publish windows/App/CodexPace.csproj -c Release -r win-x64 --self-contained true
# Release 文件位于 windows/App/bin/Release/net10.0-windows/win-x64/publish/
```
ARM64 Windows 可将 RID 改为 `win-arm64`。可用 `--demo` 参数启动模拟额度，不访问真实账户。
