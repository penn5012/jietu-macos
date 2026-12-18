#Requires -Version 5.1
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Add-Type @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public static class Native {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll", SetLastError=true)] public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint modifiers, uint key);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr hWnd, int id);
}

public class HotKeyWindow : NativeWindow, IDisposable {
    public event EventHandler Triggered;
    public HotKeyWindow() { CreateHandle(new CreateParams()); }
    protected override void WndProc(ref Message message) {
        if (message.Msg == 0x0312 && message.WParam.ToInt32() == 1 && Triggered != null)
            Triggered(this, EventArgs.Empty);
        base.WndProc(ref message);
    }
    public bool Register(uint modifiers, uint key) {
        return Native.RegisterHotKey(Handle, 1, modifiers | 0x4000, key);
    }
    public void Dispose() { Native.UnregisterHotKey(Handle, 1); DestroyHandle(); }
}

public class Mark {
    public string Tool;
    public Color Color;
    public Point Start;
    public Point End;
    public System.Collections.Generic.List<Point> Points = new System.Collections.Generic.List<Point>();
    public string Text;
}

public class CaptureForm : Form {
    private readonly Bitmap screen;
    private readonly FlowLayoutPanel toolbar;
    private readonly System.Collections.Generic.List<Mark> marks = new System.Collections.Generic.List<Mark>();
    private Rectangle selection;
    private Point anchor;
    private Mark current;
    private bool selecting;
    private string tool = "";
    private Color color = Color.Red;

    public CaptureForm(Rectangle screenBounds, Bitmap screenshot) {
        screen = screenshot;
        Bounds = screenBounds;
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        TopMost = true;
        KeyPreview = true;
        DoubleBuffered = true;
        Cursor = Cursors.Cross;
        toolbar = new FlowLayoutPanel {
            AutoSize = true, WrapContents = false, BackColor = Color.FromArgb(32, 34, 39),
            Padding = new Padding(6), Visible = false
        };
        AddTool("矩形", "rect");
        AddTool("椭圆", "ellipse");
        AddTool("箭头", "arrow");
        AddTool("画笔", "pen");
        AddTool("文字", "text");
        AddTool("马赛克", "mosaic");
        AddButton("颜色", delegate { using (var dialog = new ColorDialog()) { dialog.Color = color; if (dialog.ShowDialog(this) == DialogResult.OK) color = dialog.Color; } });
        AddButton("撤销", delegate { if (marks.Count > 0) { marks.RemoveAt(marks.Count - 1); Invalidate(); } });
        AddButton("重选", delegate { selection = Rectangle.Empty; marks.Clear(); tool = ""; toolbar.Visible = false; Invalidate(); });
        AddButton("保存", delegate { SaveImage(); });
        AddButton("取消", delegate { Close(); });
        AddButton("复制", delegate { CopyImage(); });
        Controls.Add(toolbar);
    }
    private void AddButton(string title, EventHandler action) {
        var button = new Button { Text = title, AutoSize = true, FlatStyle = FlatStyle.Flat,
            ForeColor = Color.White, BackColor = Color.FromArgb(32,34,39), Margin = new Padding(2) };
        button.FlatAppearance.BorderSize = 0;
        button.Click += action;
        toolbar.Controls.Add(button);
    }
    private void AddTool(string title, string value) {
        AddButton(title, delegate { tool = tool == value ? "" : value; });
    }
    private Rectangle Rect(Point a, Point b) {
        return Rectangle.FromLTRB(Math.Min(a.X,b.X), Math.Min(a.Y,b.Y), Math.Max(a.X,b.X), Math.Max(a.Y,b.Y));
    }
    private Point Clamp(Point p) {
        return new Point(Math.Max(selection.Left, Math.Min(selection.Right - 1, p.X)),
            Math.Max(selection.Top, Math.Min(selection.Bottom - 1, p.Y)));
    }
    protected override void OnMouseDown(MouseEventArgs e) {
        base.OnMouseDown(e);
        if (e.Button == MouseButtons.Right) { Close(); return; }
        if (e.Button != MouseButtons.Left) return;
        if (selection.Contains(e.Location) && tool != "") {
            if (tool == "text") {
                using (var dialog = new TextInput()) {
                    if (dialog.ShowDialog(this) == DialogResult.OK && !String.IsNullOrWhiteSpace(dialog.Value)) {
                        marks.Add(new Mark { Tool = tool, Start = e.Location, End = e.Location, Color = color, Text = dialog.Value });
                        Invalidate();
                    }
                }
                return;
            }
            current = new Mark { Tool = tool, Start = e.Location, End = e.Location, Color = color };
            current.Points.Add(e.Location);
        } else if (!selection.Contains(e.Location)) {
            anchor = e.Location; selecting = true; toolbar.Visible = false;
        } else if (e.Clicks == 2) CopyImage();
    }
    protected override void OnMouseMove(MouseEventArgs e) {
        base.OnMouseMove(e);
        if (selecting) { selection = Rect(anchor, e.Location); Invalidate(); }
        else if (current != null) {
            current.End = Clamp(e.Location);
            if (current.Tool == "pen") current.Points.Add(current.End);
            Invalidate();
        }
    }
    protected override void OnMouseUp(MouseEventArgs e) {
        base.OnMouseUp(e);
        if (selecting) {
            selecting = false;
            if (selection.Width < 4 || selection.Height < 4) selection = Rectangle.Empty;
            else { marks.Clear(); tool = ""; PlaceToolbar(); }
            Invalidate();
        } else if (current != null) {
            if (current.Start != current.End) marks.Add(current);
            current = null; Invalidate();
        }
    }
    private void PlaceToolbar() {
        toolbar.PerformLayout();
        int x = Math.Max(0, Math.Min(selection.Right - toolbar.Width, ClientSize.Width - toolbar.Width));
        int y = selection.Bottom + 8;
        if (y + toolbar.Height > ClientSize.Height) y = Math.Max(0, selection.Top - toolbar.Height - 8);
        toolbar.Location = new Point(x,y);
        toolbar.Visible = true;
    }
    private GraphicsPath Rounded(Rectangle rect, float radius) {
        var path = new GraphicsPath();
        float diameter = Math.Min(radius * 2, Math.Min(rect.Width, rect.Height));
        if (diameter <= 0) return path;
        path.AddArc(rect.Left, rect.Top, diameter, diameter, 180, 90);
        path.AddArc(rect.Right-diameter, rect.Top, diameter, diameter, 270, 90);
        path.AddArc(rect.Right-diameter, rect.Bottom-diameter, diameter, diameter, 0, 90);
        path.AddArc(rect.Left, rect.Bottom-diameter, diameter, diameter, 90, 90);
        path.CloseFigure();
        return path;
    }
    protected override void OnPaint(PaintEventArgs e) {
        e.Graphics.DrawImageUnscaled(screen, 0, 0);
        using (var shade = new SolidBrush(Color.FromArgb(90,0,0,0)))
        using (var region = new Region(ClientRectangle)) {
            if (!selection.IsEmpty) using (var path = Rounded(selection, 5)) region.Exclude(path);
            e.Graphics.FillRegion(shade, region);
        }
        if (!selection.IsEmpty) {
            var state = e.Graphics.Save();
            e.Graphics.SetClip(selection);
            foreach (var mark in marks) DrawMark(e.Graphics, mark);
            if (current != null) DrawMark(e.Graphics, current);
            e.Graphics.Restore(state);
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            using (var path = Rounded(Rectangle.Inflate(selection,-1,-1), 4))
            using (var pen = new Pen(Color.FromArgb(0, 95, 255), 2)) e.Graphics.DrawPath(pen, path);
        }
    }
    private void DrawMark(Graphics graphics, Mark mark) {
        graphics.SmoothingMode = SmoothingMode.AntiAlias;
        Rectangle r = Rect(mark.Start, mark.End);
        using (var pen = new Pen(mark.Color, 3) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round }) {
            switch (mark.Tool) {
                case "rect": graphics.DrawRectangle(pen, r); break;
                case "ellipse": if (r.Width > 0 && r.Height > 0) graphics.DrawEllipse(pen, r); break;
                case "arrow":
                    if (mark.Start == mark.End) break;
                    using (var cap = new AdjustableArrowCap(4, 5)) {
                        pen.CustomEndCap = cap; graphics.DrawLine(pen, mark.Start, mark.End);
                    }
                    break;
                case "pen": if (mark.Points.Count > 1) graphics.DrawLines(pen, mark.Points.ToArray()); break;
                case "text":
                    using (var brush = new SolidBrush(mark.Color))
                    using (var font = new Font(SystemFonts.MessageBoxFont.FontFamily, 18, FontStyle.Bold, GraphicsUnit.Pixel))
                        graphics.DrawString(mark.Text, font, brush, mark.Start);
                    break;
                case "mosaic":
                    if (r.Width <= 0 || r.Height <= 0) break;
                    using (var small = new Bitmap(Math.Max(1, r.Width/12), Math.Max(1, r.Height/12)))
                    using (var smallGraphics = Graphics.FromImage(small)) {
                        smallGraphics.InterpolationMode = InterpolationMode.HighQualityBilinear;
                        smallGraphics.DrawImage(screen, new Rectangle(0,0,small.Width,small.Height), r, GraphicsUnit.Pixel);
                        var mode = graphics.InterpolationMode;
                        graphics.InterpolationMode = InterpolationMode.NearestNeighbor;
                        graphics.PixelOffsetMode = PixelOffsetMode.Half;
                        graphics.DrawImage(small, r);
                        graphics.InterpolationMode = mode;
                    }
                    break;
            }
        }
    }
    private Bitmap Render() {
        var result = new Bitmap(selection.Width, selection.Height, System.Drawing.Imaging.PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(result)) {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (var path = Rounded(new Rectangle(0, 0, result.Width, result.Height), 5)) g.SetClip(path);
            g.DrawImage(screen, new Rectangle(0,0,result.Width,result.Height), selection, GraphicsUnit.Pixel);
            g.TranslateTransform(-selection.X, -selection.Y);
            foreach (var mark in marks) DrawMark(g, mark);
        }
        return result;
    }
    private void CopyImage() {
        if (selection.Width < 4 || selection.Height < 4) return;
        try {
            using (var image = Render())
            using (var stream = new System.IO.MemoryStream()) {
                image.Save(stream, System.Drawing.Imaging.ImageFormat.Png);
                var data = new DataObject();
                data.SetData("PNG", false, new System.IO.MemoryStream(stream.ToArray()));
                data.SetData(DataFormats.Bitmap, true, image);
                Clipboard.SetDataObject(data, true);
            }
            Close();
        } catch (Exception ex) { MessageBox.Show(this, ex.Message, "无法复制截图"); }
    }
    private void SaveImage() {
        if (selection.Width < 4 || selection.Height < 4) return;
        using (var dialog = new SaveFileDialog { Filter = "PNG 图片|*.png", FileName = "Grab-" + DateTime.Now.ToString("yyyyMMdd-HHmmss") + ".png" }) {
            if (dialog.ShowDialog(this) != DialogResult.OK) return;
            try { using (var image = Render()) image.Save(dialog.FileName, System.Drawing.Imaging.ImageFormat.Png); Close(); }
            catch (Exception ex) { MessageBox.Show(this, ex.Message, "无法保存截图"); }
        }
    }
    protected override void OnKeyDown(KeyEventArgs e) {
        base.OnKeyDown(e);
        if (e.KeyCode == Keys.Escape) Close();
        else if (e.KeyCode == Keys.Enter || (e.Control && e.KeyCode == Keys.C)) CopyImage();
        else if (e.Control && e.KeyCode == Keys.S) SaveImage();
        else if (e.Control && e.KeyCode == Keys.Z && marks.Count > 0) { marks.RemoveAt(marks.Count - 1); Invalidate(); }
    }
    protected override void Dispose(bool disposing) {
        if (disposing) screen.Dispose();
        base.Dispose(disposing);
    }
}

public class TextInput : Form {
    private readonly TextBox field;
    public string Value { get { return field.Text; } }
    public TextInput() {
        Text = "添加文字"; Width = 380; Height = 130; StartPosition = FormStartPosition.CenterParent;
        FormBorderStyle = FormBorderStyle.FixedDialog; MaximizeBox = false; MinimizeBox = false;
        field = new TextBox { Left = 12, Top = 12, Width = 340 };
        var ok = new Button { Text = "添加", DialogResult = DialogResult.OK, Left = 195, Top = 45 };
        var cancel = new Button { Text = "取消", DialogResult = DialogResult.Cancel, Left = 277, Top = 45 };
        Controls.AddRange(new Control[] { field, ok, cancel }); AcceptButton = ok; CancelButton = cancel;
    }
}
'@ -ReferencedAssemblies System.Windows.Forms,System.Drawing

[Native]::SetProcessDPIAware() | Out-Null
[System.Windows.Forms.Application]::EnableVisualStyles()
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\JieTuScreenshot', [ref]$createdNew)
if (-not $createdNew) { [System.Windows.Forms.MessageBox]::Show('Grab 已经在运行，请查看任务栏通知区域。'); $mutex.Dispose(); exit }

$context = New-Object System.Windows.Forms.ApplicationContext
$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.Text = 'Grab'
$tray.Icon = [System.Drawing.SystemIcons]::Application
$tray.Visible = $true
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$settingsPath = Join-Path $env:APPDATA 'JieTu\shortcut.txt'
$modifiers = [uint32]3
$key = [uint32][System.Windows.Forms.Keys]::A
if (Test-Path -LiteralPath $settingsPath) {
    try {
        $parts = (Get-Content -LiteralPath $settingsPath -Raw).Trim().Split(',')
        if ($parts.Count -eq 2) { $modifiers = [uint32]::Parse($parts[0]); $key = [uint32]::Parse($parts[1]) }
    } catch { $modifiers = 3; $key = [uint32][System.Windows.Forms.Keys]::A }
}
$hotkey = New-Object HotKeyWindow
$registered = $hotkey.Register($modifiers, $key)
function Start-Capture {
    if ($script:capturing) { return }
    $script:capturing = $true
    $bitmap = $null
    try {
        $screen = [System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position)
        $bounds = $screen.Bounds
        $bitmap = New-Object System.Drawing.Bitmap($bounds.Width, $bounds.Height)
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        try { $graphics.CopyFromScreen($bounds.Location, [System.Drawing.Point]::Empty, $bounds.Size) }
        finally { $graphics.Dispose() }
        $form = New-Object CaptureForm($bounds, $bitmap)
        $bitmap = $null
        try { [void]$form.ShowDialog() } finally { $form.Dispose() }
    } catch { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, '截图失败') | Out-Null }
    finally { if ($bitmap) { $bitmap.Dispose() }; $script:capturing = $false }
}
$hotkey.add_Triggered({ Start-Capture })
$menu.Items.Add('区域截图', $null, [System.EventHandler]{ Start-Capture }) | Out-Null
$menu.Items.Add('快捷键设置…', $null, [System.EventHandler]{
    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = '截图快捷键'
    $dialog.Size = New-Object System.Drawing.Size(400,160)
    $dialog.StartPosition = 'CenterScreen'
    $dialog.FormBorderStyle = 'FixedDialog'
    $dialog.MaximizeBox = $false
    $dialog.KeyPreview = $true
    $label = New-Object System.Windows.Forms.Label
    $label.Text = '按下新的组合键，例如 Ctrl + Alt + A'
    $label.AutoSize = $true
    $label.Location = New-Object System.Drawing.Point(18,20)
    $dialog.Controls.Add($label)
    $save = New-Object System.Windows.Forms.Button
    $save.Text = '保存'
    $save.Enabled = $false
    $save.Location = New-Object System.Drawing.Point(215,70)
    $dialog.Controls.Add($save)
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = '取消'
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $cancel.Location = New-Object System.Drawing.Point(300,70)
    $dialog.Controls.Add($cancel)
    $dialog.CancelButton = $cancel
    $script:pendingKey = 0
    $script:pendingModifiers = 0
    $dialog.Add_KeyDown({
        param($sender,$e)
        if ($e.KeyCode -in @([System.Windows.Forms.Keys]::ControlKey,[System.Windows.Forms.Keys]::ShiftKey,[System.Windows.Forms.Keys]::Menu)) { return }
        if ($e.KeyCode -eq [System.Windows.Forms.Keys]::Escape -and -not $e.Control -and -not $e.Alt -and -not $e.Shift) { return }
        $mods = 0
        if ($e.Alt) { $mods += 1 }
        if ($e.Control) { $mods += 2 }
        if ($e.Shift) { $mods += 4 }
        if (($mods -band 3) -eq 0) { $label.Text = '请包含 Ctrl 或 Alt'; return }
        $script:pendingModifiers = $mods
        $script:pendingKey = [uint32]$e.KeyCode
        $label.Text = $e.KeyData.ToString()
        $save.Enabled = $true
        $e.SuppressKeyPress = $true
    })
    $save.Add_Click({ $dialog.DialogResult = [System.Windows.Forms.DialogResult]::OK; $dialog.Close() })
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $oldMods = $script:modifiers
        $oldKey = $script:key
        [Native]::UnregisterHotKey($hotkey.Handle, 1) | Out-Null
        if ($hotkey.Register($script:pendingModifiers, $script:pendingKey)) {
            $script:modifiers = $script:pendingModifiers
            $script:key = $script:pendingKey
            try {
                $dir = Split-Path $settingsPath
                [void](New-Item -ItemType Directory -Force -Path $dir)
                Set-Content -LiteralPath $settingsPath -Value "$($script:modifiers),$($script:key)" -Encoding ASCII
            } catch { [System.Windows.Forms.MessageBox]::Show('快捷键已生效，但保存设置失败。' + $_.Exception.Message) | Out-Null }
        } else {
            $restored = $hotkey.Register($oldMods, $oldKey)
            $message = if ($restored) { '该快捷键已被占用，原快捷键仍然有效。' } else { '该快捷键已被占用，原快捷键也未能恢复。请重新设置。' }
            [System.Windows.Forms.MessageBox]::Show($message, '快捷键不可用') | Out-Null
        }
    }
    $dialog.Dispose()
}) | Out-Null
$menu.Items.Add('退出 Grab', $null, [System.EventHandler]{ $context.ExitThread() }) | Out-Null
$tray.ContextMenuStrip = $menu
if (-not $registered) { $tray.ShowBalloonTip(5000, 'Grab', '快捷键注册失败，请在通知区域设置其他组合。', [System.Windows.Forms.ToolTipIcon]::Warning) }
try { [System.Windows.Forms.Application]::Run($context) }
finally { $tray.Visible = $false; $tray.Dispose(); $menu.Dispose(); $hotkey.Dispose(); $mutex.ReleaseMutex(); $mutex.Dispose() }
