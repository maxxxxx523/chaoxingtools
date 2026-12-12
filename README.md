<div align="center">

# chaoxingtools

**学习通视频自动播放**

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Windows](https://img.shields.io/badge/Platform-Windows-0078D4.svg)](#系统要求)
[![Node.js](https://img.shields.io/badge/Node.js-%3E%3D20-339933.svg)](#系统要求)
[![Release](https://img.shields.io/github/v/release/maxxxxx523/chaoxingtools)](https://github.com/maxxxxx523/chaoxingtools/releases)

</div>

面向 Windows 的学习通课程播放辅助工具，通过 Microsoft Edge 或 Google Chrome 自动登录、打开课程，并加载本地的 `v3_optimized.js` 课程播放脚本。

## 免责声明

- 本项目仅供学习、研究和个人课程播放辅助，不构成对任何课程或学习成果的保证。
- 使用者应遵守所在学校、课程及学习通平台的规则、用户协议和适用法律。不得绕过验证码、人脸识别、统一认证或其他安全校验，不得利用本项目代考、答题或获取不当收益。
- 本项目不会自动填写或解答章节测验、考试或作业，也不保证所有课程页面、平台更新或浏览器环境都能正常工作。
- 本项目按“现状”提供，不对可用性、准确性、适用性或持续可用性作任何明示或暗示的保证。使用过程中产生的账号异常、学习记录变化、数据丢失或其他直接或间接损失，由使用者自行承担。
- 使用者应自行保护账号、密码和浏览器登录状态，并仅在已获得授权的设备上运行本项目。
- 本项目与超星、学习通及相关平台或学校无任何隶属、赞助或官方合作关系；“学习通”等名称及商标归其各自所有者所有。

## 下载与发行版

正式发行包位于 `release/学习通启动器-v1.12.9-win64.zip`。解压后双击 `学习通启动器.exe` 即可使用，无需安装 Node.js。修改账号或课程时双击同目录下的 `学习通设置.exe`。

发行版是未进行商业代码签名的个人构建，首次运行时 Windows SmartScreen 可能显示“未知发布者”提示。

## 功能
- 双击启动，无需先打开浏览器
- 优先使用 Microsoft Edge，也可回退到 Google Chrome
- 保存账号、课程地址和浏览器登录状态
- 使用 Windows DPAPI 加密保存密码
- 自动检测并尝试登录账号密码
- 验证码、短信验证或统一认证时保留在浏览器中手动处理
- 自动加载课程播放脚本：
  - 默认以 `1.5x` 播放视频
  - 启动时检测课程完成状态，从第一个未完成视频开始
  - 检测暂停或长时间无进度时尝试恢复播放
  - 视频结束后重新扫描目录，继续第一个未完成视频
  - 检测到章节测验时尝试进入下一学习步骤，不自动答题
## 系统要求
- Windows
- Microsoft Edge 或 Google Chrome
- 使用发行版时不需要安装 Node.js 或 PowerShell
## 安装
普通用户请直接使用发行版压缩包。以下步骤仅用于源码开发和重新构建：

1. 下载或克隆本仓库，并保留目录结构：
   ```powershell
   git clone https://github.com/maxxxxx523/chaoxingtools.git
   cd chaoxingtools
   npm install
   ```
2. 确保以下文件和目录位于同一目录中：
   ```text
   启动学习通.cmd
   设置学习通账号.cmd
   launch.ps1
   browser-runner.js
   v3_optimized.js
   node_modules/
   ```
## 首次使用
1. 双击 `学习通启动器.exe`。
2. 在设置窗口中填写：
   - 学习通账号
   - 密码
   - 课程播放页地址
3. 点击 `保存`。
课程地址应填写进入课程后的播放页面，而不是学习通首页或课程列表首页。
浏览器会自动打开并尝试登录。若页面要求验证码、短信验证、人脸识别或学校统一认证，请在浏览器窗口中手动完成。登录状态会保存在专用浏览器配置中，后续通常无需重复登录。
## 以后使用
直接双击 `学习通启动器.exe`。启动器会：
- 查找并打开 Microsoft Edge 或 Google Chrome
- 自动登录已保存的账号
- 打开配置的课程播放页
- 检测课程目录并注入 `v3_optimized.js`
如果启动器无法找到浏览器，可以设置环境变量 `XUEXITONG_BROWSER_PATH`，将其指向浏览器可执行文件，例如：
```powershell
[Environment]::SetEnvironmentVariable(
  'XUEXITONG_BROWSER_PATH',
  'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
  'User'
)
```
修改此变量后请重新打开终端或重新登录 Windows。
## 修改账号或课程
双击 `学习通设置.exe`，修改账号、密码或课程地址后点击 `保存`。
保存设置时请先关闭浏览器窗口；再次双击 `学习通启动器.exe` 即可启动。
设置窗口中的“保存后立即启动课程播放器”选项可控制保存后是否立即启动。
## 配置与日志
启动器在当前 Windows 用户的本地目录中保存配置：
```text
%LOCALAPPDATA%\XuexitongPlayerV3
```
其中包括：
- `config.json`：账号、课程地址和加密后的密码
- `EdgeProfile`：浏览器登录状态和会话数据
- `launcher.log`：启动器日志
- `runner.pid`：自动化进程标识
密码使用 Windows Data Protection API（DPAPI）按当前 Windows 用户加密，只能由相同用户解密，不会写入明文密码。
启动失败时，请查看：
```text
%LOCALAPPDATA%\XuexitongPlayerV3\launcher.log
```
## 常见问题
### 找不到 Microsoft Edge 或 Google Chrome
确认浏览器已安装在标准目录，或通过 `XUEXITONG_BROWSER_PATH` 指定浏览器可执行文件的完整路径。
### 是否需要安装 Node.js
正式发行版不需要安装 Node.js，浏览器运行时已经打包在启动器中。只有从源码运行或重新构建时才需要 Node.js 20 或更高版本。
### 页面要求验证码或额外验证
请在打开的浏览器窗口中手动完成。安全验证不会被脚本绕过。
### 脚本未启动或提示未检测到课程目录
确认课程地址确实指向课程播放页，且页面中存在课程目录 `#coursetree`。页面结构发生变化时，可能需要更新 `v3_optimized.js`。
### 账号设置已修改但仍使用旧状态
先关闭学习通浏览器窗口，再修改设置并重新启动，以避免浏览器进程继续使用旧配置。
### 启动器重复运行
如果已有浏览器自动化进程在运行，启动器会记录并停止重复启动。若进程异常结束，可关闭浏览器并重新双击启动。
## 项目文件
| 文件 | 用途 |
| --- | --- |
| `学习通启动器.exe` | Release 版普通启动入口，内置浏览器运行时 |
| `学习通设置.exe` | Release 版账号和课程设置入口 |
| `启动学习通.cmd` | 旧版源码脚本启动入口 |
| `设置学习通账号.cmd` | 旧版源码脚本设置入口 |
| `launch.ps1` | 旧版 PowerShell 启动器、设置窗口和进程管理 |
| `browser-runner.js` | 通过 Playwright 打开浏览器、登录并注入脚本 |
| `v3_optimized.js` | 课程页面的视频播放与小节切换逻辑 |
| `launcher/Program.cs` | Release 版原生 Windows 启动器、设置窗口和内置运行时解压逻辑 |
| `launcher/SettingsLauncher.cs` | 独立的设置入口程序 |
| `build-release.ps1` | 生成并验证单文件 EXE 与发布压缩包 |
| `launcher/app.manifest` | 声明 Per-Monitor V2 DPI 感知和 Windows 兼容性 |
| `使用说明.md` | 简明使用说明 |
| `CHANGELOG.md` | 版本更新与问题修复记录 |
## 开发检查
```powershell
npm install
npm run check
```
检查命令会用 `node --check` 校验两个 JavaScript 主文件的语法。

## 构建 Windows Release

```powershell
npm install
npm run build:release
```

构建脚本会：
- 检查两个 JavaScript 主文件。
- 将 Node.js、Playwright、`browser-runner.js` 和 `v3_optimized.js` 压缩嵌入启动器。
- 生成原生 Windows 图形界面程序 `release/学习通启动器/学习通启动器.exe`。
- 生成设置入口 `学习通设置.exe`。
- 运行启动器自检和无头 Edge 冒烟测试。
- 生成 `release/学习通启动器-v1.12.9-win64.zip`。

如果构建机器没有 Edge，可临时使用 `npm run build:release -- -SkipSmokeTest` 跳过浏览器冒烟测试，但发布前仍应在有 Edge 或 Chrome 的 Windows 机器上完成一次实际启动验证。

## 许可证

本项目采用 [MIT License](LICENSE) 开源许可证。
