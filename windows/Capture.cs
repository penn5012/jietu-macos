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
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        Bounds = screenBounds;
        TopMost = true;
        KeyPreview = true;
        DoubleBuffered = true;
        Cursor = Cursors.Cross;
        toolbar = new FlowLayoutPanel {
            AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, WrapContents = true, BackColor = Color.FromArgb(32, 34, 39),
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
        var button = new Button { Text = title, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, FlatStyle = FlatStyle.Flat,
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
        toolbar.MaximumSize = new Size(ClientSize.Width, 0);
        toolbar.Visible = true;
        toolbar.PerformLayout();
        int x = Math.Max(0, Math.Min(selection.Right - toolbar.Width, ClientSize.Width - toolbar.Width));
        int y = selection.Bottom + 8;
        if (y + toolbar.Height > ClientSize.Height) y = Math.Max(0, selection.Top - toolbar.Height - 8);
        toolbar.Location = new Point(x,y);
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
