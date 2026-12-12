using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

namespace XuexitongLauncher
{
    internal static class SettingsLauncher
    {
        [STAThread]
        private static void Main()
        {
            try
            {
                string executablePath = Path.Combine(
                    AppDomain.CurrentDomain.BaseDirectory,
                    "学习通启动器.exe");
                if (!File.Exists(executablePath))
                {
                    MessageBox.Show(
                        "未找到“学习通启动器.exe”。请将学习通设置程序和启动器放在同一目录。",
                        "学习通启动器",
                        MessageBoxButtons.OK,
                        MessageBoxIcon.Error);
                    return;
                }

                ProcessStartInfo startInfo = new ProcessStartInfo();
                startInfo.FileName = executablePath;
                startInfo.Arguments = "--configure";
                startInfo.UseShellExecute = true;
                startInfo.WorkingDirectory = AppDomain.CurrentDomain.BaseDirectory;
                Process.Start(startInfo);
            }
            catch (Exception error)
            {
                MessageBox.Show(
                    "无法打开学习通设置：\r\n" + error.Message,
                    "学习通启动器",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Error);
            }
        }
    }
}
