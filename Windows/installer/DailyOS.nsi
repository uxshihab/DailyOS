; Installs DailyOS for the person signed in, so Windows doesn't ask for an administrator.
; makensis -DVERSION=1.1.1 -DFILES=folder -DOUT=DailyOS-Setup.exe DailyOS.nsi
;
; DailyOS-Setup.exe /S            installs without asking
; DailyOS-Setup.exe /S /RESTART   the same, then opens DailyOS: how the app updates itself

Unicode true
ManifestDPIAware true
RequestExecutionLevel user
SetCompressor /SOLID lzma
!include MUI2.nsh
!include FileFunc.nsh
!include LogicLib.nsh
!include x64.nsh

!define UNINSTALL "Software\Microsoft\Windows\CurrentVersion\Uninstall\DailyOS"
Name "DailyOS"
OutFile "${OUT}"
InstallDir "$LOCALAPPDATA\Programs\DailyOS"
BrandingText "DailyOS ${VERSION}"
VIProductVersion "${VERSION}.0"
VIAddVersionKey ProductName "DailyOS"
VIAddVersionKey FileDescription "DailyOS Setup"
VIAddVersionKey FileVersion "${VERSION}"
VIAddVersionKey ProductVersion "${VERSION}"
VIAddVersionKey LegalCopyright "© 2026 DailyOS"

!define MUI_ICON "..\src\DailyOS\Assets\DailyOS.ico"
!define MUI_UNICON "..\src\DailyOS\Assets\DailyOS.ico"
!define MUI_WELCOMEPAGE_TITLE "Welcome to DailyOS"
!define MUI_WELCOMEPAGE_TEXT "Gentle reminders and habits for a healthier day at your PC.$\r$\n$\r$\nDailyOS is installed for you only, and everything it knows stays on this PC.$\r$\n$\r$\nClick Install to continue."
!define MUI_FINISHPAGE_RUN "$INSTDIR\DailyOS.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Open DailyOS"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "DailyOS needs a 64-bit version of Windows 10 or 11." /SD IDOK
    Abort
  ${EndIf}
  ; Always our own folder, since it's emptied before installing and when uninstalling.
  StrCpy $INSTDIR "$LOCALAPPDATA\Programs\DailyOS"
FunctionEnd

Function un.onInit
  StrCpy $INSTDIR "$LOCALAPPDATA\Programs\DailyOS"
FunctionEnd

; Asks a running DailyOS to quit, and waits until its files can be replaced.
!macro CloseApp un
Function ${un}CloseApp
  ${IfNot} ${FileExists} "$INSTDIR\DailyOS.exe"
    Return
  ${EndIf}
  ExecWait '"$INSTDIR\DailyOS.exe" --quit'
  StrCpy $0 0
  retry:
    ClearErrors
    FileOpen $1 "$INSTDIR\DailyOS.exe" a
    ${IfNot} ${Errors}
      FileClose $1
      Return
    ${EndIf}
    Sleep 250
    IntOp $0 $0 + 1
    IntCmp $0 60 0 retry
  MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "DailyOS is still open. Quit it from its icon next to the clock, then click Retry." /SD IDCANCEL IDCANCEL give_up
  StrCpy $0 0
  Goto retry
  give_up:
  SetErrorLevel 2
  Quit
FunctionEnd
!macroend
!insertmacro CloseApp ""
!insertmacro CloseApp "un."

Section
  SetShellVarContext current
  Call CloseApp
  ; Everything in the program's folder is ours; data lives in AppData\Roaming\DailyOS.
  RMDir /r "$INSTDIR"
  SetOutPath "$INSTDIR"
  File /r /x *.pdb "${FILES}\*.*"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortCut "$SMPROGRAMS\DailyOS.lnk" "$INSTDIR\DailyOS.exe"

  WriteRegStr HKCU "${UNINSTALL}" "DisplayName" "DailyOS"
  WriteRegStr HKCU "${UNINSTALL}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTALL}" "DisplayIcon" "$INSTDIR\DailyOS.exe"
  WriteRegStr HKCU "${UNINSTALL}" "Publisher" "DailyOS"
  WriteRegStr HKCU "${UNINSTALL}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTALL}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${UNINSTALL}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNINSTALL}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL}" "NoRepair" 1
  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  WriteRegDWORD HKCU "${UNINSTALL}" "EstimatedSize" $0

  ${GetParameters} $0
  ClearErrors
  ${GetOptions} $0 "/RESTART" $1
  ${IfNot} ${Errors}
    Exec '"$INSTDIR\DailyOS.exe"'
  ${EndIf}
SectionEnd

Section Uninstall
  SetShellVarContext current
  Call un.CloseApp
  Delete "$SMPROGRAMS\DailyOS.lnk"
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "DailyOS"
  DeleteRegKey HKCU "${UNINSTALL}"
  RMDir /r "$INSTDIR"
  MessageBox MB_YESNO|MB_DEFBUTTON2|MB_ICONQUESTION "Also delete your reminders, habits, history and automatic backups?$\r$\n$\r$\nChoose No if you may install DailyOS again." /SD IDNO IDNO keep
  RMDir /r "$APPDATA\DailyOS"
  keep:
SectionEnd
