Quotio Desktop · Windows x64

简体中文

推荐使用 Windows 11 x64。安装向导提供简体中文和英文，应用界面沿用项目原文。
安装版从开始菜单打开 Quotio 设置。便携版请先完整解压到可写目录，
再运行 quotio-desktop.exe。程序默认驻留在任务栏托盘，可从隐藏图标中找到。
如需直接进入设置，可在快捷方式的目标末尾追加空格和 --show-settings。

关闭设置窗口后，程序仍在托盘运行。升级或卸载前请先从托盘退出。
升级前请备份数据，避免同一时间运行安装版和便携版。两者会共享用户数据。
卸载可通过 Windows 设置中的“应用”完成，用户配置和账户数据会保留。

此本地构建的安装包默认未进行 Authenticode 代码签名。
Windows 可能显示未知发布者提示。请从可信来源获取并核对 SHA-256。
应用内更新沿用上游 nguyenphutrong/quotio 的渠道和签名验证。

English

Windows 11 x64 is recommended. Open Quotio from the Start menu for settings.
For the portable version, extract all files to a writable folder and run
quotio-desktop.exe. It starts in the notification area. Use the tray icon
or pass --show-settings to open settings.

Closing settings keeps the tray app running. Quit from the tray before
upgrading or uninstalling and back up your data first. The installed and
portable editions share user data. Run only one copy at a time.
Uninstall from Windows Settings > Apps. User settings and accounts are kept.

This local build is unsigned unless signed separately. Windows may show an unknown publisher
warning. Verify the SHA-256 checksum using a trusted copy of the manifest.
In-app updates use the upstream nguyenphutrong/quotio channel and signature
verification. The setup wizard was built with Inno Setup.

Source  https://github.com/nguyenphutrong/quotio
License  See LICENSE.txt, Inter-OFL.txt and THIRD-PARTY-NOTICES.txt.
