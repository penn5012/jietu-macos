$ErrorActionPreference = 'Stop'
$dir = Join-Path $env:LOCALAPPDATA 'Programs\JieTu'
$app = Join-Path $dir 'JieTu.exe'
$reg = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\JieTu'
$name = ([string][char]0x5373) + [char]0x622A + '.lnk'
$links = @('Programs','DesktopDirectory') | ForEach-Object {
    Join-Path ([Environment]::GetFolderPath($_)) $name
}
$config = Join-Path $env:APPDATA 'JieTu'
foreach ($path in (@($dir,$reg,$config) + $links)) {
    if (Test-Path -LiteralPath $path) { throw "Use a clean test account: $path exists" }
}
$setup = Join-Path $PSScriptRoot '..\downloads\JieTu-Windows-Setup.exe'
if ((Start-Process $setup -ArgumentList '/S' -Wait -PassThru).ExitCode) { throw 'Install failed' }
$proc = $null
try {
    foreach ($path in (@($app,$reg) + $links)) {
        if (!(Test-Path -LiteralPath $path)) { throw "Missing $path" }
    }
    $proc = Start-Process $app -PassThru
    Start-Sleep -Seconds 3
    if ($proc.HasExited) { throw 'App exited unexpectedly' }
    $mutex = [Threading.Mutex]::OpenExisting('Local\JieTuScreenshot')
    $mutex.Dispose()
} finally {
    if ($proc -and !$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
    Write-Output 'Confirm removal and dismiss the completion message.'
    Start-Process $app -ArgumentList '--uninstall' -Wait
}
foreach ($path in (@($dir,$reg,$config) + $links)) {
    if (Test-Path -LiteralPath $path) { throw "Uninstall left $path" }
}
Write-Output 'PASS'
