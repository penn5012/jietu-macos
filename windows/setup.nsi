Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!define REGKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\JieTu"
Name "即截"
OutFile "../downloads/JieTu-Windows-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\JieTu"
RequestExecutionLevel user
SetCompressor /SOLID lzma
VIProductVersion "1.0.1.0"
VIAddVersionKey "ProductName" "即截"
VIAddVersionKey "FileDescription" "即截 Windows 安装程序"
VIAddVersionKey "FileVersion" "1.0.1"
VIAddVersionKey "LegalCopyright" "即截"
!define MUI_ICON "JieTu.ico"
!define MUI_UNICON "JieTu.ico"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TEXT "安装后，按 Ctrl + Alt + A 即可截图。右键任务栏通知区域的即截图标可更改快捷键。$\r$\n$\r$\n如已运行即截，请先从托盘菜单退出。"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\JieTu.exe"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

!macro CheckRunning
retry:
  System::Call 'kernel32::OpenMutexW(i 0x100000, i 0, w "Local\JieTuScreenshot") p.r0'
  ${If} $0 != 0
    System::Call 'kernel32::CloseHandle(p r0)'
    MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "请右键任务栏通知区域的即截图标，选择「退出即截」，然后重试。" /SD IDCANCEL IDRETRY retry
    Abort
  ${EndIf}
!macroend

Section "即截主程序和开始菜单快捷方式" Main
  SectionIn RO
  !insertmacro CheckRunning
  SetOutPath "$INSTDIR"
  File "build/JieTu.exe"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\即截.lnk" "$INSTDIR\JieTu.exe"
  WriteRegStr HKCU "${REGKEY}" "DisplayName" "即截"
  WriteRegStr HKCU "${REGKEY}" "DisplayVersion" "1.0.1"
  WriteRegStr HKCU "${REGKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${REGKEY}" "DisplayIcon" "$INSTDIR\JieTu.exe"
  WriteRegStr HKCU "${REGKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegDWORD HKCU "${REGKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${REGKEY}" "NoRepair" 1
SectionEnd
Section "创建桌面快捷方式" Desktop
  CreateShortcut "$DESKTOP\即截.lnk" "$INSTDIR\JieTu.exe"
SectionEnd
!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${Main} "安装到当前用户的本地应用目录。"
  !insertmacro MUI_DESCRIPTION_TEXT ${Desktop} "在桌面添加即截启动图标。"
!insertmacro MUI_FUNCTION_DESCRIPTION_END
Section "Uninstall"
  !insertmacro CheckRunning
  ClearErrors
  Delete "$INSTDIR\JieTu.exe"
  IfErrors 0 +3
    MessageBox MB_ICONSTOP "无法移除即截。请退出程序后重新卸载。" /SD IDOK
    Abort
  Delete "$SMPROGRAMS\即截.lnk"
  Delete "$DESKTOP\即截.lnk"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${REGKEY}"
SectionEnd
