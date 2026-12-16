$ErrorActionPreference = 'Stop'
$dest = (New-Item -ItemType Directory evidence).FullName
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class Desktop {
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string cls,string title);
 [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
 [DllImport("user32.dll")] public static extern bool SystemParametersInfo(int a,int b,string c,int d);
 [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
 [DllImport("user32.dll")] public static extern void mouse_event(int flags,int a,int b,int c,int d);
 [DllImport("user32.dll")] public static extern void keybd_event(byte key,byte scan,int flags,int extra);
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr hwnd,int id);
 [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd,int msg,int w,int l);
 [DllImport("user32.dll")] public static extern bool PostThreadMessage(int id,int msg,int w,int l);
}
'@
[Desktop]::SetProcessDPIAware()
function Log($s) { $s | Out-File "$dest/report.txt" -Append -Encoding utf8 }
function Shot($name) {
 Start-Sleep -Milliseconds 800
 $r = [Windows.Forms.Screen]::PrimaryScreen.Bounds
 $img = New-Object Drawing.Bitmap($r.Width,$r.Height)
 $g = [Drawing.Graphics]::FromImage($img)
 try {
  $g.CopyFromScreen(0,0,0,0,$r.Size)
  $img.Save("$dest\$name.png",[Drawing.Imaging.ImageFormat]::Png)
  Log "$name $r"
 } finally { $g.Dispose(); $img.Dispose() }
}
function NextPage {
 $btn = [Desktop]::GetDlgItem([Desktop]::GetForegroundWindow(),1)
 if ($btn -eq [IntPtr]::Zero) { [Windows.Forms.SendKeys]::SendWait('{ENTER}') }
 else { [Desktop]::PostMessage($btn,245,0,0) }
}
function Drag($x,$y,$a,$b) {
 [Desktop]::SetCursorPos($x,$y)
 Start-Sleep -Milliseconds 150
 [Desktop]::mouse_event(2,0,0,0,0)
 Start-Sleep -Milliseconds 150
 [Desktop]::SetCursorPos($a,$b)
 Start-Sleep -Milliseconds 300
 [Desktop]::mouse_event(4,0,0,0,0)
}
$folder = "$env:LOCALAPPDATA\Programs\JieTu"
$app = "$folder\JieTu.exe"
$un = "$folder\Uninstall.exe"
$reg = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\JieTu'
$setup = Resolve-Path downloads/JieTu-Windows-Setup.exe
try {
 [Desktop]::SystemParametersInfo(20,0,"",2)
 (New-Object -ComObject Shell.Application).MinimizeAll()
 Start-Sleep 1
 Log ([Environment]::OSVersion.VersionString)
 $hash = (Get-FileHash $setup).Hash
 Log $hash
 if ($hash -ne '297904ec53ec2d99f0f220255363527b4bcaacafc38df22a4f8711dc0476742e') { throw 'Hash mismatch' }
 $installer = Start-Process $setup -PassThru
 Start-Sleep 2
 Shot '01-welcome'
 NextPage
 Shot '02-components'
 NextPage
 Start-Sleep 2
 Shot '03-install'
 if (!(Test-Path $app) -or (Test-Path $un) -or !(Test-Path $reg)) { throw 'Installation failed' }
 Log 'PASS install: JieTu.exe only, registry'
 NextPage
 Start-Sleep 1
 if (!$installer.HasExited) { NextPage }
 Start-Sleep 2
 $p = Get-Process JieTu -ErrorAction SilentlyContinue | Select-Object -First 1
 if (!$p) { $p = Start-Process $app -PassThru; Start-Sleep 2 }
 Shot '04-launch'
 if ($p.HasExited) {
  Log "Original exit: $($p.ExitCode)"
  Get-WinEvent -FilterHashtable @{LogName='Application';StartTime=(Get-Date).AddMinutes(-2)} -ErrorAction SilentlyContinue | Where-Object Message -Match 'JieTu.exe' | ForEach-Object {Log $_.Message}
  throw 'App exited'
 }
 Start-Process explorer.exe -ArgumentList $folder
 Start-Sleep 2
 Shot '05-installed-files'
 [Windows.Forms.Clipboard]::Clear()
 foreach ($k in 17,18,65) { [Desktop]::keybd_event($k,0,0,0) }
 foreach ($k in 65,18,17) { [Desktop]::keybd_event($k,0,2,0) }
 Start-Sleep 1
 Drag 72 96 730 490
 Shot '06-selection'
 [Windows.Forms.SendKeys]::SendWait('^c')
 Start-Sleep 1
 $image = [Windows.Forms.Clipboard]::GetImage()
 if ($image) {
  $image.Save("$dest\07-clipboard.png",[Drawing.Imaging.ImageFormat]::Png)
  Log "Clipboard: $($image.Width) x $($image.Height)"
 } else { Log 'FAIL clipboard'; [Windows.Forms.SendKeys]::SendWait('{ESC}') }
 $cfg = Join-Path $env:APPDATA 'JieTu'
 [void][IO.Directory]::CreateDirectory($cfg)
 Set-Content -LiteralPath "$cfg\shortcut.txt" -Value '3,65'
 $links = @('Programs','DesktopDirectory') | ForEach-Object {
   Join-Path ([Environment]::GetFolderPath($_)) '即截.lnk'
 }
 foreach ($link in $links) { if (!(Test-Path $link)) { throw "missing $link" } }
 $cmd = (Get-ItemProperty $reg).UninstallString
 if ($cmd -ne ('"' + $app + '" --uninstall')) { throw $cmd }
 Start-Process $app -ArgumentList '--settings'
 Start-Sleep 1
 Shot '08-settings'
 Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
 $root = [Windows.Automation.AutomationElement]::RootElement
 $button = $root.FindFirst([Windows.Automation.TreeScope]::Descendants,
    (New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::NameProperty,'卸载即截')))
 if (!$button) { throw 'Missing uninstall button' }
 $rect = $button.Current.BoundingRectangle
 [Desktop]::SetCursorPos([int]($rect.Left+$rect.Width/2),[int]($rect.Top+$rect.Height/2))
 Start-Sleep -Milliseconds 150
 [Desktop]::mouse_event(2,0,0,0,0)
 [Desktop]::mouse_event(4,0,0,0,0)
 Shot '09-confirm'
 function Answer($id) {
    $title = if ($id -eq 1) { '卸载完成' } else { '卸载即截？' }
    $wnd = [Desktop]::FindWindow('#32770',$title)
    if ($wnd -eq [IntPtr]::Zero) { $wnd = [Desktop]::GetForegroundWindow() }
    $btn = [Desktop]::GetDlgItem($wnd,$id)
    if ($btn -eq [IntPtr]::Zero) { throw "Missing button $id" }
    [Desktop]::PostMessage($btn,245,0,0)
    Start-Sleep 1
 }
 Answer 7
 if ($p.HasExited -or !(Test-Path $app)) { throw 'Cancel failed' }
 Log 'PASS cancel'
 $rect = $button.Current.BoundingRectangle
 [Desktop]::SetCursorPos([int]($rect.Left+$rect.Width/2),[int]($rect.Top+$rect.Height/2))
 Start-Sleep -Milliseconds 150
 [Desktop]::mouse_event(2,0,0,0,0)
 [Desktop]::mouse_event(4,0,0,0,0)
 Start-Sleep 1
 Answer 6
 Start-Sleep 3
 [Desktop]::SetForegroundWindow([Desktop]::FindWindow('#32770','卸载完成'))
 Shot '10-removed'
 foreach ($path in (@($folder,$cfg,$reg) + $links)) {
   if (Test-Path $path) { throw "Residual $path" }
 }
 Log 'PASS removal: app directory, settings, both shortcuts and registration removed'
 Get-Process -Name powershell | Where-Object { $_.MainWindowTitle -eq '卸载完成' } | ForEach-Object { [void]$_.CloseMainWindow() }
 Start-Sleep 1
 Shot '11-after'
 Start-Process $setup -ArgumentList '/S' -Wait
 $test = Join-Path $folder 'preserve.png'
 Copy-Item "$dest\07-clipboard.png" $test
 Start-Process $app -ArgumentList '--uninstall'
 Start-Sleep 2
 Answer 6
 Start-Sleep 3
 if ((Test-Path $reg) -or (Test-Path $app) -or !(Test-Path $test)) { throw 'System entry failed' }
 Log 'PASS system uninstall, user image preserved'
 Get-Process -Name powershell | Where-Object { $_.MainWindowTitle -eq '卸载完成' } | ForEach-Object { [void]$_.CloseMainWindow() }
 Start-Sleep 1
 if (!$image -or $image.Width -ne 658 -or $image.Height -ne 394) { throw 'Selection mismatch' }
 Log 'PASS'
} catch {
 Log ($_ | Out-String)
 Log $_.ScriptStackTrace
 Get-Process | Where-Object MainWindowTitle | ForEach-Object { Log $_.MainWindowTitle }
 throw
}
