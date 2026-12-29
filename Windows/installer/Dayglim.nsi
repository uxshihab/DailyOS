; Installs Dayglim for the person signed in, so Windows doesn't ask for an administrator.
; makensis -DVERSION=1.1.1 -DFILES=folder -DOUT=Dayglim-Setup.exe Dayglim.nsi
;
; Dayglim-Setup.exe /S            installs without asking
; Dayglim-Setup.exe /S /RESTART   the same, then opens Dayglim: how the app updates itself

Unicode true
ManifestDPIAware true
RequestExecutionLevel user
SetCompressor /SOLID lzma
!include MUI2.nsh
!include FileFunc.nsh
!include LogicLib.nsh
!include x64.nsh

!define UNINSTALL "Software\Microsoft\Windows\CurrentVersion\Uninstall\Dayglim"
!define RUN "Software\Microsoft\Windows\CurrentVersion\Run"
Name "Dayglim"
OutFile "${OUT}"
InstallDir "$LOCALAPPDATA\Programs\Dayglim"
BrandingText "Dayglim ${VERSION}"
VIProductVersion "${VERSION}.0"
VIAddVersionKey ProductName "Dayglim"
VIAddVersionKey FileDescription "Dayglim Setup"
VIAddVersionKey FileVersion "${VERSION}"
VIAddVersionKey ProductVersion "${VERSION}"
VIAddVersionKey LegalCopyright "© 2026 Dayglim"

!define MUI_ICON "..\src\Dayglim\Assets\Dayglim.ico"
!define MUI_UNICON "..\src\Dayglim\Assets\Dayglim.ico"
!define MUI_WELCOMEPAGE_TITLE "Welcome to Dayglim"
!define MUI_WELCOMEPAGE_TEXT "Gentle reminders and habits for a healthier day at your PC.$\r$\n$\r$\nDayglim is installed for you only, and everything it knows stays on this PC.$\r$\n$\r$\nClick Install to continue."
!define MUI_FINISHPAGE_RUN "$INSTDIR\Dayglim.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Open Dayglim"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "Dayglim needs a 64-bit version of Windows 10 or 11." /SD IDOK
    Abort
  ${EndIf}
  ; Always our own folder, since it's emptied before installing and when uninstalling.
  StrCpy $INSTDIR "$LOCALAPPDATA\Programs\Dayglim"
FunctionEnd

Function un.onInit
  StrCpy $INSTDIR "$LOCALAPPDATA\Programs\Dayglim"
FunctionEnd

; Asks the app in $2 to quit, and waits until its files can be replaced.
!macro CloseApp un
Function ${un}CloseApp
  ${IfNot} ${FileExists} "$2"
    Return
  ${EndIf}
  ExecWait '"$2" --quit'
  StrCpy $0 0
  retry:
    ClearErrors
    FileOpen $1 "$2" a
    ${IfNot} ${Errors}
      FileClose $1
      Return
    ${EndIf}
    Sleep 250
    IntOp $0 $0 + 1
    IntCmp $0 60 0 retry
  MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "Dayglim is still open. Quit it from its icon next to the clock, then click Retry." /SD IDCANCEL IDCANCEL give_up
  StrCpy $0 0
  Goto retry
  give_up:
  SetErrorLevel 2
  Quit
FunctionEnd
!macroend
!insertmacro CloseApp ""
!insertmacro CloseApp "un."

; Before 1.3.0 the app was called DailyOS. That copy goes, and Dayglim opens at sign-in if it did.
; Its data stays: the app takes it along when it first opens.
Function RemoveOldName
  StrCpy $2 "$LOCALAPPDATA\Programs\DailyOS\DailyOS.exe"
  Call CloseApp
  RMDir /r "$LOCALAPPDATA\Programs\DailyOS"
  Delete "$SMPROGRAMS\DailyOS.lnk"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\DailyOS"
  ReadRegStr $1 HKCU "${RUN}" "DailyOS"
  ${If} $1 != ""
    WriteRegStr HKCU "${RUN}" "Dayglim" '"$INSTDIR\Dayglim.exe" --minimized'
    DeleteRegValue HKCU "${RUN}" "DailyOS"
  ${EndIf}
FunctionEnd

Section
  SetShellVarContext current
  StrCpy $2 "$INSTDIR\Dayglim.exe"
  Call CloseApp
  Call RemoveOldName
  ; Everything in the program's folder is ours; data lives in AppData\Roaming\Dayglim.
  RMDir /r "$INSTDIR"
  SetOutPath "$INSTDIR"
  File /r /x *.pdb "${FILES}\*.*"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortCut "$SMPROGRAMS\Dayglim.lnk" "$INSTDIR\Dayglim.exe"

  WriteRegStr HKCU "${UNINSTALL}" "DisplayName" "Dayglim"
  WriteRegStr HKCU "${UNINSTALL}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTALL}" "DisplayIcon" "$INSTDIR\Dayglim.exe"
  WriteRegStr HKCU "${UNINSTALL}" "Publisher" "Dayglim"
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
    Exec '"$INSTDIR\Dayglim.exe"'
  ${EndIf}
SectionEnd

Section Uninstall
  SetShellVarContext current
  StrCpy $2 "$INSTDIR\Dayglim.exe"
  Call un.CloseApp
  Delete "$SMPROGRAMS\Dayglim.lnk"
  DeleteRegValue HKCU "${RUN}" "Dayglim"
  DeleteRegKey HKCU "${UNINSTALL}"
  RMDir /r "$INSTDIR"
  MessageBox MB_YESNO|MB_DEFBUTTON2|MB_ICONQUESTION "Also delete your reminders, habits, history and automatic backups?$\r$\n$\r$\nChoose No if you may install Dayglim again." /SD IDNO IDNO keep
  RMDir /r "$APPDATA\Dayglim"
  keep:
SectionEnd
