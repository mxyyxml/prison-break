; DEADLOCK: THE ESCAPE — Windows installer (NSIS 3)
; Build: makensis tools/build/installer.nsi   (run from the repository root after exporting build/windows)
Unicode true
SetCompressor /SOLID lzma
!include "MUI2.nsh"

!define NAME "DEADLOCK The Escape"
!define EXE "DeadlockTheEscape.exe"
!define VERSION "1.1.0"
!define UNINST_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\DeadlockTheEscape"

Name "DEADLOCK: The Escape"
OutFile "..\..\build\DeadlockTheEscape-Setup-${VERSION}.exe"
InstallDir "$PROGRAMFILES64\${NAME}"
InstallDirRegKey HKLM "Software\DeadlockTheEscape" "InstallDir"
RequestExecutionLevel admin
BrandingText "DEADLOCK: The Escape ${VERSION}"
VIProductVersion "1.0.0.0"
VIAddVersionKey "ProductName" "DEADLOCK: The Escape"
VIAddVersionKey "FileDescription" "DEADLOCK: The Escape installer"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "(c) 2026"

!define MUI_ICON "..\..\game\assets\ui\icon.ico"
!define MUI_UNICON "..\..\game\assets\ui\icon.ico"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "DEADLOCK: The Escape"
!define MUI_WELCOMEPAGE_TEXT "Malik Carter didn't kill anyone. Now he has to get out.$\r$\n$\r$\nThis will install DEADLOCK: The Escape on your computer.$\r$\n$\r$\nRequirements: Windows 10/11 64-bit, a Vulkan-capable GPU (GTX 1060 / RX 580 or better recommended)."
!define MUI_FINISHPAGE_RUN "$INSTDIR\${EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "Play DEADLOCK: The Escape"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Section "Game" SecGame
  SectionIn RO
  SetOutPath "$INSTDIR"
  File "..\..\build\windows\DeadlockTheEscape.exe"
  File "..\..\build\windows\DeadlockTheEscape.pck"
  File "..\..\build\windows\chars_*.pck"
  File "..\..\README.md"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateDirectory "$SMPROGRAMS\${NAME}"
  CreateShortcut "$SMPROGRAMS\${NAME}\DEADLOCK - The Escape.lnk" "$INSTDIR\${EXE}"
  CreateShortcut "$SMPROGRAMS\${NAME}\Uninstall.lnk" "$INSTDIR\Uninstall.exe"
  CreateShortcut "$DESKTOP\DEADLOCK - The Escape.lnk" "$INSTDIR\${EXE}"
  WriteRegStr HKLM "Software\DeadlockTheEscape" "InstallDir" "$INSTDIR"
  WriteRegStr HKLM "${UNINST_KEY}" "DisplayName" "DEADLOCK: The Escape"
  WriteRegStr HKLM "${UNINST_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKLM "${UNINST_KEY}" "DisplayIcon" "$INSTDIR\${EXE}"
  WriteRegStr HKLM "${UNINST_KEY}" "UninstallString" "$\"$INSTDIR\Uninstall.exe$\""
  WriteRegStr HKLM "${UNINST_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegDWORD HKLM "${UNINST_KEY}" "NoModify" 1
  WriteRegDWORD HKLM "${UNINST_KEY}" "NoRepair" 1
SectionEnd

Section "Uninstall"
  Delete "$INSTDIR\DeadlockTheEscape.exe"
  Delete "$INSTDIR\DeadlockTheEscape.pck"
  Delete "$INSTDIR\chars_*.pck"
  Delete "$INSTDIR\README.md"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\${NAME}\DEADLOCK - The Escape.lnk"
  Delete "$SMPROGRAMS\${NAME}\Uninstall.lnk"
  RMDir "$SMPROGRAMS\${NAME}"
  Delete "$DESKTOP\DEADLOCK - The Escape.lnk"
  DeleteRegKey HKLM "${UNINST_KEY}"
  DeleteRegKey HKLM "Software\DeadlockTheEscape"
  ; save games live in %APPDATA%\DeadlockTheEscape and are kept on purpose
SectionEnd
