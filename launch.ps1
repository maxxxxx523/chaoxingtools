param(
    [switch]$Configure
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$runtimeDir = Join-Path $env:LOCALAPPDATA 'XuexitongPlayerV3'
$configPath = Join-Path $runtimeDir 'config.json'
$profileDir = Join-Path $runtimeDir 'EdgeProfile'
$logPath = Join-Path $runtimeDir 'launcher.log'
$runnerPidPath = Join-Path $runtimeDir 'runner.pid'
$loginUrl = 'https://passport2.chaoxing.com/login?fid=&refer=https%3A%2F%2Fi.chaoxing.com'

function Initialize-RuntimeDirectory {
    if (-not (Test-Path -LiteralPath $runtimeDir)) {
        New-Item -ItemType Directory -Path $runtimeDir -Force | Out-Null
    }
}

function Write-LauncherLog {
    param([string]$Message)

    Initialize-RuntimeDirectory
    $line = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8
}

function New-DefaultConfig {
    return [pscustomobject]@{
        version = 1
        account = ''
        courseUrl = ''
        passwordEncrypted = ''
        updatedAt = ''
    }
}

function Read-Config {
    if (-not (Test-Path -LiteralPath $configPath)) {
        return New-DefaultConfig
    }

    $config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($name in @('account', 'courseUrl', 'passwordEncrypted', 'updatedAt')) {
        if ($null -eq $config.PSObject.Properties[$name]) {
            $config | Add-Member -NotePropertyName $name -NotePropertyValue '' -Force
        }
    }
    return $config
}

function Decrypt-Password {
    param([string]$Encrypted)

    if ([string]::IsNullOrWhiteSpace($Encrypted)) {
        return ''
    }

    $bstr = [IntPtr]::Zero
    try {
        $secure = ConvertTo-SecureString -String $Encrypted
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    }
    catch {
        Write-LauncherLog "Saved password could not be decrypted. Re-enter it in Settings."
        return ''
    }
    finally {
        if ($bstr -ne [IntPtr]::Zero) {
            [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
        }
    }
}

function Save-Config {
    param([pscustomobject]$Config)

    Initialize-RuntimeDirectory
    $Config.updatedAt = (Get-Date).ToString('o')
    $Config | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $configPath -Encoding UTF8
}

function Show-SetupWindow {
    param([pscustomobject]$Config)

    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Xuexitong automatic launcher'
    $form.StartPosition = 'CenterScreen'
    $form.ClientSize = New-Object System.Drawing.Size(610, 360)
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 10)

    $intro = New-Object System.Windows.Forms.Label
    $intro.Text = 'Enter the account and the course playback URL. These settings are used only on this computer.'
    $intro.Location = New-Object System.Drawing.Point(22, 18)
    $intro.Size = New-Object System.Drawing.Size(565, 44)
    $form.Controls.Add($intro)

    $accountLabel = New-Object System.Windows.Forms.Label
    $accountLabel.Text = 'Account'
    $accountLabel.Location = New-Object System.Drawing.Point(22, 80)
    $accountLabel.Size = New-Object System.Drawing.Size(86, 25)
    $form.Controls.Add($accountLabel)

    $accountBox = New-Object System.Windows.Forms.TextBox
    $accountBox.Location = New-Object System.Drawing.Point(116, 76)
    $accountBox.Size = New-Object System.Drawing.Size(470, 28)
    $accountBox.Text = [string]$Config.account
    $form.Controls.Add($accountBox)

    $passwordLabel = New-Object System.Windows.Forms.Label
    $passwordLabel.Text = 'Password'
    $passwordLabel.Location = New-Object System.Drawing.Point(22, 126)
    $passwordLabel.Size = New-Object System.Drawing.Size(86, 25)
    $form.Controls.Add($passwordLabel)

    $passwordBox = New-Object System.Windows.Forms.TextBox
    $passwordBox.Location = New-Object System.Drawing.Point(116, 122)
    $passwordBox.Size = New-Object System.Drawing.Size(470, 28)
    $passwordBox.UseSystemPasswordChar = $true
    $passwordBox.Text = Decrypt-Password ([string]$Config.passwordEncrypted)
    $form.Controls.Add($passwordBox)

    $passwordHint = New-Object System.Windows.Forms.Label
    $passwordHint.Text = 'The password is encrypted with Windows Data Protection for the current user.'
    $passwordHint.Location = New-Object System.Drawing.Point(116, 154)
    $passwordHint.Size = New-Object System.Drawing.Size(470, 23)
    $passwordHint.ForeColor = [System.Drawing.Color]::DimGray
    $form.Controls.Add($passwordHint)

    $courseLabel = New-Object System.Windows.Forms.Label
    $courseLabel.Text = 'Course URL'
    $courseLabel.Location = New-Object System.Drawing.Point(22, 194)
    $courseLabel.Size = New-Object System.Drawing.Size(86, 25)
    $form.Controls.Add($courseLabel)

    $courseBox = New-Object System.Windows.Forms.TextBox
    $courseBox.Location = New-Object System.Drawing.Point(116, 190)
    $courseBox.Size = New-Object System.Drawing.Size(470, 28)
    $courseBox.Text = [string]$Config.courseUrl
    $form.Controls.Add($courseBox)

    $courseHint = New-Object System.Windows.Forms.Label
    $courseHint.Text = 'Open the course in a browser and copy its address. You can leave this blank and choose a course after login.'
    $courseHint.Location = New-Object System.Drawing.Point(116, 222)
    $courseHint.Size = New-Object System.Drawing.Size(470, 42)
    $courseHint.ForeColor = [System.Drawing.Color]::DimGray
    $form.Controls.Add($courseHint)

    $launchCheck = New-Object System.Windows.Forms.CheckBox
    $launchCheck.Text = 'Launch automatically after saving'
    $launchCheck.Location = New-Object System.Drawing.Point(116, 273)
    $launchCheck.Size = New-Object System.Drawing.Size(270, 27)
    $launchCheck.Checked = -not $Configure
    $form.Controls.Add($launchCheck)

    $saveButton = New-Object System.Windows.Forms.Button
    $saveButton.Text = 'Save'
    $saveButton.Location = New-Object System.Drawing.Point(380, 315)
    $saveButton.Size = New-Object System.Drawing.Size(96, 32)
    $saveButton.DialogResult = [System.Windows.Forms.DialogResult]::None
    $form.Controls.Add($saveButton)

    $cancelButton = New-Object System.Windows.Forms.Button
    $cancelButton.Text = 'Cancel'
    $cancelButton.Location = New-Object System.Drawing.Point(490, 315)
    $cancelButton.Size = New-Object System.Drawing.Size(96, 32)
    $cancelButton.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.Controls.Add($cancelButton)
    $form.CancelButton = $cancelButton

    $saveButton.Add_Click({
        $courseUrl = $courseBox.Text.Trim()
        if (-not [string]::IsNullOrWhiteSpace($courseUrl)) {
            $uri = $null
            if (-not [Uri]::TryCreate($courseUrl, [UriKind]::Absolute, [ref]$uri) -or
                $uri.Scheme -notin @('http', 'https')) {
                [System.Windows.Forms.MessageBox]::Show(
                    'Course URL must begin with http:// or https://.',
                    'Invalid course URL',
                    [System.Windows.Forms.MessageBoxButtons]::OK,
                    [System.Windows.Forms.MessageBoxIcon]::Warning
                ) | Out-Null
                return
            }
        }

        $encrypted = ''
        if (-not [string]::IsNullOrEmpty($passwordBox.Text)) {
            $encrypted = ConvertTo-SecureString -String $passwordBox.Text -AsPlainText -Force |
                ConvertFrom-SecureString
        }

        $script:setupResult = [pscustomobject]@{
            Config = [pscustomobject]@{
                version = 1
                account = $accountBox.Text.Trim()
                courseUrl = $courseUrl
                passwordEncrypted = [string]$encrypted
                updatedAt = ''
            }
            Launch = [bool]$launchCheck.Checked
        }
        $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
        $form.Close()
    })

    $script:setupResult = $null
    $dialogResult = $form.ShowDialog()
    $form.Dispose()

    if ($dialogResult -ne [System.Windows.Forms.DialogResult]::OK) {
        return $null
    }
    return $script:setupResult
}

function Find-Browser {
    $candidates = @(
        $env:XUEXITONG_BROWSER_PATH,
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'),
        (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe')
    )

    foreach ($candidate in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate)) {
            return $candidate
        }
    }
    throw 'Microsoft Edge or Google Chrome was not found.'
}

function Find-Node {
    $candidates = @(
        (Join-Path $env:ProgramFiles 'nodejs\node.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\nodejs\node.exe')
    )

    $nodeCommand = Get-Command node.exe -ErrorAction SilentlyContinue
    if ($nodeCommand) {
        $candidates += $nodeCommand.Source
    }

    foreach ($candidate in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate)) {
            return $candidate
        }
    }
    throw 'Node.js was not found. Install Node.js or set its standard installation path.'
}

function Start-AutomationRunner {
    param(
        [string]$BrowserPath,
        [string]$NodePath,
        [string]$Account,
        [string]$Password,
        [string]$CourseUrl,
        [string]$StartUrl
    )

    if (Test-Path -LiteralPath $runnerPidPath) {
        try {
            $oldPid = [int](Get-Content -LiteralPath $runnerPidPath -Raw).Trim()
            $oldProcess = Get-Process -Id $oldPid -ErrorAction SilentlyContinue
            $oldProcessPath = ''
            if ($oldProcess) {
                try {
                    $oldProcessPath = $oldProcess.Path
                }
                catch {
                    $oldProcessPath = ''
                }
            }
            if ($oldProcess -and
                $oldProcess.ProcessName -eq 'node' -and
                ([string]::IsNullOrWhiteSpace($oldProcessPath) -or
                    $oldProcessPath -eq $NodePath)) {
                Write-LauncherLog 'The launcher is already running; reopening is not needed.'
                return
            }
        }
        catch {
            Write-LauncherLog 'A stale runner PID file was found; starting a new runner.'
        }
    }

    $runnerPath = Join-Path $scriptRoot 'browser-runner.js'
    if (-not (Test-Path -LiteralPath $runnerPath)) {
        throw "Automation runner was not found: $runnerPath"
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $NodePath
    $psi.Arguments = '"' + $runnerPath.Replace('"', '\"') + '"'
    $psi.WorkingDirectory = $scriptRoot
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden

    $psi.EnvironmentVariables['XUEXITONG_BROWSER_PATH'] = $BrowserPath
    $psi.EnvironmentVariables['XUEXITONG_PROFILE_DIR'] = $profileDir
    $psi.EnvironmentVariables['XUEXITONG_LOGIN_URL'] = $loginUrl
    $psi.EnvironmentVariables['XUEXITONG_COURSE_URL'] = $CourseUrl
    $psi.EnvironmentVariables['XUEXITONG_START_URL'] = $StartUrl
    $psi.EnvironmentVariables['XUEXITONG_ACCOUNT'] = $Account
    $psi.EnvironmentVariables['XUEXITONG_PASSWORD'] = $Password
    $psi.EnvironmentVariables['XUEXITONG_SCRIPT_PATH'] = (Join-Path $scriptRoot 'v3_optimized.js')
    $psi.EnvironmentVariables['XUEXITONG_LOG_PATH'] = $logPath
    $psi.EnvironmentVariables['XUEXITONG_PID_PATH'] = $runnerPidPath

    $process = [System.Diagnostics.Process]::Start($psi)
    if (-not $process) {
        throw 'The browser automation process could not be started.'
    }
}

try {
    Initialize-RuntimeDirectory

    $config = Read-Config
    $needsSetup = $Configure -or -not (Test-Path -LiteralPath $configPath)
    $shouldLaunch = -not $Configure

    if ($needsSetup) {
        $setup = Show-SetupWindow -Config $config
        if (-not $setup) {
            Write-LauncherLog 'Setup was cancelled.'
            exit 0
        }
        $config = $setup.Config
        $shouldLaunch = [bool]$setup.Launch
        Save-Config -Config $config
        Write-LauncherLog 'Account settings were saved.'
    }

    if ($Configure -and -not $shouldLaunch) {
        exit 0
    }

    $browserPath = Find-Browser
    $nodePath = Find-Node
    $password = Decrypt-Password ([string]$config.passwordEncrypted)
    $courseUrl = [string]$config.courseUrl
    $startUrl = if ([string]::IsNullOrWhiteSpace($courseUrl)) { $loginUrl } else { $courseUrl }

    Initialize-RuntimeDirectory
    if (-not (Test-Path -LiteralPath $profileDir)) {
        New-Item -ItemType Directory -Path $profileDir -Force | Out-Null
    }

    Write-LauncherLog "Starting browser: $startUrl"

    $playwrightPath = Join-Path $scriptRoot 'node_modules\playwright-core\package.json'
    if (-not (Test-Path -LiteralPath $playwrightPath)) {
        throw 'The browser automation component is missing. Keep the node_modules folder beside the launcher files.'
    }

    Start-AutomationRunner -BrowserPath $browserPath `
        -NodePath $nodePath `
        -Account ([string]$config.account) `
        -Password $password `
        -CourseUrl $courseUrl `
        -StartUrl $startUrl

    Write-LauncherLog 'Browser automation started.'
    exit 0
}
catch {
    Write-LauncherLog "Launch failed: $($_.Exception.Message)"
    Write-Host ''
    Write-Host 'Xuexitong launcher failed:' -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    Write-Host "Log: $logPath"
    exit 1
}

