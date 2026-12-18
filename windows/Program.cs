using System;
using System.Windows.Forms;
using System.Drawing;
using System.IO;
using System.Reflection;

[assembly: AssemblyTitle("Grab")]
[assembly: AssemblyProduct("Grab")]
[assembly: AssemblyVersion("1.1.2.0")]

static class Program {
    static readonly string Config = Path.Combine(Environment.GetFolderPath(
        Environment.SpecialFolder.ApplicationData), "JieTu", "shortcut.txt");
    static uint mods = 3, key = (uint)Keys.A;
    static bool busy;

    [STAThread]
    static void Main(string[] args) {
        bool remove = Array.IndexOf(args, "--uninstall") >= 0;
        bool settings = Array.IndexOf(args, "--settings") >= 0;
        Native.SetProcessDPIAware();
        Application.EnableVisualStyles();
        bool first;
        using (var request = new System.Threading.EventWaitHandle(false, System.Threading.EventResetMode.AutoReset, @"Local\JieTuRemove"))
        using (var preferences = new System.Threading.EventWaitHandle(false, System.Threading.EventResetMode.AutoReset, @"Local\JieTuSettings"))
        using (var timer = new Timer { Interval = 300 })
        using (var mutex = new System.Threading.Mutex(false, @"Local\JieTuScreenshot", out first)) {
            if (!first && (remove || settings)) { (remove ? request : preferences).Set(); return; }
            if (remove) { ConfirmRemoval(null); return; }
            if (!first) { MessageBox.Show("Grab 已运行，请查看任务栏通知区域。", "Grab"); return; }
            try {
                string[] parts = File.ReadAllText(Config).Trim().Split(new char[] { ',' });
                uint m, k;
                if (parts.Length == 2 && uint.TryParse(parts[0], out m) && m <= 7 && (m & 3) != 0 &&
                    uint.TryParse(parts[1], out k) && k > 0 && k < 255) { mods = m; key = k; }
            } catch (IOException) {} catch (UnauthorizedAccessException) {}
            using (var hot = new HotKeyWindow())
            using (var menu = new ContextMenuStrip())
            using (var icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath))
            using (var tray = new NotifyIcon { Icon = icon, Text = "Grab", ContextMenuStrip = menu }) {
                hot.Triggered += delegate { Capture(); };
                tray.DoubleClick += delegate { Capture(); };
                menu.Items.Add("区域截图", null, delegate {
                    var delay = new Timer { Interval = 180 };
                    delay.Tick += delegate { delay.Dispose(); Capture(); };
                    delay.Start();
                });
                menu.Items.Add("设置…", null, delegate { if (!busy) Settings(hot); });
                menu.Items.Add("退出 Grab", null, delegate { Application.ExitThread(); });
                tray.Visible = true;
                if (!hot.Register(mods, key))
                    tray.ShowBalloonTip(5000, "快捷键已占用", "右键 Grab 图标可更改快捷键。", ToolTipIcon.Warning);
                else tray.ShowBalloonTip(3000, "Grab 已启动", "双击托盘图标截图，右键可设置快捷键。", ToolTipIcon.Info);
                timer.Tick += delegate {
                    if (busy) return;
                    if (request.WaitOne(0)) {
                        busy = true;
                        if (ConfirmRemoval(null)) Application.ExitThread();
                        busy = false;
                    } else if (preferences.WaitOne(0)) Settings(hot);
                };
                timer.Start();
                if (settings) preferences.Set();
                Application.Run();
            }
        }
    }

    static bool ConfirmRemoval(IWin32Window owner) {
        if (MessageBox.Show(owner, "将退出 Grab，删除程序、快捷方式和快捷键设置。\n已保存的截图会保留。",
            "卸载 Grab？", MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.Yes) return false;
        try {
            // Windows locks the running EXE. The system host waits for exit without writing a helper file.
            string script;
            using (var reader = new StreamReader(Assembly.GetExecutingAssembly().GetManifestResourceStream("remove.ps1")))
                script = reader.ReadToEnd();
            var info = new System.Diagnostics.ProcessStartInfo {
                FileName = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"),
                WorkingDirectory = Environment.SystemDirectory, UseShellExecute = false, CreateNoWindow = true,
                Arguments = "-NoProfile -NonInteractive -Command \"" + script + "\""
            };
            info.EnvironmentVariables["JIETU_PID"] = System.Diagnostics.Process.GetCurrentProcess().Id.ToString();
            using (var worker = System.Diagnostics.Process.Start(info)) {
                if (worker == null) throw new IOException("无法启动系统清理进程。");
            }
            return true;
        } catch (Exception ex) { MessageBox.Show(owner, ex.Message, "无法卸载"); return false; }
    }

    static void Capture() {
        if (busy) return;
        busy = true;
        try {
            var r = Screen.FromPoint(Cursor.Position).Bounds;
            using (var bitmap = new Bitmap(r.Width, r.Height)) {
                using (var g = Graphics.FromImage(bitmap)) g.CopyFromScreen(r.Location, Point.Empty, r.Size);
                using (var form = new CaptureForm(r, bitmap)) form.ShowDialog();
            }
        } catch (Exception e) { MessageBox.Show(e.Message, "截图失败"); }
        finally { busy = false; }
    }

    static void Settings(HotKeyWindow hot) {
        busy = true;
        try {
            using (var f = new Form { Text = "Grab 设置", ClientSize = new Size(412,202),
                FormBorderStyle = FormBorderStyle.FixedDialog, StartPosition = FormStartPosition.CenterScreen,
                MaximizeBox = false, MinimizeBox = false, KeyPreview = true }) {
                var title = new Label { Left = 18, Top = 16, AutoSize = true, Text = "截图快捷键" };
                var label = new Label { Left = 18, Top = 72, AutoSize = true,
                    Text = "按下新组合键，需包含 Ctrl 或 Alt" };
                var value = new TextBox { Left = 20, Top = 40, Width = 370, ReadOnly = true,
                    Text = new KeysConverter().ConvertToString((Keys)key | ((mods & 1) != 0 ? Keys.Alt : Keys.None)
                        | ((mods & 2) != 0 ? Keys.Control : Keys.None) | ((mods & 4) != 0 ? Keys.Shift : Keys.None)) };
                var save = new Button { Text = "保存", Left = 315, Top = 100, Height = 28, Enabled = false };
                var line = new Label { Left = 20, Top = 140, Width = 370, Height = 1, BackColor = SystemColors.ControlDark };
                var uninstall = new Button { Text = "卸载 Grab", Left = 290, Top = 155, Width = 100, Height = 30, ForeColor = Color.Firebrick };
                uninstall.Click += delegate {
                    if (ConfirmRemoval(f)) { f.Close(); Application.ExitThread(); }
                };
                var cancel = new Button { Text = "取消", Left = 230, Top = 100, Height = 28, DialogResult = DialogResult.Cancel };
                f.Controls.AddRange(new Control[] { title, value, label, save, cancel, line, uninstall });
                f.CancelButton = cancel;
                uint m = 0, k = 0;
                f.KeyDown += delegate(object sender, KeyEventArgs e) {
                    if (e.KeyCode == Keys.ControlKey || e.KeyCode == Keys.Menu || e.KeyCode == Keys.ShiftKey) return;
                    if (!e.Control && !e.Alt) return;
                    e.SuppressKeyPress = true;
                    m = (uint)((e.Alt ? 1 : 0) | (e.Control ? 2 : 0) | (e.Shift ? 4 : 0));
                    k = (uint)e.KeyCode;
                    value.Text = new KeysConverter().ConvertToString(e.KeyData);
                    save.Enabled = true;
                };
                save.Click += delegate {
                    Native.UnregisterHotKey(hot.Handle, 1);
                    if (!hot.Register(m, k)) {
                        label.Text = hot.Register(mods, key) ? "组合键已占用，请重试。原快捷键仍有效。" : "注册失败，请换一个组合键。";
                        return;
                    }
                    mods = m; key = k;
                    try {
                        Directory.CreateDirectory(Path.GetDirectoryName(Config));
                        File.WriteAllText(Config, mods + "," + key);
                    } catch (Exception e) { MessageBox.Show(e.Message, "快捷键已生效，但保存失败"); }
                    f.Close();
                };
                f.ShowDialog();
            }
        } finally { busy = false; }
    }
}
