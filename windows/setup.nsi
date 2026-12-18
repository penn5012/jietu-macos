Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!define REGKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\JieTu"
Name "Grab"
OutFile "../downloads/Grab-Windows-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\JieTu"
RequestExecutionLevel user
SetCompressor /SOLID lzma
VIProductVersion "1.1.2.0"
VIAddVersionKey "ProductName" "Grab"
VIAddVersionKey "FileDescription" "Grab Windows 安装程序"
VIAddVersionKey "FileVersion" "1.1.2"
VIAddVersionKey "LegalCopyright" "Grab"
!define MUI_ICON "JieTu.ico"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TEXT "安装后，按 Ctrl + Alt + A 即可截图。右键任务栏通知区域的 Grab 图标可更改快捷键。$\r$\n$\r$\n如已运行 Grab，请先从托盘菜单退出。"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\Grab.exe"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_LANGUAGE "SimpChinese"

!macro CheckRunning
retry:
  System::Call 'kernel32::OpenMutexW(i 0x100000, i 0, w "Local\JieTuScreenshot") p.r0'
  ${If} $0 != 0
    System::Call 'kernel32::CloseHandle(p r0)'
    MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "请右键任务栏通知区域的 Grab 图标，选择「退出 Grab」，然后重试。" /SD IDCANCEL IDRETRY retry
    Abort
  ${EndIf}
!macroend

Section "Grab 主程序和开始菜单快捷方式" Main
  SectionIn RO
  !insertmacro CheckRunning
  SetOutPath "$INSTDIR"
  File "build/Grab.exe"
  ; Migrate only an existing registered installation at this location.
  ReadRegStr $1 HKCU "${REGKEY}" "InstallLocation"
  ${If} $1 == "$INSTDIR"
    ClearErrors
    Delete "$INSTDIR\JieTu.exe"
    IfErrors 0 +3
      MessageBox MB_ICONSTOP "请退出旧版即截后重新安装。" /SD IDOK
      Abort
    ReadRegStr $2 HKCU "${REGKEY}" "StartMenuLink"
    ${If} $2 == "$SMPROGRAMS\即截.lnk"
      Delete "$SMPROGRAMS\即截.lnk"
    ${EndIf}
    ReadRegStr $2 HKCU "${REGKEY}" "DesktopLink"
    ${If} $2 == "$DESKTOP\即截.lnk"
      Delete "$DESKTOP\即截.lnk"
      DeleteRegValue HKCU "${REGKEY}" "DesktopLink"
    ${EndIf}
  ${EndIf}
  ReadRegStr $0 HKCU "${REGKEY}" "UninstallString"
  ${If} $0 == '"$INSTDIR\Uninstall.exe"'
    ClearErrors
    Delete "$INSTDIR\Uninstall.exe"
    IfErrors 0 +3
      MessageBox MB_ICONSTOP "无法移除旧版卸载程序，请关闭后重试。" /SD IDOK
      Abort
  ${EndIf}
  ClearErrors
  CreateShortcut "$SMPROGRAMS\Grab.lnk" "$INSTDIR\Grab.exe"
  IfErrors +2
  WriteRegStr HKCU "${REGKEY}" "StartMenuLink" "$SMPROGRAMS\Grab.lnk"
  WriteRegStr HKCU "${REGKEY}" "DisplayName" "Grab"
  WriteRegStr HKCU "${REGKEY}" "DisplayVersion" "1.1.2"
  WriteRegStr HKCU "${REGKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${REGKEY}" "DisplayIcon" "$INSTDIR\Grab.exe"
  WriteRegStr HKCU "${REGKEY}" "UninstallString" '"$INSTDIR\Grab.exe" --uninstall'
  WriteRegDWORD HKCU "${REGKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${REGKEY}" "NoRepair" 1
SectionEnd
Section "创建桌面快捷方式" Desktop
  ClearErrors
  CreateShortcut "$DESKTOP\Grab.lnk" "$INSTDIR\Grab.exe"
  IfErrors +2
  WriteRegStr HKCU "${REGKEY}" "DesktopLink" "$DESKTOP\Grab.lnk"
SectionEnd
!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${Main} "安装到当前用户的本地应用目录。"
  !insertmacro MUI_DESCRIPTION_TEXT ${Desktop} "在桌面添加 Grab 启动图标。"
!insertmacro MUI_FUNCTION_DESCRIPTION_END
