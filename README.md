# XiXiの右键菜单管理器

一个给 Windows 11 / Windows 10 用的右键菜单管理工具。界面做了简化，默认只显示当前用户常用菜单项；英文菜单名会转成中文，并带大白话说明。

## 下载 Release

- 最新版本：**v1.0.0**
- Release 页面：https://github.com/NiUKinGDoM/xixi-context-menu-manager/releases/tag/v1.0.0
- 直接下载 EXE：https://github.com/NiUKinGDoM/xixi-context-menu-manager/releases/download/v1.0.0/XiXi-ContextMenuManager.exe

EXE 是单文件，双击即可运行。启动时 Windows 会弹一次 UAC，点“是”即可获得管理员权限；不需要在程序里再手动提权。

## 主要功能

- **菜单风格切换**：一键切换 Win10 经典右键菜单 / Win11 新菜单，切换后点“重启生效”。
- **菜单项管理**：新增、编辑、删除、隐藏 / 显示右键菜单项。
- **覆盖范围**：桌面空白处、文件夹、所有文件、快捷方式、可执行文件、驱动器，以及对应的 Shell 扩展处理器。
- **一键清理**：隐藏常见第三方冗余菜单，例如小米互传、微信输入法隔空传送、WPS、夸克、QQ音乐、ArmouryCrate 等。
- **安全可恢复**：任何改动前都会自动备份到 `%LOCALAPPDATA%\ContextMenuManager\backups`；隐藏的项目都能恢复，也可以用备份还原。
- **新手友好**：英文名称自动映射为中文，列表带“说明”列，工具栏有“说明”按钮解释术语。

## 基本用法

1. 双击 `XiXi-ContextMenuManager.exe`，在 UAC 弹窗点“是”。
2. 顶部两个按钮切换 Win10 / Win11 菜单风格；切换后点“重启生效”。
3. 用“位置”下拉框选择查看范围，默认是“常用（推荐）”。
4. 在列表里选中一项，再点底部按钮操作：
   - **隐藏/显示**：可逆，推荐优先用这个。
   - **删除**：直接移除注册表键，操作前会自动备份。
   - **一键清理 / 恢复显示**：批量隐藏或恢复常见冗余项。
   - **备份 / 恢复备份**：手动备份或还原注册表设置。
5. 勾选“显示系统项”可查看 Windows 自带菜单；勾选“详细”可显示命令、注册表键等技术信息。

## 仓库内容

- `ContextMenuManager.ps1`：主程序，PowerShell + WinForms 实现。
- `launcher.py`：PyInstaller 启动器，负责调用 PowerShell 脚本。
- `make_icon.py`：生成程序图标的脚本。
- `XiXiMenuManager.ico` / `XiXiMenuManager_icon.png`：图标资源。
- `XiXiMenuManager.spec`：PyInstaller 打包配置。

## 从源码打包

需要 Python 3.13 和 PyInstaller：

```bash
pip install pyinstaller pillow
python make_icon.py
python -m PyInstaller --onefile --noconsole --clean --noconfirm --uac-admin \
  --name XiXiMenuManager \
  --icon XiXiMenuManager.ico \
  --add-data "ContextMenuManager.ps1;." \
  --add-data "XiXiMenuManager.ico;." \
  launcher.py
```

生成的 EXE 在 `dist/XiXiMenuManager.exe`。`--uac-admin` 会让 EXE 启动时自动请求管理员权限。
