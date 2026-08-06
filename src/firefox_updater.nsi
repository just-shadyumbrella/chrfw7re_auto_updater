!include MUI2.nsh
!include x64.nsh
!include StrFunc.nsh
!include FileFunc.nsh
!include LogicLib.nsh

!define NAME "Firefox-for-windows-7"
!define BetaSources "https://api.github.com/repos/e3kskoy7wqk/Firefox-for-windows-7/releases"
!define ReleaseSources "${BetaSources}/latest"

Name ${NAME}
BrandingText " "
OutFile "..\out\firefox_updater.exe"
Icon updater.ico
RequestExecutionLevel highest
SetCompressor /SOLID lzma
AutoCloseWindow true

# Just user /S as silent updater
!define MUI_ICON firefox_installer.ico
!define MUI_ABORTWARNING
!define MUI_PAGE_CUSTOMFUNCTION_SHOW InstFilesShow
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_LANGUAGE English

Function InstFilesShow
	GetDlgItem $0 $HWNDPARENT 2
	EnableWindow $0 1
FunctionEnd

Var CommandArgs
Var FirefoxInstallPath
Var BinaryVersion
Var Lang
Var Version
Var Channel
Var Sources
Var Prefix
Var TargetInstaller
Var Index
Var BrowserDownloadUrl

${StrStr}
${StrTrimNewLines}

!macro jq File Query Output Return
	; DetailPrint 'jq -r "${Query}" ${File}'
	nsExec::ExecToStack /OEM 'jq -r "${Query}" ${File}'
	Pop ${Return}
	Pop ${Output}
	${StrTrimNewLines} ${Output} ${Output}
	; nsExec::ExecToLog /OEM 'jq -r "${Query}" ${File}'
!macroend

Section
	w7tbp::Start
	InitPluginsDir
	SetOutPath $PLUGINSDIR

	${If} ${RunningX64}
		StrCpy $FirefoxInstallPath "$PROGRAMFILES64\Mozilla Developer Preview\firefox.exe"
		StrCpy $TargetInstaller "win64.installer.exe"
	${Else}
		StrCpy $FirefoxInstallPath "$PROGRAMFILES32\Mozilla Developer Preview\firefox.exe"
		StrCpy $TargetInstaller "win32.installer.exe"
	${EndIf}

	${GetFileVersion} $FirefoxInstallPath $BinaryVersion
	IfErrors +2
	DetailPrint "Installed Version: $BinaryVersion"

	File ..\bin\aria2.conf
	File ..\bin\aria2c.exe
	File ..\bin\curl.exe
	File ..\bin\jq.exe

	${GetParameters} $CommandArgs
	${GetOptions} "$CommandArgs" "/channel=" $Channel

	${If} $Channel == "alpha"
		DetailPrint "Channel: Alpha"
		StrCpy $Sources "${BetaSources}"
	${Else}
		DetailPrint "Channel: Release"
		StrCpy $Sources "${ReleaseSources}"
	${EndIf}

	DetailPrint "Fetching: $Sources"
	nsExec::ExecToStack /OEM "aria2c.exe --conf-path=aria2.conf $Sources -o sources.json"
	Pop $R0
	Pop $R1

	${If} $R0 != 0
		${GetOptions} "$CommandArgs" "/S" $R0

		${IfNot} ${Errors}
			Goto Finish
		${EndIf}

		${If} $R1 != ""
			MessageBox MB_ICONSTOP $R1
		${EndIf}

		nsExec::Exec "curl $Sources -o sources.json"
		!insertmacro jq "sources.json" ".message" $R0 $R1
		MessageBox MB_ICONSTOP $R0
		Goto Finish
	${EndIf}

	${If} $Channel == "alpha"
		StrCpy $Prefix ".[0]"
	${Else}
		StrCpy $Prefix ""
	${EndIf}

	!insertmacro jq "sources.json" "$Prefix.tag_name" $Version $R1

	${StrStr} $0 $BinaryVersion $Version

	${If} $0 != ""
		DetailPrint "${NAME} is up to date."
		${GetOptions} "$CommandArgs" "/force" $R0

		${If} ${Errors}
			Goto Finish
		${EndIf}
	${EndIf}

	System::Call "kernel32::GetLocaleInfo(i $LANGUAGE, i 0x0000005c, t .r0, i ${NSIS_MAX_STRLEN}) i"
	StrCpy $Lang $0
	StrCpy $TargetInstaller "$Lang.$TargetInstaller"

	StrCpy $Index 0

	${Do}
		!insertmacro jq "sources.json" "$Prefix.assets[$Index].browser_download_url | select( . != null )" \
			$BrowserDownloadUrl $R1

		${StrStr} $0 $BrowserDownloadUrl $TargetInstaller

		${If} $0 != ""
			${Break}
		${EndIf}

		IntOp $Index $Index + 1
	${LoopUntil} $BrowserDownloadUrl == ""

	DetailPrint $BrowserDownloadUrl
	; ExecWait "explorer.exe ."

	DetailPrint "Downloading update..."
	nsExec::Exec "aria2c.exe --conf-path=aria2.conf $BrowserDownloadUrl -o update.exe"

	${GetOptions} "$CommandArgs" "/force" $R0

	${IfNot} ${Errors}
		DetailPrint "TODO Forced install: Removing current Firefox installation..."
		${GetOptions} "$CommandArgs" "/clearuserdata" $R1

		${IfNot} ${Errors}
			DetailPrint "Forced install: With user data..."
			RMDir /r "$APPDATA\Mozilla\Firefox"
			RMDir /r "$LOCALAPPDATA\Mozilla\Firefox"
		${EndIf}

		; ${If} ${RunningX64}
		; ReadRegStr $R0 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${AppName} (x64 $Lang)" "UninstallString"
		; ${Else}
		; ReadRegStr $R0 HKLM "Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\${AppName} (x86 $Lang)"  ;		"UninstallString"
		; ${EndIf}
		; 
		; nsExec::Exec "$R0 --force-uninstall$R1"
	${EndIf}

	Sleep 10000
	DetailPrint "Installing update..."
	nsExec::Exec "update.exe /silent"

	Finish:
	GetDlgItem $0 $HWNDPARENT 1
	EnableWindow $0 1
	GetDlgItem $0 $HWNDPARENT 2
	EnableWindow $0 0
	Sleep 1000
	DetailPrint "Auto close in 3..."
	Sleep 1000
	DetailPrint "Auto close in 2..."
	Sleep 1000
	DetailPrint "Auto close in 1..."
	Sleep 1000
SectionEnd
