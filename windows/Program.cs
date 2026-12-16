using System;
using System.Windows.Forms;
using System.Drawing;
using System.IO;
using System.Reflection;

[assembly: AssemblyTitle("即截")]
[assembly: AssemblyProduct("即截")]
[assembly: AssemblyVersion("1.0.1.0")]

static class Program {
    static readonly string Config = Path.Combine(Environment.GetFolderPath(
        Environment.SpecialFolder.ApplicationData), "JieTu", "shortcut.txt");
    static uint mods = 3, key = (uint)Keys.A;
    static bool busy;

    [STAThread]
    static void Main() {
        Native.SetProcessDPIAware();
        Application.EnableVisualStyles();
        bool first;
        using (var mutex = new System.Threading.Mutex(false, @"Local\JieTuScreenshot", out first)) {
            if (!first) { MessageBox.Show("即截已运行，请查看任务栏通知区域。", "即截"); return; }
            try {
                string[] parts = File.ReadAllText(Config).Trim().Split(new char[] { ',' });
                uint m, k;
                if (parts.Length == 2 && uint.TryParse(parts[0], out m) && m <= 7 && (m & 3) != 0 &&
                    uint.TryParse(parts[1], out k) && k > 0 && k < 255) { mods = m; key = k; }
            } catch (IOException) {} catch (UnauthorizedAccessException) {}
            using (var hot = new HotKeyWindow())
            using (var menu = new ContextMenuStrip())
            using (var icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath))
            using (var tray = new NotifyIcon { Icon = icon, Text = "即截", ContextMenuStrip = menu }) {
                hot.Triggered += delegate { Capture(); };
                tray.DoubleClick += delegate { Capture(); };
                menu.Items.Add("区域截图", null, delegate {
                    var timer = new Timer { Interval = 180 };
                    timer.Tick += delegate { timer.Dispose(); Capture(); };
                    timer.Start();
                });
                menu.Items.Add("快捷键设置…", null, delegate { if (!busy) Settings(hot); });
                menu.Items.Add("退出即截", null, delegate { Application.ExitThread(); });
                tray.Visible = true;
                if (!hot.Register(mods, key))
                    tray.ShowBalloonTip(5000, "快捷键已占用", "右键即截图标可更改快捷键。", ToolTipIcon.Warning);
                else tray.ShowBalloonTip(3000, "即截已启动", "双击托盘图标截图，右键可设置快捷键。", ToolTipIcon.Info);
                Application.Run();
            }
        }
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
            using (var f = new Form { Text = "截图快捷键", ClientSize = new Size(380,120),
                FormBorderStyle = FormBorderStyle.FixedDialog, StartPosition = FormStartPosition.CenterScreen,
                MaximizeBox = false, MinimizeBox = false, KeyPreview = true }) {
                var label = new Label { Left = 16, Top = 20, AutoSize = true,
                    Text = "按下新组合键，需包含 Ctrl 或 Alt" };
                var save = new Button { Text = "保存", Left = 195, Top = 76, Enabled = false };
                var cancel = new Button { Text = "取消", Left = 282, Top = 76, DialogResult = DialogResult.Cancel };
                f.Controls.AddRange(new Control[] { label, save, cancel });
                f.CancelButton = cancel;
                uint m = 0, k = 0;
                f.KeyDown += delegate(object sender, KeyEventArgs e) {
                    if (e.KeyCode == Keys.ControlKey || e.KeyCode == Keys.Menu || e.KeyCode == Keys.ShiftKey) return;
                    if (!e.Control && !e.Alt) return;
                    e.SuppressKeyPress = true;
                    m = (uint)((e.Alt ? 1 : 0) | (e.Control ? 2 : 0) | (e.Shift ? 4 : 0));
                    k = (uint)e.KeyCode;
                    label.Text = new KeysConverter().ConvertToString(e.KeyData);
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
