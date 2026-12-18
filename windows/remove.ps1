# Embedded in Grab.exe. Runs in the system host after the user confirms removal.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
try {
    $parent = Get-Process -Id $env:JIETU_PID -ErrorAction SilentlyContinue
    if ($parent -and !$parent.WaitForExit(15000)) { throw '请先退出 Grab，再重试。' }
    $dir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Programs\JieTu'
    $app = Join-Path $dir 'Grab.exe'
    $config = Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'JieTu'
    $reg = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\JieTu'
    if ([Microsoft.Win32.Registry]::GetValue(('HKEY_CURRENT_USER\' + $reg),'InstallLocation','') -ne $dir) {
        throw '安装位置与系统记录不符，请重新安装后再试。'
    }
    foreach ($path in $dir,$config) {
        if ([IO.Directory]::Exists($path) -and ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint)) {
            throw ('请检查重定向目录 ' + $path)
        }
    }
    # Only remove links the installer successfully created at these exact paths.
    $links = @{StartMenuLink='Programs'; DesktopLink='DesktopDirectory'}
    foreach ($name in $links.Keys) {
        $link = Join-Path ([Environment]::GetFolderPath($links[$name])) 'Grab.lnk'
        $owned = [Microsoft.Win32.Registry]::GetValue(('HKEY_CURRENT_USER\' + $reg),$name,'')
        if ($owned -eq $link) {
            [IO.File]::Delete($link)
            if ([IO.File]::Exists($link)) { throw ('无法删除快捷方式 ' + $link) }
        }
    }
    if ([IO.Directory]::Exists($config)) { [IO.File]::Delete((Join-Path $config 'shortcut.txt')) }
    if ([IO.Directory]::Exists($config) -and ![IO.Directory]::GetFileSystemEntries($config).Length) {
        [IO.Directory]::Delete($config)
    }
    for ($n=0; $n -lt 30; $n++) {
        try { [IO.File]::Delete($app); break }
        catch { if ($n -eq 29) { throw }; Start-Sleep -Milliseconds 200 }
    }
    [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKey($reg,$false)
    if (![IO.Directory]::GetFileSystemEntries($dir).Length) { [IO.Directory]::Delete($dir) }
    [Windows.Forms.MessageBox]::Show('Grab 已卸载，快捷键设置已清除。','卸载完成')
} catch {
    [Windows.Forms.MessageBox]::Show($_.Exception.Message,'卸载未完成')
}
