using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace XuexitongLauncher
{
    internal static class Program
    {
        private const string LoginUrl =
            "https://passport2.chaoxing.com/login?fid=&refer=https%3A%2F%2Fi.chaoxing.com";

        private static string runtimeRoot;
        private static string configPath;
        private static string profileDir;
        private static string logPath;
        private static string runnerPidPath;

        [STAThread]
        private static int Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            try
            {
                InitializePaths(GetArgumentValue(args, "--runtime-dir"));
                EnsureRuntimeDirectory();

                if (HasArgument(args, "--self-test"))
                {
                    return RunSelfTest();
                }

                if (HasArgument(args, "--version"))
                {
                    MessageBox.Show(
                        "学习通启动器 " + GetVersion(),
                        "版本信息",
                        MessageBoxButtons.OK,
                        MessageBoxIcon.Information);
                    return 0;
                }

                bool configure = HasArgument(args, "--configure");
                bool configExists = File.Exists(configPath);
                Config config = ReadConfig();

                if (!configExists || configure)
                {
                    SetupResult setup = ShowSetupWindow(config, !configure);
                    if (setup == null)
                    {
                        WriteLauncherLog("Settings were cancelled.");
                        return 0;
                    }

                    config = setup.Config;
                    SaveConfig(config);
                    WriteLauncherLog("Account settings were saved.");

                    if (!setup.Launch)
                    {
                        return 0;
                    }
                }

                string runnerRoot = EnsureEmbeddedRuntime();
                string nodePath = Path.Combine(runnerRoot, "node.exe");
                string runnerPath = Path.Combine(runnerRoot, "browser-runner.js");
                string scriptPath = Path.Combine(runnerRoot, "v3_optimized.js");

                if (!File.Exists(nodePath) || !File.Exists(runnerPath) || !File.Exists(scriptPath))
                {
                    throw new InvalidOperationException("The embedded browser runtime is incomplete.");
                }

                if (IsRunnerAlreadyActive(nodePath))
                {
                    WriteLauncherLog("The browser automation process is already running.");
                    return 0;
                }

                string browserPath = FindBrowser();
                string password = DecryptPassword(config.passwordEncrypted);
                string courseUrl = (config.courseUrl ?? string.Empty).Trim();
                string startUrl = string.IsNullOrWhiteSpace(courseUrl) ? LoginUrl : courseUrl;

                if (!Directory.Exists(profileDir))
                {
                    Directory.CreateDirectory(profileDir);
                }

                WriteLauncherLog("Starting browser: " + startUrl);
                StartAutomationRunner(
                    browserPath,
                    nodePath,
                    runnerPath,
                    scriptPath,
                    config.account ?? string.Empty,
                    password,
                    courseUrl,
                    startUrl);
                WriteLauncherLog("Browser automation started.");
                return 0;
            }
            catch (Exception error)
            {
                TryLogFailure(error);
                MessageBox.Show(
                    "学习通启动器运行失败：\r\n\r\n" + error.Message +
                    "\r\n\r\n日志位置：\r\n" + (logPath ?? "%LOCALAPPDATA%\\XuexitongPlayerV3\\launcher.log"),
                    "学习通启动器",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Error);
                return 1;
            }
        }

        private static void InitializePaths(string overrideRoot)
        {
            if (string.IsNullOrWhiteSpace(overrideRoot))
            {
                overrideRoot = Environment.GetEnvironmentVariable("XUEXITONG_RUNTIME_DIR");
            }
            runtimeRoot = string.IsNullOrWhiteSpace(overrideRoot)
                ? Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                    "XuexitongPlayerV3")
                : Path.GetFullPath(overrideRoot);
            configPath = Path.Combine(runtimeRoot, "config.json");
            profileDir = Path.Combine(runtimeRoot, "EdgeProfile");
            logPath = Path.Combine(runtimeRoot, "launcher.log");
            runnerPidPath = Path.Combine(runtimeRoot, "runner.pid");
        }

        private static void EnsureRuntimeDirectory()
        {
            if (!Directory.Exists(runtimeRoot))
            {
                Directory.CreateDirectory(runtimeRoot);
            }
        }

        private static string GetVersion()
        {
            Version version = Assembly.GetExecutingAssembly().GetName().Version;
            return version == null
                ? "1.0.0"
                : version.ToString(3);
        }

        private static bool HasArgument(string[] args, string expected)
        {
            foreach (string argument in args)
            {
                if (string.Equals(argument, expected, StringComparison.OrdinalIgnoreCase))
                {
                    return true;
                }
            }

            return false;
        }

        private static string GetArgumentValue(string[] args, string expected)
        {
            for (int index = 0; index < args.Length - 1; index++)
            {
                if (string.Equals(args[index], expected, StringComparison.OrdinalIgnoreCase))
                {
                    return args[index + 1];
                }
            }

            return string.Empty;
        }

        private static void WriteLauncherLog(string message)
        {
            try
            {
                EnsureRuntimeDirectory();
                string line = string.Format(
                    CultureInfo.InvariantCulture,
                    "[{0:yyyy-MM-dd HH:mm:ss}] {1}\r\n",
                    DateTime.Now,
                    message);
                File.AppendAllText(logPath, line, new UTF8Encoding(false));
            }
            catch
            {
                // Logging must never prevent the launcher from starting.
            }
        }

        private static void TryLogFailure(Exception error)
        {
            try
            {
                WriteLauncherLog("Launch failed: " + error);
            }
            catch
            {
                // Ignore logging failures in the error path.
            }
        }

        private static Config ReadConfig()
        {
            Config config = new Config();
            if (!File.Exists(configPath))
            {
                return config;
            }

            try
            {
                string json = File.ReadAllText(configPath, Encoding.UTF8);
                JavaScriptSerializer serializer = new JavaScriptSerializer();
                Config saved = serializer.Deserialize<Config>(json);
                if (saved != null)
                {
                    config = saved;
                }
            }
            catch (Exception error)
            {
                WriteLauncherLog("The existing configuration could not be read: " + error.Message);
            }

            config.account = config.account ?? string.Empty;
            config.courseUrl = config.courseUrl ?? string.Empty;
            config.passwordEncrypted = config.passwordEncrypted ?? string.Empty;
            config.updatedAt = config.updatedAt ?? string.Empty;
            if (config.version <= 0)
            {
                config.version = 1;
            }
            return config;
        }

        private static void SaveConfig(Config config)
        {
            EnsureRuntimeDirectory();
            config.version = 1;
            config.updatedAt = DateTime.Now.ToString("o", CultureInfo.InvariantCulture);

            JavaScriptSerializer serializer = new JavaScriptSerializer();
            string json = serializer.Serialize(config);
            string temporaryPath = configPath + ".tmp";
            File.WriteAllText(temporaryPath, json, new UTF8Encoding(false));

            if (File.Exists(configPath))
            {
                string backupPath = configPath + ".bak";
                try
                {
                    File.Replace(temporaryPath, configPath, backupPath, true);
                }
                catch (PlatformNotSupportedException)
                {
                    File.Delete(configPath);
                    File.Move(temporaryPath, configPath);
                }
                catch (IOException)
                {
                    File.Delete(configPath);
                    File.Move(temporaryPath, configPath);
                }
            }
            else
            {
                File.Move(temporaryPath, configPath);
            }
        }

        private static string EncryptPassword(string password)
        {
            if (string.IsNullOrEmpty(password))
            {
                return string.Empty;
            }

            byte[] clearBytes = Encoding.Unicode.GetBytes(password);
            byte[] protectedBytes = ProtectedData.Protect(
                clearBytes,
                null,
                DataProtectionScope.CurrentUser);
            return ToHex(protectedBytes);
        }

        private static string DecryptPassword(string encrypted)
        {
            if (string.IsNullOrWhiteSpace(encrypted))
            {
                return string.Empty;
            }

            try
            {
                byte[] encryptedBytes = FromHex(encrypted);
                byte[] clearBytes = ProtectedData.Unprotect(
                    encryptedBytes,
                    null,
                    DataProtectionScope.CurrentUser);
                return Encoding.Unicode.GetString(clearBytes);
            }
            catch (FormatException)
            {
                WriteLauncherLog("Saved password is not in the expected Windows DPAPI format.");
                return string.Empty;
            }
            catch (CryptographicException)
            {
                WriteLauncherLog("Saved password could not be decrypted for this Windows user.");
                return string.Empty;
            }
        }

        private static string ToHex(byte[] bytes)
        {
            StringBuilder builder = new StringBuilder(bytes.Length * 2);
            foreach (byte value in bytes)
            {
                builder.Append(value.ToString("X2", CultureInfo.InvariantCulture));
            }

            return builder.ToString();
        }

        private static byte[] FromHex(string value)
        {
            string normalized = value.Trim();
            if ((normalized.Length % 2) != 0)
            {
                throw new FormatException("Invalid hexadecimal string length.");
            }

            byte[] bytes = new byte[normalized.Length / 2];
            for (int index = 0; index < normalized.Length; index += 2)
            {
                bytes[index / 2] = byte.Parse(
                    normalized.Substring(index, 2),
                    NumberStyles.HexNumber,
                    CultureInfo.InvariantCulture);
            }

            return bytes;
        }

        private static SetupResult ShowSetupWindow(Config config, bool firstRun)
        {
            using (SetupForm form = new SetupForm(config, firstRun, runtimeRoot))
            {
                if (form.ShowDialog() != DialogResult.OK)
                {
                    return null;
                }

                return form.Result;
            }
        }

        private static string EnsureEmbeddedRuntime()
        {
            string version = GetVersion();
            string runtimeDir = Path.Combine(runtimeRoot, "runtime-" + version);
            string markerPath = Path.Combine(runtimeDir, ".ready");

            if (File.Exists(markerPath) &&
                File.Exists(Path.Combine(runtimeDir, "node.exe")) &&
                File.Exists(Path.Combine(runtimeDir, "browser-runner.js")) &&
                File.Exists(Path.Combine(runtimeDir, "v3_optimized.js")))
            {
                return runtimeDir;
            }

            WriteLauncherLog("Extracting embedded browser runtime " + version + ".");
            string temporaryDir = runtimeDir + ".extracting-" + Guid.NewGuid().ToString("N");
            if (Directory.Exists(temporaryDir))
            {
                Directory.Delete(temporaryDir, true);
            }

            Directory.CreateDirectory(temporaryDir);
            try
            {
                Assembly assembly = Assembly.GetExecutingAssembly();
                using (Stream stream = assembly.GetManifestResourceStream("XuexitongRuntime.zip"))
                {
                    if (stream == null)
                    {
                        throw new InvalidOperationException(
                            "The embedded browser runtime resource is missing.");
                    }

                    string archivePath = Path.Combine(temporaryDir, "runtime.zip");
                    using (FileStream output = new FileStream(
                        archivePath,
                        FileMode.CreateNew,
                        FileAccess.Write,
                        FileShare.None))
                    {
                        stream.CopyTo(output);
                    }

                    ZipFile.ExtractToDirectory(archivePath, temporaryDir);
                    File.Delete(archivePath);
                }

                File.WriteAllText(
                    Path.Combine(temporaryDir, ".ready"),
                    GetVersion(),
                    new UTF8Encoding(false));

                if (Directory.Exists(runtimeDir))
                {
                    Directory.Delete(runtimeDir, true);
                }

                Directory.Move(temporaryDir, runtimeDir);
            }
            catch
            {
                try
                {
                    if (Directory.Exists(temporaryDir))
                    {
                        Directory.Delete(temporaryDir, true);
                    }
                }
                catch
                {
                    // Preserve the extraction error.
                }

                throw;
            }

            return runtimeDir;
        }

        private static string FindBrowser()
        {
            List<string> candidates = new List<string>();
            string overridePath = Environment.GetEnvironmentVariable("XUEXITONG_BROWSER_PATH");
            if (!string.IsNullOrWhiteSpace(overridePath))
            {
                candidates.Add(overridePath);
            }

            string programFiles = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
            string programFilesX86 = Environment.GetFolderPath(
                Environment.SpecialFolder.ProgramFilesX86);
            string localAppData = Environment.GetFolderPath(
                Environment.SpecialFolder.LocalApplicationData);

            candidates.Add(Path.Combine(
                programFilesX86,
                "Microsoft",
                "Edge",
                "Application",
                "msedge.exe"));
            candidates.Add(Path.Combine(
                programFiles,
                "Microsoft",
                "Edge",
                "Application",
                "msedge.exe"));
            candidates.Add(Path.Combine(
                localAppData,
                "Microsoft",
                "Edge",
                "Application",
                "msedge.exe"));
            candidates.Add(Path.Combine(
                programFilesX86,
                "Google",
                "Chrome",
                "Application",
                "chrome.exe"));
            candidates.Add(Path.Combine(
                programFiles,
                "Google",
                "Chrome",
                "Application",
                "chrome.exe"));
            candidates.Add(Path.Combine(
                localAppData,
                "Google",
                "Chrome",
                "Application",
                "chrome.exe"));

            foreach (string candidate in candidates)
            {
                if (!string.IsNullOrWhiteSpace(candidate) && File.Exists(candidate))
                {
                    return candidate;
                }
            }

            throw new FileNotFoundException(
                "未找到 Microsoft Edge 或 Google Chrome。请先安装浏览器，或设置 XUEXITONG_BROWSER_PATH 指向浏览器程序。");
        }

        private static bool IsRunnerAlreadyActive(string nodePath)
        {
            if (!File.Exists(runnerPidPath))
            {
                return false;
            }

            try
            {
                int pid = int.Parse(
                    File.ReadAllText(runnerPidPath, Encoding.UTF8).Trim(),
                    CultureInfo.InvariantCulture);
                Process process = Process.GetProcessById(pid);
                if (process == null || process.HasExited)
                {
                    return false;
                }

                if (!string.Equals(process.ProcessName, "node", StringComparison.OrdinalIgnoreCase))
                {
                    return false;
                }

                string processPath = string.Empty;
                try
                {
                    processPath = process.MainModule == null ? string.Empty : process.MainModule.FileName;
                }
                catch
                {
                    processPath = string.Empty;
                }

                return string.IsNullOrWhiteSpace(processPath) ||
                    string.Equals(processPath, nodePath, StringComparison.OrdinalIgnoreCase);
            }
            catch
            {
                return false;
            }
        }

        private static void StartAutomationRunner(
            string browserPath,
            string nodePath,
            string runnerPath,
            string scriptPath,
            string account,
            string password,
            string courseUrl,
            string startUrl)
        {
            ProcessStartInfo startInfo = new ProcessStartInfo();
            startInfo.FileName = nodePath;
            startInfo.Arguments = QuoteArgument(runnerPath);
            startInfo.WorkingDirectory = Path.GetDirectoryName(runnerPath);
            startInfo.UseShellExecute = false;
            startInfo.CreateNoWindow = true;
            startInfo.WindowStyle = ProcessWindowStyle.Hidden;
            startInfo.EnvironmentVariables["XUEXITONG_BROWSER_PATH"] = browserPath;
            startInfo.EnvironmentVariables["XUEXITONG_PROFILE_DIR"] = profileDir;
            startInfo.EnvironmentVariables["XUEXITONG_LOGIN_URL"] = LoginUrl;
            startInfo.EnvironmentVariables["XUEXITONG_COURSE_URL"] = courseUrl;
            startInfo.EnvironmentVariables["XUEXITONG_START_URL"] = startUrl;
            startInfo.EnvironmentVariables["XUEXITONG_ACCOUNT"] = account;
            startInfo.EnvironmentVariables["XUEXITONG_PASSWORD"] = password;
            startInfo.EnvironmentVariables["XUEXITONG_SCRIPT_PATH"] = scriptPath;
            startInfo.EnvironmentVariables["XUEXITONG_LOG_PATH"] = logPath;
            startInfo.EnvironmentVariables["XUEXITONG_PID_PATH"] = runnerPidPath;

            Process process = Process.Start(startInfo);
            if (process == null)
            {
                throw new InvalidOperationException("浏览器自动化进程无法启动。");
            }

            process.Dispose();
        }

        private static string QuoteArgument(string value)
        {
            return "\"" + value.Replace("\"", "\\\"") + "\"";
        }

        private static int RunSelfTest()
        {
            try
            {
                string runtimeDir = EnsureEmbeddedRuntime();
                string nodePath = Path.Combine(runtimeDir, "node.exe");
                string runnerPath = Path.Combine(runtimeDir, "browser-runner.js");
                string scriptPath = Path.Combine(runtimeDir, "v3_optimized.js");
                string playwrightPath = Path.Combine(
                    runtimeDir,
                    "node_modules",
                    "playwright-core",
                    "package.json");

                RequireFile(nodePath);
                RequireFile(runnerPath);
                RequireFile(scriptPath);
                RequireFile(playwrightPath);
                VerifyDpiAwareness();
                using (SetupForm dpiProbe = new SetupForm(new Config(), true, runtimeRoot))
                {
                    IntPtr unusedHandle = dpiProbe.Handle;
                    int actualDpi = GetWindowDpi(dpiProbe.Handle);
                    int expectedWidth = (int)Math.Ceiling(
                        610F * actualDpi / 96F);
                    if (dpiProbe.ClientSize.Width < expectedWidth - 16)
                    {
                        throw new InvalidOperationException(
                            "The settings form did not scale correctly for the current DPI.");
                    }
                    WriteLauncherLog(string.Format(
                        CultureInfo.InvariantCulture,
                        "DPI self-test passed: {0} DPI, client area {1}x{2}.",
                        actualDpi,
                        dpiProbe.ClientSize.Width,
                        dpiProbe.ClientSize.Height));
                }
                RunNodeCheck(nodePath, runnerPath, runtimeDir);
                RunNodeCheck(nodePath, scriptPath, runtimeDir);
                string cryptoProbe = "Xuexitong launcher self-test " + Guid.NewGuid().ToString("N");
                if (!string.Equals(
                    DecryptPassword(EncryptPassword(cryptoProbe)),
                    cryptoProbe,
                    StringComparison.Ordinal))
                {
                    throw new CryptographicException(
                        "Windows DPAPI password round-trip test failed.");
                }
                FindBrowser();
                WriteLauncherLog("Self-test passed. Version " + GetVersion() + ".");
                return 0;
            }
            catch (Exception error)
            {
                WriteLauncherLog("Self-test failed: " + error);
                WriteBootstrapLog("Self-test failed: " + error);
                return 1;
            }
        }

        private static void WriteBootstrapLog(string message)
        {
            try
            {
                string path = Path.Combine(Path.GetTempPath(), "XuexitongLauncher-bootstrap.log");
                File.AppendAllText(
                    path,
                    string.Format(
                        CultureInfo.InvariantCulture,
                        "[{0:yyyy-MM-dd HH:mm:ss}] {1}\r\n",
                        DateTime.Now,
                        message),
                    new UTF8Encoding(false));
            }
            catch
            {
                // Bootstrap diagnostics are best-effort only.
            }
        }

        private static void VerifyDpiAwareness()
        {
            int awareness;
            int result = GetProcessDpiAwareness(IntPtr.Zero, out awareness);
            if (result != 0 || awareness < 2)
            {
                throw new InvalidOperationException(
                    "The launcher did not start in per-monitor DPI-aware mode.");
            }
        }

        [DllImport("shcore.dll")]
        private static extern int GetProcessDpiAwareness(
            IntPtr processHandle,
            out int awareness);

        [DllImport("user32.dll")]
        private static extern uint GetDpiForWindow(IntPtr windowHandle);

        private static int GetWindowDpi(IntPtr windowHandle)
        {
            uint dpi = GetDpiForWindow(windowHandle);
            return dpi > 0 ? (int)dpi : 96;
        }

        private static void RequireFile(string filePath)
        {
            if (!File.Exists(filePath))
            {
                throw new FileNotFoundException("Self-test dependency is missing.", filePath);
            }
        }

        private static void RunNodeCheck(string nodePath, string targetPath, string workingDirectory)
        {
            ProcessStartInfo startInfo = new ProcessStartInfo();
            startInfo.FileName = nodePath;
            startInfo.Arguments = "--check " + QuoteArgument(targetPath);
            startInfo.WorkingDirectory = workingDirectory;
            startInfo.UseShellExecute = false;
            startInfo.CreateNoWindow = true;
            startInfo.RedirectStandardOutput = true;
            startInfo.RedirectStandardError = true;

            using (Process process = Process.Start(startInfo))
            {
                if (process == null)
                {
                    throw new InvalidOperationException("Node.js self-test could not start.");
                }

                string standardError = process.StandardError.ReadToEnd();
                string standardOutput = process.StandardOutput.ReadToEnd();
                process.WaitForExit();
                if (process.ExitCode != 0)
                {
                    throw new InvalidOperationException(
                        "Node.js self-test failed for " + Path.GetFileName(targetPath) +
                        ": " + standardError + standardOutput);
                }
            }
        }

        internal sealed class Config
        {
            public Config()
            {
                version = 1;
                account = string.Empty;
                courseUrl = string.Empty;
                passwordEncrypted = string.Empty;
                updatedAt = string.Empty;
            }

            public int version { get; set; }
            public string account { get; set; }
            public string courseUrl { get; set; }
            public string passwordEncrypted { get; set; }
            public string updatedAt { get; set; }
        }

        internal sealed class SetupResult
        {
            public Config Config { get; set; }
            public bool Launch { get; set; }
        }

        private sealed class SetupForm : Form
        {
            private bool dpiScaleInitialized;
            private int appliedDpi = 96;

            private readonly TextBox accountBox;
            private readonly TextBox passwordBox;
            private readonly TextBox courseBox;
            private readonly CheckBox launchCheck;
            private readonly string settingsRuntimeRoot;

            public SetupForm(Config config, bool firstRun, string runtimeDirectory)
            {
                settingsRuntimeRoot = runtimeDirectory;

                Text = "学习通启动器设置";
                StartPosition = FormStartPosition.CenterScreen;
                AutoScaleMode = AutoScaleMode.None;
                ClientSize = new Size(610, 360);
                FormBorderStyle = FormBorderStyle.FixedDialog;
                MaximizeBox = false;
                MinimizeBox = false;
                Font = new Font("Microsoft YaHei UI", 10F);
                BackColor = SystemColors.Control;

                Label intro = new Label();
                intro.Text = "请填写学习通账号和课程播放页地址。设置只保存在当前 Windows 用户下。";
                intro.Location = new Point(22, 18);
                intro.Size = new Size(565, 44);
                Controls.Add(intro);

                Label accountLabel = new Label();
                accountLabel.Text = "账号";
                accountLabel.Location = new Point(22, 80);
                accountLabel.Size = new Size(86, 25);
                Controls.Add(accountLabel);

                accountBox = new TextBox();
                accountBox.Location = new Point(116, 76);
                accountBox.Size = new Size(470, 28);
                accountBox.Text = config.account ?? string.Empty;
                Controls.Add(accountBox);

                Label passwordLabel = new Label();
                passwordLabel.Text = "密码";
                passwordLabel.Location = new Point(22, 126);
                passwordLabel.Size = new Size(86, 25);
                Controls.Add(passwordLabel);

                passwordBox = new TextBox();
                passwordBox.Location = new Point(116, 122);
                passwordBox.Size = new Size(470, 28);
                passwordBox.UseSystemPasswordChar = true;
                passwordBox.Text = DecryptPassword(config.passwordEncrypted);
                Controls.Add(passwordBox);

                Label passwordHint = new Label();
                passwordHint.Text = "密码使用 Windows 数据保护 API 加密保存。";
                passwordHint.Location = new Point(116, 154);
                passwordHint.Size = new Size(470, 23);
                passwordHint.ForeColor = Color.DimGray;
                Controls.Add(passwordHint);

                Label courseLabel = new Label();
                courseLabel.Text = "课程地址";
                courseLabel.Location = new Point(22, 194);
                courseLabel.Size = new Size(86, 25);
                Controls.Add(courseLabel);

                courseBox = new TextBox();
                courseBox.Location = new Point(116, 190);
                courseBox.Size = new Size(470, 28);
                courseBox.Text = config.courseUrl ?? string.Empty;
                Controls.Add(courseBox);

                Label courseHint = new Label();
                courseHint.Text = "填写进入课程后的播放页地址；留空时只打开学习通登录页。";
                courseHint.Location = new Point(116, 222);
                courseHint.Size = new Size(470, 42);
                courseHint.ForeColor = Color.DimGray;
                Controls.Add(courseHint);

                launchCheck = new CheckBox();
                launchCheck.Text = "保存后立即启动课程播放器";
                launchCheck.Location = new Point(116, 273);
                launchCheck.Size = new Size(300, 27);
                launchCheck.Checked = firstRun;
                Controls.Add(launchCheck);

                Button logButton = new Button();
                logButton.Text = "打开日志目录";
                logButton.Location = new Point(22, 315);
                logButton.Size = new Size(132, 32);
                logButton.Click += delegate
                {
                    try
                    {
                        if (!Directory.Exists(settingsRuntimeRoot))
                        {
                            Directory.CreateDirectory(settingsRuntimeRoot);
                        }

                        Process.Start("explorer.exe", QuoteArgument(settingsRuntimeRoot));
                    }
                    catch (Exception error)
                    {
                        MessageBox.Show(
                            this,
                            "无法打开日志目录：\r\n" + error.Message,
                            "学习通启动器",
                            MessageBoxButtons.OK,
                            MessageBoxIcon.Warning);
                    }
                };
                Controls.Add(logButton);

                Button cancelButton = new Button();
                cancelButton.Text = "取消";
                cancelButton.Location = new Point(390, 315);
                cancelButton.Size = new Size(96, 32);
                cancelButton.DialogResult = DialogResult.Cancel;
                Controls.Add(cancelButton);

                Button saveButton = new Button();
                saveButton.Text = "保存";
                saveButton.Location = new Point(490, 315);
                saveButton.Size = new Size(96, 32);
                saveButton.Click += SaveButtonClick;
                Controls.Add(saveButton);

                AcceptButton = saveButton;
                CancelButton = cancelButton;

                Label versionLabel = new Label();
                versionLabel.Text = "v" + GetVersion();
                versionLabel.Location = new Point(174, 321);
                versionLabel.Size = new Size(80, 20);
                versionLabel.ForeColor = Color.Gray;
                Controls.Add(versionLabel);
            }

            public SetupResult Result { get; private set; }

            protected override void OnHandleCreated(EventArgs e)
            {
                base.OnHandleCreated(e);
                if (!dpiScaleInitialized)
                {
                    ApplyDpiScale(GetWindowDpi(Handle));
                    dpiScaleInitialized = true;
                    CenterToScreen();
                }
            }

            protected override void OnDpiChanged(DpiChangedEventArgs e)
            {
                base.OnDpiChanged(e);
                ApplyDpiScale(e.DeviceDpiNew);
            }

            private void ApplyDpiScale(int newDpi)
            {
                if (newDpi <= 0 || newDpi == appliedDpi)
                {
                    return;
                }

                float scale = (float)newDpi / appliedDpi;
                SuspendLayout();
                Scale(new SizeF(scale, scale));
                ResumeLayout(true);
                appliedDpi = newDpi;
            }

            private void SaveButtonClick(object sender, EventArgs eventArgs)
            {
                string courseUrl = courseBox.Text.Trim();
                if (!string.IsNullOrWhiteSpace(courseUrl))
                {
                    Uri uri;
                    if (!Uri.TryCreate(courseUrl, UriKind.Absolute, out uri) ||
                        (uri.Scheme != Uri.UriSchemeHttp && uri.Scheme != Uri.UriSchemeHttps))
                    {
                        MessageBox.Show(
                            this,
                            "课程地址必须以 http:// 或 https:// 开头。",
                            "地址格式错误",
                            MessageBoxButtons.OK,
                            MessageBoxIcon.Warning);
                        courseBox.Focus();
                        return;
                    }
                }

                Config updatedConfig = new Config();
                updatedConfig.account = accountBox.Text.Trim();
                updatedConfig.courseUrl = courseUrl;
                updatedConfig.passwordEncrypted = EncryptPassword(passwordBox.Text);

                Result = new SetupResult();
                Result.Config = updatedConfig;
                Result.Launch = launchCheck.Checked;
                DialogResult = DialogResult.OK;
                Close();
            }
        }
    }
}
