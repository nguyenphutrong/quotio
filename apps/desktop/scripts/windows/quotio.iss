; Compile through release.py. Use the same ID for all upgrades of this build.
[Setup]
AppId={{829FA838-B12E-464A-9225-D112B400DA9D}
AppName=Quotio
AppVersion={#AppVersion}
AppVerName=Quotio {#AppVersion}
AppPublisher=Quotio contributors
AppPublisherURL=https://github.com/nguyenphutrong/quotio
AppCopyright=Copyright (c) 2025 Trong Nguyen
VersionInfoVersion={#FileVersion}
VersionInfoDescription=Quotio Desktop Setup (x64)
VersionInfoProductName=Quotio
VersionInfoCompany=Quotio contributors
DefaultDirName={localappdata}\Programs\Quotio
PrivilegesRequired=lowest
ArchitecturesAllowed=x64os
ArchitecturesInstallIn64BitMode=x64os
MinVersion=10.0
DisableProgramGroupPage=yes
DisableDirPage=auto
WizardStyle=modern
SetupIconFile={#Payload}\quotio.ico
UninstallDisplayIcon={app}\quotio-desktop.exe
UninstallDisplayName=Quotio {#AppVersion} (x64)
OutputBaseFilename=Quotio-{#AppVersion}-Windows-x64-Setup
Compression=lzma2/max
SolidCompression=yes
CloseApplications=yes
RestartApplications=no
ChangesAssociations=no
SetupLogging=no
UsePreviousLanguage=yes
ShowLanguageDialog=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "zhcn"; MessagesFile: "{#ChineseFile}"

[CustomMessages]
english.OpenQuotio=Open Quotio settings
zhcn.OpenQuotio=打开 Quotio 设置
english.CloseQuotio=Quit Quotio from the system tray before uninstalling.
zhcn.CloseQuotio=请先从任务栏托盘退出 Quotio，再重新卸载。

[Messages]
english.FinishedLabel=Quotio is installed. Use its tray icon to check quotas, open settings, or quit.
zhcn.FinishedLabel=Quotio 已安装完成。可通过任务栏托盘图标查看额度、打开设置或退出程序。

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#Payload}\quotio-desktop.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Payload}\*.dll"; DestDir: "{app}"; Flags: skipifsourcedoesntexist
Source: "{#Payload}\*.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{userprograms}\Quotio"; Filename: "{app}\quotio-desktop.exe"; Parameters: "--show-settings"; WorkingDir: "{app}"
Name: "{userdesktop}\Quotio"; Filename: "{app}\quotio-desktop.exe"; Parameters: "--show-settings"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\quotio-desktop.exe"; Parameters: "--show-settings"; WorkingDir: "{app}"; Description: "{cm:OpenQuotio}"; Flags: postinstall nowait skipifsilent

[Code]
function InitializeUninstall(): Boolean;
var
  Exe: String;
  Stream: TFileStream;
begin
  Exe := ExpandConstant('{app}\quotio-desktop.exe');
  Result := True;
  if not FileExists(Exe) then exit;
  try
    Stream := TFileStream.Create(Exe, fmOpenReadWrite or fmShareDenyNone);
    Stream.Free;
  except
    Result := False;
    SuppressibleMsgBox(CustomMessage('CloseQuotio'), mbError, MB_OK, IDOK);
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  AutoStart, Exe, Key: String;
begin
  if CurUninstallStep <> usUninstall then exit;
  Key := 'Software\Microsoft\Windows\CurrentVersion\Run';
  Exe := ExpandConstant('{app}\quotio-desktop.exe');
  if RegQueryStringValue(HKCU, Key, 'Quotio', AutoStart) then
    if (CompareText(AutoStart, '"' + Exe + '"') = 0) or (CompareText(AutoStart, Exe) = 0) then
      RegDeleteValue(HKCU, Key, 'Quotio');
end;
