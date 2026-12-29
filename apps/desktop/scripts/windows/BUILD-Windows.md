# Build the Quotio Windows x64 installer

The scripts in `apps/desktop/scripts/windows` package the existing desktop and CLI sources using their locked dependencies. The desktop version is read from `apps/desktop/Cargo.toml`. This is a local, full desktop build, not the restricted core Preview described in [PACKAGING.md](../../PACKAGING.md). It does not publish a release, change the app's update channel, or enable application localization.

## Requirements

Use Windows x64 with Rust stable (MSVC target), Visual Studio 2022 C++ Build Tools, Windows 11 SDK, Python 3.11 or newer, and Pillow. Ensure Cargo and Python are on PATH. A short checkout path is recommended.

The packaging scripts were verified with Rust 1.101.0, MSVC 14.44, Windows SDK 10.0.26100.0, Python 3.12.7, Pillow 10.4.0, and Inno Setup 6.7.3. The script uses the Windows SDK resource compiler to attach the application icon and version information. It copies only the required MSVC redistributable DLLs from Visual Studio's redistributable directory, following the executable's import table.

## Build local distribution files

From the repository root, run the commands below in PowerShell. Choose a new output directory. The compiler and translation are packaging inputs only and are not installed on user machines.

```powershell
$ErrorActionPreference = 'Stop'
$tools = '.\apps\desktop\target\pack-tools'
New-Item -ItemType Directory -Path $tools -Force | Out-Null
$compiler = Join-Path $tools 'inno.nupkg'
$zh = Join-Path $tools 'ChineseSimplified.isl'
Invoke-WebRequest 'https://api.nuget.org/v3-flatcontainer/tools.innosetup/6.7.3/tools.innosetup.6.7.3.nupkg' -OutFile $compiler
Invoke-WebRequest 'https://raw.githubusercontent.com/jrsoftware/issrc/cbea1b6e3e14bf57f315abc1ef7b1af5c21bc744/Files/Languages/ChineseSimplified.isl' -OutFile $zh
if ((Get-FileHash $compiler).Hash -ne 'F780898E402FF80612CC8D9FCB8C6E02932BD1CB4C900FFDAA31F9341CFB49F4') { throw 'Unexpected compiler package' }
if ((Get-FileHash $zh).Hash -ne 'E0B0B350E2245F3C5E65586DFE43D574F6E7F06F2261149ABA284954B3FC9A8D') { throw 'Unexpected translation file' }
python -m zipfile -e $compiler "$tools\inno"
if ($LASTEXITCODE) { throw 'Could not extract compiler' }
$iscc = Join-Path $tools 'inno\tools\ISCC.exe'
if ((Get-AuthenticodeSignature $iscc).Status -ne 'Valid') { throw 'Check Inno Setup signature' }
python .\apps\desktop\scripts\windows\release.py --iscc $iscc --chinese $zh --output .\dist\windows-x64
if ($LASTEXITCODE) { throw 'Build failed' }
```

The resulting Setup.exe provides English and Simplified Chinese installer wizards, per-user installation, a Start menu shortcut, optional desktop icon, and an uninstaller. The portable ZIP contains the same application and runtime files. SHA256SUMS.txt uses the standard sha256sum format and must be regenerated after signing or repackaging.

## Verify before distributing

1. Install on a clean Windows x64 test machine. Confirm the Start menu shortcut opens Settings and the notification-area icon opens the quota panel. Use the fixture below to inspect the interface without starting the live host or account services. Quit the application from the tray after testing.

   ```powershell
   & "$env:LOCALAPPDATA\Programs\Quotio\quotio-desktop.exe" --fixture .\apps\desktop\fixtures\design-snapshot.json --show-settings
   ```

2. Confirm upgrade and uninstallation using the same Inno Setup application ID. Back up user data before upgrading; the installer does not remove account data, usage records, or preferences. Do not run installed and portable versions against the same store simultaneously.
3. The script generates unsigned local files. Authenticode signing for distribution is a separate release step: sign the staged executable before producing the installer and ZIP, then sign the installer and regenerate the checksums. Use an authorized certificate; do not commit signing credentials.
4. The existing signed upstream update channel is unchanged. The installer is not an in-app update payload. Follow [PACKAGING.md](../../PACKAGING.md) and the project's release policy before distributing builds. Validate real-account flows, upgrades and recovery on a clean target machine separately.

Build tools: [Tools.InnoSetup](https://www.nuget.org/packages/Tools.InnoSetup/6.7.3) and [Inno Setup official translations](https://jrsoftware.org/inno-setup/translations).
