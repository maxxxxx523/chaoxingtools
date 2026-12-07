# chaoxingtools
学习通视频自动播放
面向 Windows 的学习通课程播放辅助工具，通过 Microsoft Edge 或 Google Chrome 自动登录、打开课程，并加载本地的 `v3_optimized.js` 课程播放脚本。
> 本项目仅用于个人学习和课程播放辅助。请遵守学校与平台规则，不要绕过验证码、人脸识别、统一认证或其他安全校验；脚本不会自动填写或解答章节测验。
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
- Node.js 20 或更高版本
- PowerShell
## 安装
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
1. 双击 `启动学习通.cmd`。
2. 在设置窗口中填写：
   - 学习通账号
   - 密码
   - 课程播放页地址
3. 点击 `Save`。
课程地址应填写进入课程后的播放页面，而不是学习通首页或课程列表首页。
浏览器会自动打开并尝试登录。若页面要求验证码、短信验证、人脸识别或学校统一认证，请在浏览器窗口中手动完成。登录状态会保存在专用浏览器配置中，后续通常无需重复登录。
## 以后使用
直接双击 `启动学习通.cmd`。启动器会：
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
双击 `设置学习通账号.cmd`，修改账号、密码或课程地址后点击 `Save`。
保存设置时关闭浏览器窗口后，再次双击 `启动学习通.cmd`。
设置窗口中的“Launch automatically after saving”选项可控制保存后是否立即启动课程播放器。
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
### 找不到 Node.js
安装 Node.js 20 或更高版本，并确认 `node.exe` 位于系统 `PATH` 或标准安装目录中。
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
| `启动学习通.cmd` | 普通启动入口 |
| `设置学习通账号.cmd` | 打开账号和课程设置 |
| `launch.ps1` | Windows 启动器、设置窗口和进程管理 |
| `browser-runner.js` | 通过 Playwright 打开浏览器、登录并注入脚本 |
| `v3_optimized.js` | 课程页面的视频播放与小节切换逻辑 |
| `使用说明.md` | 简明使用说明 |
| `CHANGELOG.md` | 版本更新与问题修复记录 |
## 开发检查
```powershell
npm install
npm run check
```
检查命令会用 `node --check` 校验两个 JavaScript 主文件的语法。
