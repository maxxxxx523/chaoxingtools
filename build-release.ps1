param(
    [switch]$SkipSmokeTest
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$projectRoot = $PSScriptRoot
$buildRoot = Join-Path $projectRoot '.build'
$runtimeStage = Join-Path $buildRoot 'runtime'
$runtimeArchive = Join-Path $buildRoot 'runtime.zip'
$releaseRoot = Join-Path $projectRoot 'release'
$releaseStage = Join-Path $releaseRoot '学习通启动器'
$releaseZip = Join-Path $releaseRoot '学习通启动器-v1.12.9-win64.zip'
$cscPath = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$appManifest = Join-Path $projectRoot 'launcher\app.manifest'

function Assert-ChildPath {
    param(
        [string]$Path,
        [string]$Parent
    )

    $resolvedPath = [IO.Path]::GetFullPath($Path)
    $resolvedParent = [IO.Path]::GetFullPath($Parent).TrimEnd('\') + '\'
    if (-not $resolvedPath.StartsWith($resolvedParent, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to modify a path outside the expected directory: $resolvedPath"
    }
}

function Reset-Directory {
    param(
        [string]$Path,
        [string]$AllowedParent
    )

    Assert-ChildPath -Path $Path -Parent $AllowedParent
    if (Test-Path -LiteralPath $Path) {
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
    New-Item -ItemType Directory -Path $Path -Force | Out-Null
}

Write-Host '[1/7] Checking source files'
& npm.cmd run check
if ($LASTEXITCODE -ne 0) {
    throw 'JavaScript syntax check failed.'
}

$nodeCommand = Get-Command node.exe -ErrorAction Stop
$nodeVersionText = & $nodeCommand.Source -p 'process.versions.node'
if ($LASTEXITCODE -ne 0) {
    throw 'Could not determine the installed Node.js version.'
}
$nodeMajor = [int]($nodeVersionText.Split('.')[0])
if ($nodeMajor -lt 20) {
    throw "Node.js 20 or newer is required to build the runtime; found $nodeVersionText."
}
if (-not (Test-Path -LiteralPath $cscPath)) {
    throw "The Windows C# compiler was not found: $cscPath"
}
if (-not (Test-Path -LiteralPath $appManifest)) {
    throw "The application manifest was not found: $appManifest"
}

Write-Host '[2/7] Preparing bundled browser runtime'
Reset-Directory -Path $buildRoot -AllowedParent $projectRoot
Reset-Directory -Path $runtimeStage -AllowedParent $buildRoot

Copy-Item -LiteralPath $nodeCommand.Source -Destination (Join-Path $runtimeStage 'node.exe')
Copy-Item -LiteralPath (Join-Path $projectRoot 'browser-runner.js') -Destination $runtimeStage
Copy-Item -LiteralPath (Join-Path $projectRoot 'v3_optimized.js') -Destination $runtimeStage

$playwrightSource = Join-Path $projectRoot 'node_modules\playwright-core'
if (-not (Test-Path -LiteralPath $playwrightSource)) {
    throw 'playwright-core is missing. Run npm install before building.'
}
$runtimeNodeModules = Join-Path $runtimeStage 'node_modules'
New-Item -ItemType Directory -Path $runtimeNodeModules -Force | Out-Null
Copy-Item -LiteralPath $playwrightSource `
    -Destination (Join-Path $runtimeNodeModules 'playwright-core') `
    -Recurse

Write-Host '[3/7] Compressing embedded runtime'
if (Test-Path -LiteralPath $runtimeArchive) {
    Remove-Item -LiteralPath $runtimeArchive -Force
}
Compress-Archive -Path (Join-Path $runtimeStage '*') -DestinationPath $runtimeArchive -CompressionLevel Optimal

Write-Host '[4/7] Compiling launcher executable'
if (-not (Test-Path -LiteralPath $releaseRoot)) {
    New-Item -ItemType Directory -Path $releaseRoot -Force | Out-Null
}
Reset-Directory -Path $releaseStage -AllowedParent $releaseRoot

$mainExe = Join-Path $releaseStage '学习通启动器.exe'
$settingsExe = Join-Path $releaseStage '学习通设置.exe'
$frameworkRoot = Split-Path -Parent $cscPath

$mainArguments = @(
    '/nologo',
    '/target:winexe',
    '/platform:anycpu',
    '/optimize+',
    '/codepage:65001',
    "/win32manifest:$appManifest",
    "/out:$mainExe",
    "/resource:$runtimeArchive,XuexitongRuntime.zip",
    "/reference:$(Join-Path $frameworkRoot 'System.dll')",
    "/reference:$(Join-Path $frameworkRoot 'System.Core.dll')",
    "/reference:$(Join-Path $frameworkRoot 'System.Drawing.dll')",
    "/reference:$(Join-Path $frameworkRoot 'System.Windows.Forms.dll')",
    "/reference:$(Join-Path $frameworkRoot 'System.Web.Extensions.dll')",
    "/reference:$(Join-Path $frameworkRoot 'System.Security.dll')",
    "/reference:$(Join-Path $frameworkRoot 'System.IO.Compression.dll')",
    "/reference:$(Join-Path $frameworkRoot 'System.IO.Compression.FileSystem.dll')",
    (Join-Path $projectRoot 'launcher\Program.cs'),
    (Join-Path $projectRoot 'launcher\AssemblyInfo.cs')
)
& $cscPath $mainArguments
if ($LASTEXITCODE -ne 0) {
    throw 'The main launcher did not compile.'
}

$settingsArguments = @(
    '/nologo',
    '/target:winexe',
    '/platform:anycpu',
    '/optimize+',
    '/codepage:65001',
    "/win32manifest:$appManifest",
    "/out:$settingsExe",
    "/reference:$(Join-Path $frameworkRoot 'System.dll')",
    "/reference:$(Join-Path $frameworkRoot 'System.Windows.Forms.dll')",
    (Join-Path $projectRoot 'launcher\SettingsLauncher.cs')
)
& $cscPath $settingsArguments
if ($LASTEXITCODE -ne 0) {
    throw 'The settings launcher did not compile.'
}

Copy-Item -LiteralPath (Join-Path $projectRoot 'README.md') -Destination $releaseStage
Copy-Item -LiteralPath (Join-Path $projectRoot '使用说明.md') -Destination $releaseStage
Copy-Item -LiteralPath (Join-Path $projectRoot 'CHANGELOG.md') -Destination $releaseStage

$releaseReadme = @(
    '学习通课程播放辅助 v1.12.9',
    '',
    '使用方法',
    '1. 双击“学习通启动器.exe”。',
    '2. 首次运行会打开设置窗口，填写账号、密码和课程播放页地址。',
    '3. 点击“保存”后浏览器会自动打开。',
    '4. 以后直接双击“学习通启动器.exe”即可。',
    '',
    '修改设置',
    '双击“学习通设置.exe”，修改后保存。',
    '如果学习通浏览器仍开着，请先关闭浏览器窗口。',
    '',
    '运行要求',
    '- Windows 10 或 Windows 11',
    '- Microsoft Edge 或 Google Chrome',
    '- 不需要单独安装 Node.js 或 PowerShell 脚本',
    '',
    '数据和日志',
    '%LOCALAPPDATA%\XuexitongPlayerV3',
    '',
    '安全说明',
    '密码由 Windows DPAPI 按当前 Windows 用户加密保存。',
    '本程序不会绕过验证码、短信验证、人脸识别或学校统一认证；',
    '遇到这些安全验证时，请在浏览器中手动完成。',
    '',
    '发布文件未进行商业代码签名。首次运行时 Windows 可能显示 SmartScreen',
    '提示；请仅在确认文件来源可信后运行。'
) -join [Environment]::NewLine
Set-Content -LiteralPath (Join-Path $releaseStage '发布说明.txt') `
    -Value $releaseReadme `
    -Encoding UTF8

Write-Host '[5/7] Running launcher self-test'
$selfTestRoot = Join-Path $buildRoot 'launcher-test'
Reset-Directory -Path $selfTestRoot -AllowedParent $buildRoot
$selfTestLog = Join-Path $selfTestRoot 'launcher.log'
$olderSelfTestRoot = $env:XUEXITONG_RUNTIME_DIR
try {
    $env:XUEXITONG_RUNTIME_DIR = $selfTestRoot
    $selfTestArguments = @('--runtime-dir', $selfTestRoot, '--self-test')
    $selfTest = Start-Process -FilePath $mainExe -ArgumentList $selfTestArguments -PassThru -Wait
    if ($selfTest.ExitCode -ne 0) {
        throw 'The compiled launcher self-test failed.'
    }

    if (-not (Test-Path -LiteralPath $selfTestLog)) {
        throw 'The launcher self-test did not create a log.'
    }
    $selfTestText = Get-Content -LiteralPath $selfTestLog -Raw -Encoding UTF8
    if (-not $selfTestText.Contains('Self-test passed')) {
        throw 'The launcher self-test did not report success.'
    }
}
finally {
    $env:XUEXITONG_RUNTIME_DIR = $olderSelfTestRoot
}

if (-not $SkipSmokeTest) {
    Write-Host '[6/7] Running headless browser smoke test'
    $extractedRuntime = Get-ChildItem -LiteralPath $selfTestRoot `
        -Directory `
        -Filter 'runtime-1.12.9' |
        Select-Object -First 1 -ExpandProperty FullName
    if (-not $extractedRuntime) {
        throw 'The extracted launcher runtime was not found.'
    }

    $productRuntimeRoot = Join-Path $env:LOCALAPPDATA 'XuexitongPlayerV3'
    if (-not (Test-Path -LiteralPath $productRuntimeRoot)) {
        New-Item -ItemType Directory -Path $productRuntimeRoot -Force | Out-Null
    }
    $smokeRuntime = Join-Path $productRuntimeRoot 'build-smoke-runtime'
    $smokeRoot = Join-Path $productRuntimeRoot 'build-smoke-data'
    Reset-Directory -Path $smokeRuntime -AllowedParent $productRuntimeRoot
    Reset-Directory -Path $smokeRoot -AllowedParent $productRuntimeRoot
    Copy-Item -Path (Join-Path $extractedRuntime '*') -Destination $smokeRuntime -Recurse

    $edgePath = Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'
    if (-not (Test-Path -LiteralPath $edgePath)) {
        $edgePath = Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'
    }
    if (-not (Test-Path -LiteralPath $edgePath)) {
        throw 'Microsoft Edge was not found for the browser smoke test.'
    }

    $oldBrowserPath = $env:XUEXITONG_BROWSER_PATH
    $oldProfileDir = $env:XUEXITONG_PROFILE_DIR
    $oldStartUrl = $env:XUEXITONG_START_URL
    $oldScriptPath = $env:XUEXITONG_SCRIPT_PATH
    $oldLogPath = $env:XUEXITONG_LOG_PATH
    $oldPidPath = $env:XUEXITONG_PID_PATH
    $oldHeadless = $env:XUEXITONG_HEADLESS
    $oldSmokeMs = $env:XUEXITONG_SMOKE_MS
    $oldSilent = $env:XUEXITONG_SILENT

    try {
        $env:XUEXITONG_BROWSER_PATH = $edgePath
        $env:XUEXITONG_PROFILE_DIR = Join-Path $smokeRoot 'profile'
        $env:XUEXITONG_START_URL = 'data:text/html,<title>Smoke Test</title><h1>OK</h1>'
        $env:XUEXITONG_SCRIPT_PATH = Join-Path $smokeRuntime 'v3_optimized.js'
        $env:XUEXITONG_LOG_PATH = Join-Path $smokeRoot 'smoke.log'
        $env:XUEXITONG_PID_PATH = Join-Path $smokeRoot 'smoke.pid'
        $env:XUEXITONG_HEADLESS = '1'
        $env:XUEXITONG_SMOKE_MS = '2500'
        $env:XUEXITONG_SILENT = '1'

        & (Join-Path $smokeRuntime 'node.exe') (Join-Path $smokeRuntime 'browser-runner.js')
        if ($LASTEXITCODE -ne 0) {
            throw 'The headless browser smoke test failed.'
        }

        $smokeLog = Get-Content -LiteralPath $env:XUEXITONG_LOG_PATH -Raw -Encoding UTF8
        if (-not $smokeLog.Contains('Initial page loaded')) {
            throw 'The smoke test did not confirm that the browser page loaded.'
        }
    }
    finally {
        $env:XUEXITONG_BROWSER_PATH = $oldBrowserPath
        $env:XUEXITONG_PROFILE_DIR = $oldProfileDir
        $env:XUEXITONG_START_URL = $oldStartUrl
        $env:XUEXITONG_SCRIPT_PATH = $oldScriptPath
        $env:XUEXITONG_LOG_PATH = $oldLogPath
        $env:XUEXITONG_PID_PATH = $oldPidPath
        $env:XUEXITONG_HEADLESS = $oldHeadless
        $env:XUEXITONG_SMOKE_MS = $oldSmokeMs
        $env:XUEXITONG_SILENT = $oldSilent
    }
}
else {
    Write-Host '[6/7] Browser smoke test skipped'
}

Write-Host '[7/7] Creating release archive'
if (Test-Path -LiteralPath $releaseZip) {
    Remove-Item -LiteralPath $releaseZip -Force
}
Compress-Archive -Path (Join-Path $releaseStage '*') -DestinationPath $releaseZip -CompressionLevel Optimal

$mainExeInfo = Get-Item -LiteralPath $mainExe
$archiveInfo = Get-Item -LiteralPath $releaseZip
$hashAlgorithm = [Security.Cryptography.SHA256]::Create()
$hashStream = [IO.File]::OpenRead($mainExe)
try {
    $hashBytes = $hashAlgorithm.ComputeHash($hashStream)
}
finally {
    $hashStream.Dispose()
    $hashAlgorithm.Dispose()
}
$mainHash = ([BitConverter]::ToString($hashBytes)).Replace('-', '')

Write-Host ''
Write-Host 'Release build completed.'
Write-Host "EXE:    $mainExe"
Write-Host "ZIP:    $releaseZip"
Write-Host ('EXE size: {0:N1} MB' -f ($mainExeInfo.Length / 1MB))
Write-Host ('ZIP size: {0:N1} MB' -f ($archiveInfo.Length / 1MB))
Write-Host "SHA256: $mainHash"
