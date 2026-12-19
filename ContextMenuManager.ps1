param([switch]$SelfTest, [switch]$GuiTest)

$ErrorActionPreference = 'Stop'
$script:ScriptPath = if ($MyInvocation.MyCommand.Path) { $MyInvocation.MyCommand.Path } else { $PSCommandPath }
$script:BackupRoot  = Join-Path $env:LOCALAPPDATA 'ContextMenuManager\backups'

$script:Scopes = @(
    [pscustomobject]@{ Id='ALL'; Name='全部作用域（合并显示）'; Hive='HKCU'; Path=''; RegPath='' }
    [pscustomobject]@{ Id='CU_DESKTOP'; Name='桌面空白处（当前用户）'; Hive='HKCU'; Path='Software\Classes\Directory\Background\shell'; RegPath='HKCU\Software\Classes\Directory\Background\shell' }
    [pscustomobject]@{ Id='CU_FOLDER';  Name='文件夹 Directory（当前用户）'; Hive='HKCU'; Path='Software\Classes\Directory\shell'; RegPath='HKCU\Software\Classes\Directory\shell' }
    [pscustomobject]@{ Id='CU_FOLDERCLASS'; Name='文件夹类 Folder（当前用户）'; Hive='HKCU'; Path='Software\Classes\Folder\shell'; RegPath='HKCU\Software\Classes\Folder\shell' }
    [pscustomobject]@{ Id='CU_FILE';    Name='所有文件（当前用户）'; Hive='HKCU'; Path='Software\Classes\*\shell'; RegPath='HKCU\Software\Classes\*\shell' }
    [pscustomobject]@{ Id='CU_ALLFS';   Name='所有文件系统对象（当前用户）'; Hive='HKCU'; Path='Software\Classes\AllFilesystemObjects\shell'; RegPath='HKCU\Software\Classes\AllFilesystemObjects\shell' }
    [pscustomobject]@{ Id='CU_EXE';     Name='可执行文件 .exe（当前用户）'; Hive='HKCU'; Path='Software\Classes\SystemFileAssociations\.exe\shell'; RegPath='HKCU\Software\Classes\SystemFileAssociations\.exe\shell' }
    [pscustomobject]@{ Id='CU_LNK';     Name='快捷方式 .lnk（当前用户）'; Hive='HKCU'; Path='Software\Classes\lnkfile\shell'; RegPath='HKCU\Software\Classes\lnkfile\shell' }
    [pscustomobject]@{ Id='CU_DRIVE';   Name='磁盘驱动器（当前用户）'; Hive='HKCU'; Path='Software\Classes\Drive\shell'; RegPath='HKCU\Software\Classes\Drive\shell' }
    [pscustomobject]@{ Id='LM_DESKTOP'; Name='桌面空白处（系统级·需管理员）'; Hive='HKLM'; Path='Software\Classes\Directory\Background\shell'; RegPath='HKLM\SOFTWARE\Classes\Directory\Background\shell' }
    [pscustomobject]@{ Id='LM_FOLDER';  Name='文件夹 Directory（系统级·需管理员）'; Hive='HKLM'; Path='Software\Classes\Directory\shell'; RegPath='HKLM\SOFTWARE\Classes\Directory\shell' }
    [pscustomobject]@{ Id='LM_FOLDERCLASS'; Name='文件夹类 Folder（系统级·需管理员）'; Hive='HKLM'; Path='Software\Classes\Folder\shell'; RegPath='HKLM\SOFTWARE\Classes\Folder\shell' }
    [pscustomobject]@{ Id='LM_FILE';    Name='所有文件（系统级·需管理员）'; Hive='HKLM'; Path='Software\Classes\*\shell'; RegPath='HKLM\SOFTWARE\Classes\*\shell' }
    [pscustomobject]@{ Id='LM_ALLFS';   Name='所有文件系统对象（系统级·需管理员）'; Hive='HKLM'; Path='Software\Classes\AllFilesystemObjects\shell'; RegPath='HKLM\SOFTWARE\Classes\AllFilesystemObjects\shell' }
    [pscustomobject]@{ Id='LM_EXE';     Name='可执行文件 .exe（系统级·需管理员）'; Hive='HKLM'; Path='Software\Classes\SystemFileAssociations\.exe\shell'; RegPath='HKLM\SOFTWARE\Classes\SystemFileAssociations\.exe\shell' }
    [pscustomobject]@{ Id='LM_LNK';     Name='快捷方式 .lnk（系统级·需管理员）'; Hive='HKLM'; Path='Software\Classes\lnkfile\shell'; RegPath='HKLM\SOFTWARE\Classes\lnkfile\shell' }
    [pscustomobject]@{ Id='LM_DRIVE';   Name='磁盘驱动器（系统级·需管理员）'; Hive='HKLM'; Path='Software\Classes\Drive\shell'; RegPath='HKLM\SOFTWARE\Classes\Drive\shell' }
)

function Get-RealScopes {
    return @($script:Scopes | Where-Object { $_.Id -ne 'ALL' })
}

function Get-ShellExRelPath {
    param($Scope)
    $idx = $Scope.Path.LastIndexOf('\shell')
    if ($idx -ge 0) { return $Scope.Path.Substring(0, $idx) + '\ShellEx\ContextMenuHandlers' }
    return $Scope.Path + '\ShellEx\ContextMenuHandlers'
}

function Get-ShellExPath {
    param($Scope)
    $idx = $Scope.RegPath.LastIndexOf('\shell')
    if ($idx -ge 0) { return $Scope.RegPath.Substring(0, $idx) + '\ShellEx\ContextMenuHandlers' }
    return $Scope.RegPath + '\ShellEx\ContextMenuHandlers'
}

function Test-IsAdmin {
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-RegistryKey {
    param($Scope, [bool]$Writable = $false, [bool]$ShellEx = $false)
    $path = if ($ShellEx) { Get-ShellExRelPath $Scope } else { $Scope.Path }
    if ($Scope.Hive -eq 'HKCU') { $base = [Microsoft.Win32.Registry]::CurrentUser }
    else { $base = [Microsoft.Win32.Registry]::LocalMachine }
    return $base.OpenSubKey($path, $Writable)
}

function Ensure-RegistryKey {
    param($Scope, [bool]$ShellEx = $false)
    $path = if ($ShellEx) { Get-ShellExRelPath $Scope } else { $Scope.Path }
    if ($Scope.Hive -eq 'HKCU') { $base = [Microsoft.Win32.Registry]::CurrentUser }
    else { $base = [Microsoft.Win32.Registry]::LocalMachine }
    return $base.CreateSubKey($path)
}

function Convert-RegPathToProvider {
    param([string]$RegPath)
    if ($RegPath -like 'HKCU\*') { return 'Registry::HKEY_CURRENT_USER\' + $RegPath.Substring(5) }
    if ($RegPath -like 'HKLM\*') { return 'Registry::HKEY_LOCAL_MACHINE\' + $RegPath.Substring(5) }
    return $RegPath
}

function Rename-RegKey {
    param([string]$RegPath, [string]$NewName)
    Rename-Item -LiteralPath (Convert-RegPathToProvider $RegPath) -NewName $NewName -ErrorAction Stop
}

function Resolve-Label {
    param($Raw)
    if ([string]::IsNullOrWhiteSpace($Raw)) { return '(无名称)' }
    $map = @{
        '@shell32.dll,-8506'   = '在此处打开命令窗口'
        '@shell32.dll,-8508'   = '在此处打开 PowerShell 窗口'
        '@shell32.dll,-51608'  = '固定到开始屏幕'
        '@efscore.dll,-101'    = '加密文件系统'
    }
    if ($map.ContainsKey($Raw)) { return $map[$Raw] }
    return $Raw
}

$script:FriendlyMap = @{
    'MiDropFileTransfer'          = '小米互传发送'
    'WeTypeFileTransfer'          = '微信输入法隔空传送'
    'MiDropExtMenu'               = '小米互传菜单'
    'GameLibrary'                 = '华硕游戏库'
    'QQMusic.1.Play'              = '用 QQ 音乐播放'
    'QQMusic.2.Add'               = '加入 QQ 音乐播放队列'
    'UpdateEncryptionSettings'    = '加密文件系统设置'
    'UpdateEncryptionSettingsWork'= '加密文件系统设置'
    'cmd'                         = '在此处打开命令提示符'
    'Powershell'                  = '在此处打开 PowerShell'
    'find'                        = '搜索'
    'pintohomefile'               = '固定到开始屏幕'
    'removeproperties'            = '移除属性'
    'explore'                     = '资源管理器'
    'open'                        = '打开'
    'opennewprocess'              = '在新进程中打开'
    'opennewtab'                  = '在新标签页中打开'
    'opennewwindow'               = '在新窗口中打开'
    'pintohome'                   = '固定到开始屏幕'
    'LaunchWorkfoldersControl'    = '工作文件夹设置'
    'ModernProperties'            = '属性'
    'OfflineFilesLaunchSyncCenter'= '脱机文件同步中心'
    'Open With kwpsshellext'      = 'WPS 打开方式'
    'Open With qingshellext'      = 'WPS 打开方式'
    'QingNseContextMenu'          = 'WPS 特色菜单'
    'qkdesktopshellext'           = '夸克网盘菜单'
    'QuarkAI.ContextMenu'         = '夸克 AI 菜单'
    'QuarkCloudDriveAI.ContextMenu'= '夸克网盘 AI 菜单'
    'New'                         = '新建'
    'Sharing'                     = '共享'
    'WorkFolders'                 = '工作文件夹'
    'EncryptionMenu'              = '加密菜单'
    'EPP'                         = '加密文件系统'
    'Offline Files'               = '脱机文件'
    'AccExt'                      = 'Adobe Acrobat 菜单'
    'Adobe.Acrobat.ContextMenu'   = 'Adobe Acrobat 菜单'
    'FileConverterExtension'      = '文件转换扩展'
    'Open With'                   = '打开方式'
    'Open With EncryptionMenu'    = '加密方式打开'
    'SendTo'                      = '发送到'
    'ModernSharing'               = '共享'
    'CopyAsPathMenu'              = '复制文件地址'
    'Library Location'            = '库位置'
    'PintoStartScreen'            = '固定到开始屏幕'
    'EnhancedStorageShell'        = '存储设备菜单'
    'OpenContainingFolderMenu'    = '打开所在文件夹'
}

$script:NoteMap = @{
    'MiDropFileTransfer'          = '小米互传：把文件发送到其他小米设备'
    'WeTypeFileTransfer'          = '微信输入法：隔空传文件'
    'MiDropExtMenu'               = '小米互传：文件传输扩展菜单'
    'GameLibrary'                 = '华硕奥创中心：游戏库菜单'
    'QQMusic.1.Play'              = 'QQ 音乐：播放选中的音频'
    'QQMusic.2.Add'               = 'QQ 音乐：加入播放队列'
    'UpdateEncryptionSettings'    = 'Windows 加密文件系统设置'
    'UpdateEncryptionSettingsWork'= 'Windows 加密文件系统设置'
    'cmd'                         = 'Windows 命令提示符（需按住 Shift 才显示）'
    'Powershell'                  = 'Windows PowerShell 窗口（需按住 Shift 才显示）'
    'find'                        = 'Windows 搜索'
    'pintohomefile'               = '把文件固定到开始屏幕'
    'removeproperties'            = '移除文件属性'
    'Open With kwpsshellext'      = 'WPS Office 添加的“打开方式”菜单'
    'Open With qingshellext'      = 'WPS Office 添加的“打开方式”菜单'
    'QingNseContextMenu'          = 'WPS Office 添加的特色功能菜单'
    'qkdesktopshellext'           = '夸克网盘添加的桌面右键菜单'
    'QuarkAI.ContextMenu'         = '夸克 AI 添加的右键菜单'
    'QuarkCloudDriveAI.ContextMenu'= '夸克网盘 AI 添加的右键菜单'
    'New'                         = 'Windows 自带的“新建”菜单'
    'Sharing'                     = 'Windows 自带的“共享”菜单'
    'WorkFolders'                 = 'Windows 工作文件夹功能'
    'EncryptionMenu'              = 'Windows 加密菜单'
    'EPP'                         = 'Windows 加密文件系统'
    'Offline Files'               = 'Windows 脱机文件'
    'AccExt'                      = 'Adobe Acrobat 阅读器的右键菜单'
    'Adobe.Acrobat.ContextMenu'   = 'Adobe Acrobat 阅读器的右键菜单'
    'FileConverterExtension'      = '文件转换软件添加的菜单'
    'Open With'                   = 'Windows 自带的“打开方式”'
    'Open With EncryptionMenu'    = 'Windows 加密方式打开'
    'SendTo'                      = 'Windows 自带的“发送到”菜单'
    'ModernSharing'               = 'Windows 新版共享菜单'
    'CopyAsPathMenu'              = '复制文件的完整路径'
    'Library Location'            = 'Windows 库位置菜单'
    'PintoStartScreen'            = '固定到开始屏幕'
    'EnhancedStorageShell'        = 'Windows 存储设备菜单'
    'OpenContainingFolderMenu'    = '打开快捷方式指向的文件夹'
}

function Resolve-Friendly {
    param([string]$Name, [string]$Original)
    if ($Name -and $script:FriendlyMap.ContainsKey($Name)) { return $script:FriendlyMap[$Name] }
    return $Original
}

function Get-ItemNote {
    param([string]$Name, [bool]$IsShellEx)
    if ($Name -and $script:NoteMap.ContainsKey($Name)) { return $script:NoteMap[$Name] }
    if ($IsShellEx) { return '第三方软件添加的右键扩展，可以隐藏或删除' }
    return ''
}

function Get-MenuItems {
    param([string]$ScopeId)
    if ($ScopeId -eq 'ALL') { $scopes = Get-RealScopes }
    else { $scopes = @(Get-RealScopes | Where-Object { $_.Id -eq $ScopeId }) }
    $result = @()

    foreach ($scope in $scopes) {
        $key = Get-RegistryKey $scope
        if ($key) {
            foreach ($subName in $key.GetSubKeyNames()) {
                try {
                    $sub = $key.OpenSubKey($subName)
                    if (-not $sub) { continue }
                    $raw = $sub.GetValue('MUIVerb')
                    if ($null -eq $raw) { $raw = $sub.GetValue('') }
                    $label = Resolve-Friendly $subName (Resolve-Label $raw)
                    $note  = Get-ItemNote $subName $false
                    $cmdKey = $sub.OpenSubKey('command')
                    $cmd = if ($cmdKey) { [string]$cmdKey.GetValue('') } else { '' }
                    $hidden = ($null -ne $sub.GetValue('ProgrammaticAccessOnly'))
                    $shift  = ($null -ne $sub.GetValue('Extended'))
                    if ($hidden) { $status = '已隐藏' } elseif ($shift) { $status = 'Shift显示' } else { $status = '启用' }
                    $result += [pscustomobject]@{
                        Status    = $status
                        Label     = $label
                        Note      = $note
                        Command   = $cmd
                        Key       = $subName
                        Hive      = $scope.Hive
                        ScopeId   = $scope.Id
                        Type      = '菜单命令'
                        IsShellEx = $false
                        RegPath   = $scope.RegPath + '\' + $subName
                    }
                } catch { }
            }
        }

        $sxKey = Get-RegistryKey $scope $false $true
        if ($sxKey) {
            $sxReg = Get-ShellExPath $scope
            foreach ($name in $sxKey.GetSubKeyNames()) {
                try {
                    $sub = $sxKey.OpenSubKey($name)
                    if (-not $sub) { continue }
                    $clsid = [string]$sub.GetValue('')
                    $hidden = $name.StartsWith('-')
                    $baseName = if ($hidden) { $name.Substring(1) } else { $name }
                    $label = Resolve-Friendly $baseName $baseName
                    $note  = Get-ItemNote $baseName $true
                    $status = if ($hidden) { '已隐藏' } else { '启用' }
                    $result += [pscustomobject]@{
                        Status    = $status
                        Label     = $label
                        Note      = $note
                        Command   = $clsid
                        Key       = $name
                        Hive      = $scope.Hive
                        ScopeId   = $scope.Id
                        Type      = 'Shell扩展'
                        IsShellEx = $true
                        RegPath   = $sxReg + '\' + $name
                    }
                } catch { }
            }
        }
    }
    return $result
}

function Backup-RegPath {
    param([string]$RegPath, [string]$Tag)
    New-Item -ItemType Directory -Path $script:BackupRoot -Force | Out-Null
    $safe = $RegPath -replace '[^A-Za-z0-9_\-\.]', '_'
    $name = '{0}_{1}_{2}.reg' -f $Tag, (Get-Date -Format 'yyyyMMdd_HHmmss'), $safe
    $file = Join-Path $script:BackupRoot $name
    $out = & reg.exe export $RegPath $file /y 2>&1
    if ($LASTEXITCODE -ne 0) { throw ('备份失败：{0}{1}{2}' -f $RegPath, [Environment]::NewLine, ($out -join [Environment]::NewLine)) }
    return $file
}

function Refresh-Shell {
    if (-not ('CtxMenuShellRefresh' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class CtxMenuShellRefresh {
    [DllImport("shell32.dll")]
    public static extern void SHChangeNotify(uint wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);
}
'@
    }
    [CtxMenuShellRefresh]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
}

function Get-StyleText {
    $p = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32'
    if (Test-Path -LiteralPath $p) { return 'Win10 经典菜单' }
    return 'Win11 新菜单'
}

function Set-MenuStyle {
    param([string]$Target)
    $clsid = 'Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'
    Backup-RegPath -RegPath ('HKCU\' + $clsid) -Tag 'STYLE' | Out-Null
    if ($Target -eq 'win10') {
        $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($clsid + '\InprocServer32')
        $key.SetValue('', '', [Microsoft.Win32.RegistryValueKind]::String)
        $key.Close()
    } else {
        try { [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($clsid + '\InprocServer32', $false) } catch { }
    }
    Refresh-Shell
}

function Restart-Explorer {
    $answer = [System.Windows.Forms.MessageBox]::Show(
        '重启资源管理器会让菜单样式立即生效，桌面和任务栏会短暂消失几秒。现在重启吗？',
        '重启资源管理器',
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question)
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 800
    Start-Process explorer.exe
}

function Request-Admin {
    if (Test-IsAdmin) { return }
    $exePath = $env:CTX_MENU_EXE
    if ($exePath -and (Test-Path -LiteralPath $exePath)) {
        Start-Process -FilePath $exePath -ArgumentList '--admin' -Verb RunAs
    } else {
        $args = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-File', ('"{0}"' -f $script:ScriptPath))
        Start-Process -FilePath 'powershell.exe' -ArgumentList $args -Verb RunAs
    }
    exit
}

function Require-Write {
    param($Scope)
    if (-not $Scope -or $Scope.Id -eq 'ALL') { return $false }
    if ($Scope.Hive -eq 'HKLM' -and -not (Test-IsAdmin)) {
        [System.Windows.Forms.MessageBox]::Show(
            '这一项属于系统级菜单（HKLM），修改需要管理员权限。请先点右上角「以管理员身份运行」。',
            '需要管理员权限',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
        return $false
    }
    return $true
}

if ($SelfTest) {
    Write-Output ('当前菜单风格：' + (Get-StyleText))
    foreach ($s in Get-RealScopes) {
        $items = @(Get-MenuItems $s.Id)
        Write-Output ('[{0}] {1}：{2} 项' -f $s.Hive, $s.Name, $items.Count)
        foreach ($i in $items) {
            Write-Output ('    {0} | {1} | {2} | {3}' -f $i.Type, $i.Status, $i.Label, $i.Key)
        }
    }
    exit 0
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object System.Windows.Forms.Form
$form.Text = 'XiXiの右键菜单管理器  ·  Win11 / Win10 风格 + 菜单项管理'
$form.Size = New-Object System.Drawing.Size(1100, 780)
$form.MinimumSize = New-Object System.Drawing.Size(900, 650)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)
$iconPath = $env:CTX_MENU_ICON
if ($iconPath -and (Test-Path -LiteralPath $iconPath)) {
    try { $form.Icon = New-Object System.Drawing.Icon($iconPath) } catch { }
}

# ---------- 简洁界面 ----------
$C_Bg      = [System.Drawing.Color]::FromArgb(248, 250, 252)
$C_Header  = [System.Drawing.Color]::FromArgb(28, 34, 61)
$C_Accent  = [System.Drawing.Color]::FromArgb(124, 92, 255)
$C_Text    = [System.Drawing.Color]::FromArgb(31, 41, 55)
$C_Muted   = [System.Drawing.Color]::FromArgb(113, 123, 140)
$form.BackColor = $C_Bg

function Set-FlatButton {
    param($Button, [string]$Back, [string]$Fore, [string]$Hover)
    $backColor  = [System.Drawing.ColorTranslator]::FromHtml($Back)
    $foreColor  = [System.Drawing.ColorTranslator]::FromHtml($Fore)
    $hoverColor = [System.Drawing.ColorTranslator]::FromHtml($Hover)
    $Button.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $Button.FlatAppearance.BorderSize = 0
    $Button.FlatAppearance.MouseOverBackColor = $hoverColor
    $Button.FlatAppearance.MouseDownBackColor = $backColor
    $Button.BackColor = $backColor
    $Button.ForeColor = $foreColor
    $Button.Cursor = [System.Windows.Forms.Cursors]::Hand
    $Button.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)
}

# 顶栏
$header = New-Object System.Windows.Forms.Panel
$header.Location = New-Object System.Drawing.Point(0, 0)
$header.Size = New-Object System.Drawing.Size(1100, 64)
$header.BackColor = $C_Header
$form.Controls.Add($header)

$accentBar = New-Object System.Windows.Forms.Panel
$accentBar.Location = New-Object System.Drawing.Point(0, 0)
$accentBar.Size = New-Object System.Drawing.Size(1100, 3)
$accentBar.BackColor = $C_Accent
$form.Controls.Add($accentBar)

$titleLabel = New-Object System.Windows.Forms.Label
$titleLabel.Text = 'XiXiの右键菜单管理器'
$titleLabel.Location = New-Object System.Drawing.Point(22, 10)
$titleLabel.Size = New-Object System.Drawing.Size(320, 30)
$titleLabel.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 15, [System.Drawing.FontStyle]::Bold)
$titleLabel.ForeColor = [System.Drawing.Color]::White
$header.Controls.Add($titleLabel)

$subLabel = New-Object System.Windows.Forms.Label
$subLabel.Text = '管理员模式 · 改完点重启生效'
$subLabel.Location = New-Object System.Drawing.Point(24, 38)
$subLabel.Size = New-Object System.Drawing.Size(320, 20)
$subLabel.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
$subLabel.ForeColor = [System.Drawing.Color]::FromArgb(174, 184, 216)
$header.Controls.Add($subLabel)

$lblStyle = New-Object System.Windows.Forms.Label
$lblStyle.Text = '当前：' + (Get-StyleText)
$lblStyle.Location = New-Object System.Drawing.Point(700, 12)
$lblStyle.Size = New-Object System.Drawing.Size(180, 20)
$lblStyle.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
$lblStyle.ForeColor = [System.Drawing.Color]::FromArgb(216, 223, 245)
$header.Controls.Add($lblStyle)

$btnWin10 = New-Object System.Windows.Forms.Button
$btnWin10.Text = 'Win10 经典'
$btnWin10.Location = New-Object System.Drawing.Point(700, 34)
$btnWin10.Size = New-Object System.Drawing.Size(120, 28)
$header.Controls.Add($btnWin10)

$btnWin11 = New-Object System.Windows.Forms.Button
$btnWin11.Text = 'Win11 新菜单'
$btnWin11.Location = New-Object System.Drawing.Point(828, 34)
$btnWin11.Size = New-Object System.Drawing.Size(130, 28)
$header.Controls.Add($btnWin11)

$btnRestart = New-Object System.Windows.Forms.Button
$btnRestart.Text = '重启生效'
$btnRestart.Location = New-Object System.Drawing.Point(966, 34)
$btnRestart.Size = New-Object System.Drawing.Size(110, 28)
$header.Controls.Add($btnRestart)

if ((Get-StyleText) -like 'Win10*') {
    Set-FlatButton $btnWin10 '#7C5CFF' '#FFFFFF' '#6A4DEB'
    Set-FlatButton $btnWin11 '#242A4C' '#C8D2F0' '#333A64'
} else {
    Set-FlatButton $btnWin10 '#242A4C' '#C8D2F0' '#333A64'
    Set-FlatButton $btnWin11 '#7C5CFF' '#FFFFFF' '#6A4DEB'
}
Set-FlatButton $btnRestart '#242A4C' '#C8D2F0' '#333A64'

# 工具栏
$bar = New-Object System.Windows.Forms.Panel
$bar.Location = New-Object System.Drawing.Point(0, 64)
$bar.Size = New-Object System.Drawing.Size(1100, 54)
$bar.BackColor = [System.Drawing.Color]::White
$form.Controls.Add($bar)

$lblPos = New-Object System.Windows.Forms.Label
$lblPos.Text = '位置'
$lblPos.Location = New-Object System.Drawing.Point(16, 16)
$lblPos.Size = New-Object System.Drawing.Size(40, 24)
$lblPos.ForeColor = $C_Muted
$bar.Controls.Add($lblPos)

$cmbSimple = New-Object System.Windows.Forms.ComboBox
$cmbSimple.Location = New-Object System.Drawing.Point(58, 12)
$cmbSimple.Size = New-Object System.Drawing.Size(200, 30)
$cmbSimple.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
$cmbSimple.DisplayMember = 'Name'
$script:SimpleScopes = @(
    [pscustomobject]@{ Name='常用（推荐）'; Ids=@('CU_DESKTOP','CU_FOLDER','CU_FILE','CU_LNK') }
    [pscustomobject]@{ Name='桌面空白处';   Ids=@('CU_DESKTOP') }
    [pscustomobject]@{ Name='文件夹';       Ids=@('CU_FOLDER','CU_FOLDERCLASS') }
    [pscustomobject]@{ Name='所有文件';     Ids=@('CU_FILE') }
    [pscustomobject]@{ Name='快捷方式';     Ids=@('CU_LNK') }
    [pscustomobject]@{ Name='全部位置';     Ids=@('ALL') }
)
foreach ($s in $script:SimpleScopes) { [void]$cmbSimple.Items.Add($s) }
$cmbSimple.SelectedIndex = 0
$bar.Controls.Add($cmbSimple)

$txtSearch = New-Object System.Windows.Forms.TextBox
$txtSearch.Text = '搜索菜单名称…'
$txtSearch.Location = New-Object System.Drawing.Point(278, 12)
$txtSearch.Size = New-Object System.Drawing.Size(240, 30)
$txtSearch.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)
$txtSearch.ForeColor = $C_Muted
$bar.Controls.Add($txtSearch)

$chkSystem = New-Object System.Windows.Forms.CheckBox
$chkSystem.Text = '显示系统项'
$chkSystem.Location = New-Object System.Drawing.Point(540, 16)
$chkSystem.Size = New-Object System.Drawing.Size(120, 24)
$chkSystem.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)
$bar.Controls.Add($chkSystem)

$chkAdvanced = New-Object System.Windows.Forms.CheckBox
$chkAdvanced.Text = '详细'
$chkAdvanced.Location = New-Object System.Drawing.Point(670, 16)
$chkAdvanced.Size = New-Object System.Drawing.Size(80, 24)
$chkAdvanced.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)
$bar.Controls.Add($chkAdvanced)

$btnHelp = New-Object System.Windows.Forms.Button
$btnHelp.Text = '说明'
$btnHelp.Location = New-Object System.Drawing.Point(760, 12)
$btnHelp.Size = New-Object System.Drawing.Size(70, 30)
$bar.Controls.Add($btnHelp)
Set-FlatButton $btnHelp '#EEF0F8' '#303A55' '#E2E6F2'

$uiTip = New-Object System.Windows.Forms.ToolTip
$uiTip.SetToolTip($btnHelp, '查看英文名称和术语说明')
$uiTip.SetToolTip($chkSystem, '勾选后显示 Windows 自带的系统级菜单')
$uiTip.SetToolTip($chkAdvanced, '勾选后显示命令、注册表键等技术细节')

$lblCount = New-Object System.Windows.Forms.Label
$lblCount.Text = ''
$lblCount.Location = New-Object System.Drawing.Point(842, 16)
$lblCount.Size = New-Object System.Drawing.Size(240, 24)
$lblCount.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10, [System.Drawing.FontStyle]::Bold)
$lblCount.ForeColor = $C_Muted
$bar.Controls.Add($lblCount)

# 主列表
$dgv = New-Object System.Windows.Forms.DataGridView
$dgv.Location = New-Object System.Drawing.Point(16, 128)
$dgv.Size = New-Object System.Drawing.Size(1068, 490)
$dgv.ReadOnly = $true
$dgv.AllowUserToAddRows = $false
$dgv.AllowUserToDeleteRows = $false
$dgv.SelectionMode = [System.Windows.Forms.DataGridViewSelectionMode]::FullRowSelect
$dgv.MultiSelect = $false
$dgv.AutoGenerateColumns = $false
$dgv.RowHeadersVisible = $false
$dgv.BackgroundColor = [System.Drawing.Color]::White
$dgv.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)
$dgv.RowTemplate.Height = 34
$dgv.BorderStyle = [System.Windows.Forms.BorderStyle]::None
$dgv.CellBorderStyle = [System.Windows.Forms.DataGridViewCellBorderStyle]::None
$dgv.ColumnHeadersBorderStyle = [System.Windows.Forms.DataGridViewHeaderBorderStyle]::None
$dgv.EnableHeadersVisualStyles = $false
$dgv.ColumnHeadersDefaultCellStyle.BackColor = [System.Drawing.Color]::White
$dgv.ColumnHeadersDefaultCellStyle.ForeColor = $C_Muted
$dgv.ColumnHeadersDefaultCellStyle.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10, [System.Drawing.FontStyle]::Bold)
$dgv.DefaultCellStyle.BackColor = [System.Drawing.Color]::White
$dgv.DefaultCellStyle.ForeColor = $C_Text
$dgv.DefaultCellStyle.SelectionBackColor = [System.Drawing.Color]::FromArgb(226, 232, 255)
$dgv.DefaultCellStyle.SelectionForeColor = $C_Text
$dgv.AlternatingRowsDefaultCellStyle.BackColor = [System.Drawing.Color]::FromArgb(250, 251, 253)
$form.Controls.Add($dgv)

$script:dt = New-Object System.Data.DataTable
foreach ($c in @('Status','Label','ScopeName','Note','Type','Command','Key','Hive','ScopeId','IsShellEx','RegPath')) {
    [void]$script:dt.Columns.Add($c, [string])
}
function Add-GridColumn {
    param([string]$Name, [string]$Header, [int]$Width, [bool]$Visible = $true)
    $col = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $col.Name = $Name
    $col.DataPropertyName = $Name
    $col.HeaderText = $Header
    $col.Width = $Width
    $col.Visible = $Visible
    $col.ReadOnly = $true
    [void]$script:dgv.Columns.Add($col)
}
Add-GridColumn 'Status'    '状态'       72
Add-GridColumn 'Label'     '菜单名称'   350
Add-GridColumn 'ScopeName' '位置'       230
Add-GridColumn 'Note'      '说明'       300
Add-GridColumn 'Type'      '类型'       90 $false
Add-GridColumn 'Command'   '命令 / CLSID' 340 $false
Add-GridColumn 'Key'       '注册表键'   150 $false
Add-GridColumn 'Hive'      '来源'       60 $false
Add-GridColumn 'ScopeId'   'ScopeId'    10 $false
Add-GridColumn 'IsShellEx' 'IsShellEx'  10 $false
Add-GridColumn 'RegPath'   'RegPath'    10 $false
$dgv.DataSource = $script:dt

$dgv.Add_CellFormatting({
    param($sender, $e)
    if ($e.RowIndex -lt 0) { return }
    $colName = $sender.Columns[$e.ColumnIndex].Name
    if ($colName -eq 'Status') {
        $v = [string]$sender.Rows[$e.RowIndex].Cells['Status'].Value
        if ($v -eq '启用') {
            $e.CellStyle.ForeColor = [System.Drawing.Color]::FromArgb(21, 101, 52)
            $e.CellStyle.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10, [System.Drawing.FontStyle]::Bold)
        } elseif ($v -eq '已隐藏') {
            $e.CellStyle.ForeColor = [System.Drawing.Color]::FromArgb(120, 126, 136)
        } elseif ($v -eq 'Shift显示') {
            $e.CellStyle.ForeColor = [System.Drawing.Color]::FromArgb(180, 110, 20)
        }
    }
})

$txtSearch.Add_Enter({
    if ($sender.Text -eq '搜索菜单名称…') {
        $sender.Text = ''
        $sender.ForeColor = [System.Drawing.Color]::FromArgb(31, 41, 55)
    }
})
$txtSearch.Add_Leave({
    if ([string]::IsNullOrWhiteSpace($sender.Text)) {
        $sender.Text = '搜索菜单名称…'
        $sender.ForeColor = [System.Drawing.Color]::FromArgb(113, 123, 140)
    }
})

function Reload-List {
    $sel = $cmbSimple.SelectedItem
    if (-not $sel) { return }
    $all = @()
    foreach ($id in $sel.Ids) { $all += @(Get-MenuItems $id) }
    if (-not $chkSystem.Checked) { $all = @($all | Where-Object { $_.Hive -eq 'HKCU' }) }
    $filter = $txtSearch.Text.Trim()
    if ($filter -eq '搜索菜单名称…') { $filter = '' }
    $script:dt.Clear()
    $shown = 0
    foreach ($item in $all) {
        if ($filter) {
            $hay = ($item.Label + ' ' + $item.Command + ' ' + $item.Key + ' ' + $item.Type) -replace '\s+', ' '
            if ($hay -notlike ('*' + $filter + '*')) { continue }
        }
        $sc = $script:Scopes | Where-Object { $_.Id -eq $item.ScopeId } | Select-Object -First 1
        $scopeName = if ($sc) { $sc.Name -replace '（.*?）', '' } else { '' }
        [void]$script:dt.Rows.Add($item.Status, $item.Label, $scopeName, $item.Note, $item.Type, $item.Command, $item.Key, $item.Hive, $item.ScopeId, $item.IsShellEx, $item.RegPath)
        $shown++
    }
    $hiddenCount = @($all | Where-Object { $_.Status -eq '已隐藏' }).Count
    $lblCount.Text = ('{0} 项 · 已隐藏 {1}' -f $shown, $hiddenCount)
}

function Get-SelectedItem {
    $row = $dgv.CurrentRow
    if (-not $row -or $row.Index -lt 0) { return $null }
    $scopeId = [string]$row.Cells['ScopeId'].Value
    $scope = $script:Scopes | Where-Object { $_.Id -eq $scopeId } | Select-Object -First 1
    if (-not $scope) { return $null }
    $isShellEx = ([string]$row.Cells['IsShellEx'].Value) -eq 'True'
    return [pscustomobject]@{
        Scope     = $scope
        Key       = [string]$row.Cells['Key'].Value
        Label     = [string]$row.Cells['Label'].Value
        Command   = [string]$row.Cells['Command'].Value
        Type      = [string]$row.Cells['Type'].Value
        IsShellEx = $isShellEx
        RegPath   = [string]$row.Cells['RegPath'].Value
    }
}

$chkSystem.Add_CheckedChanged({ Reload-List })
$chkAdvanced.Add_CheckedChanged({
    $dgv.Columns['Type'].Visible = $chkAdvanced.Checked
    $dgv.Columns['Command'].Visible = $chkAdvanced.Checked
    $dgv.Columns['Key'].Visible = $chkAdvanced.Checked
    $dgv.Columns['Hive'].Visible = $chkAdvanced.Checked
})

# 底部操作区
$actions = New-Object System.Windows.Forms.Panel
$actions.Location = New-Object System.Drawing.Point(16, 630)
$actions.Size = New-Object System.Drawing.Size(1068, 120)
$actions.BackColor = [System.Drawing.Color]::White
$form.Controls.Add($actions)

$btnAdd    = New-Object System.Windows.Forms.Button
$btnEdit   = New-Object System.Windows.Forms.Button
$btnHide   = New-Object System.Windows.Forms.Button
$btnDelete = New-Object System.Windows.Forms.Button
$btnClean  = New-Object System.Windows.Forms.Button
$btnUnhide = New-Object System.Windows.Forms.Button
$btnBackup = New-Object System.Windows.Forms.Button
$btnRestore= New-Object System.Windows.Forms.Button
$btnAdd.Text='新增';      $btnAdd.Location=New-Object System.Drawing.Point(16,14);  $btnAdd.Size=New-Object System.Drawing.Size(100,38)
$btnEdit.Text='编辑';     $btnEdit.Location=New-Object System.Drawing.Point(124,14); $btnEdit.Size=New-Object System.Drawing.Size(90,38)
$btnHide.Text='隐藏/显示';$btnHide.Location=New-Object System.Drawing.Point(222,14); $btnHide.Size=New-Object System.Drawing.Size(120,38)
$btnDelete.Text='删除';   $btnDelete.Location=New-Object System.Drawing.Point(350,14);$btnDelete.Size=New-Object System.Drawing.Size(90,38)
$btnClean.Text='一键清理';$btnClean.Location=New-Object System.Drawing.Point(448,14); $btnClean.Size=New-Object System.Drawing.Size(110,38)
$btnUnhide.Text='恢复显示';$btnUnhide.Location=New-Object System.Drawing.Point(566,14);$btnUnhide.Size=New-Object System.Drawing.Size(110,38)
$btnBackup.Text='备份';   $btnBackup.Location=New-Object System.Drawing.Point(684,14); $btnBackup.Size=New-Object System.Drawing.Size(90,38)
$btnRestore.Text='恢复备份';$btnRestore.Location=New-Object System.Drawing.Point(782,14);$btnRestore.Size=New-Object System.Drawing.Size(110,38)
foreach ($b in @($btnAdd,$btnEdit,$btnHide,$btnDelete,$btnClean,$btnUnhide,$btnBackup,$btnRestore)) { $actions.Controls.Add($b) }

Set-FlatButton $btnAdd    '#7C5CFF' '#FFFFFF' '#6A4DEB'
Set-FlatButton $btnEdit   '#EEF0F8' '#303A55' '#E2E6F2'
Set-FlatButton $btnHide   '#EEF0F8' '#303A55' '#E2E6F2'
Set-FlatButton $btnDelete '#FDECEC' '#B42318' '#FADADA'
Set-FlatButton $btnClean  '#EEF0F8' '#303A55' '#E2E6F2'
Set-FlatButton $btnUnhide '#EEF0F8' '#303A55' '#E2E6F2'
Set-FlatButton $btnBackup '#F4F6FA' '#5A6478' '#E9EDF4'
Set-FlatButton $btnRestore '#F4F6FA' '#5A6478' '#E9EDF4'

$uiTip.SetToolTip($btnClean, '隐藏常见第三方菜单，不删除，可恢复')
$uiTip.SetToolTip($btnUnhide, '把隐藏的项目全部恢复显示')
$uiTip.SetToolTip($btnBackup, '手动备份当前菜单设置')
$uiTip.SetToolTip($btnRestore, '从以前保存的备份恢复')

$txtTip = New-Object System.Windows.Forms.Label
$txtTip.Text = '选中一项后点“隐藏/显示”或“删除”。所有改动前会自动备份；隐藏的项目都能恢复。'
$txtTip.Location = New-Object System.Drawing.Point(16, 70)
$txtTip.Size = New-Object System.Drawing.Size(1030, 28)
$txtTip.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)
$txtTip.ForeColor = $C_Muted
$actions.Controls.Add($txtTip)

# ---------- 新增 / 编辑对话框 ----------
function Show-ItemDialog {
    param($ScopeId, $EditItem = $null)
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = if ($EditItem) { '编辑菜单项' } else { '新增菜单项' }
    $dlg.Size = New-Object System.Drawing.Size(620, 370)
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $dlg.MaximizeBox = $false
    $dlg.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)

    $l1 = New-Object System.Windows.Forms.Label; $l1.Text='菜单名称：'; $l1.Location=New-Object System.Drawing.Point(20,24); $l1.Size=New-Object System.Drawing.Size(110,26)
    $tbName = New-Object System.Windows.Forms.TextBox; $tbName.Location=New-Object System.Drawing.Point(140,20); $tbName.Size=New-Object System.Drawing.Size(440,28)
    $l2 = New-Object System.Windows.Forms.Label; $l2.Text='执行的命令：'; $l2.Location=New-Object System.Drawing.Point(20,66); $l2.Size=New-Object System.Drawing.Size(110,26)
    $tbCmd = New-Object System.Windows.Forms.TextBox; $tbCmd.Location=New-Object System.Drawing.Point(140,62); $tbCmd.Size=New-Object System.Drawing.Size(440,28)
    $l3 = New-Object System.Windows.Forms.Label; $l3.Text='图标路径(可选)：'; $l3.Location=New-Object System.Drawing.Point(20,108); $l3.Size=New-Object System.Drawing.Size(110,26)
    $tbIcon = New-Object System.Windows.Forms.TextBox; $tbIcon.Location=New-Object System.Drawing.Point(140,104); $tbIcon.Size=New-Object System.Drawing.Size(440,28)
    $l4 = New-Object System.Windows.Forms.Label; $l4.Text='内部键名(可选)：'; $l4.Location=New-Object System.Drawing.Point(20,150); $l4.Size=New-Object System.Drawing.Size(110,26)
    $tbKey = New-Object System.Windows.Forms.TextBox; $tbKey.Location=New-Object System.Drawing.Point(140,146); $tbKey.Size=New-Object System.Drawing.Size(440,28)
    $l5 = New-Object System.Windows.Forms.Label; $l5.Text='作用位置：'; $l5.Location=New-Object System.Drawing.Point(20,192); $l5.Size=New-Object System.Drawing.Size(110,26)
    $cmbDlg = New-Object System.Windows.Forms.ComboBox; $cmbDlg.Location=New-Object System.Drawing.Point(140,188); $cmbDlg.Size=New-Object System.Drawing.Size(440,30)
    $cmbDlg.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $cmbDlg.DisplayMember='Name'
    foreach ($s in (Get-RealScopes)) { [void]$cmbDlg.Items.Add($s) }
    $idx = 0; for ($i=0; $i -lt $cmbDlg.Items.Count; $i++) { if ($cmbDlg.Items[$i].Id -eq $ScopeId) { $idx=$i; break } }
    $cmbDlg.SelectedIndex = $idx
    if ($EditItem) {
        $tbName.Text = $EditItem.Label
        $tbCmd.Text = $EditItem.Command
        $tbKey.Text = $EditItem.Key
        $tbKey.ReadOnly = $true
        $cmbDlg.Enabled = $false
    }

    $ok = New-Object System.Windows.Forms.Button; $ok.Text='确定'; $ok.DialogResult=[System.Windows.Forms.DialogResult]::OK; $ok.Location=New-Object System.Drawing.Point(330,286); $ok.Size=New-Object System.Drawing.Size(120,36)
    $cancel = New-Object System.Windows.Forms.Button; $cancel.Text='取消'; $cancel.DialogResult=[System.Windows.Forms.DialogResult]::Cancel; $cancel.Location=New-Object System.Drawing.Point(470,286); $cancel.Size=New-Object System.Drawing.Size(120,36)
    $dlg.Controls.AddRange(@($l1,$tbName,$l2,$tbCmd,$l3,$tbIcon,$l4,$tbKey,$l5,$cmbDlg,$ok,$cancel))
    $dlg.AcceptButton = $ok
    $dlg.CancelButton = $cancel
    if ($dlg.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
    return @{
        Name    = $tbName.Text.Trim()
        Command = $tbCmd.Text.Trim()
        Icon    = $tbIcon.Text.Trim()
        KeyName = $tbKey.Text.Trim()
        Scope   = $cmbDlg.SelectedItem
    }
}

function Show-HelpWindow {
    $help = New-Object System.Windows.Forms.Form
    $help.Text = '说明 · 英文名称与术语'
    $help.Size = New-Object System.Drawing.Size(620, 520)
    $help.StartPosition = 'CenterParent'
    $help.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)
    $box = New-Object System.Windows.Forms.TextBox
    $box.Multiline = $true
    $box.ReadOnly = $true
    $box.ScrollBars = [System.Windows.Forms.ScrollBars]::Both
    $box.Dock = [System.Windows.Forms.DockStyle]::Fill
    $box.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)
    $box.Text = @'
【常见英文名称】
Open With kwpsshellext / qingshellext = WPS Office 的“打开方式”菜单
QingNseContextMenu = WPS Office 的特色功能菜单
QuarkAI.ContextMenu = 夸克 AI 菜单
QuarkCloudDriveAI.ContextMenu = 夸克网盘 AI 菜单
qkdesktopshellext = 夸克网盘桌面菜单
MiDropFileTransfer / MiDropExtMenu = 小米互传
WeTypeFileTransfer = 微信输入法隔空传送
GameLibrary = 华硕奥创中心游戏库
QQMusic.1.Play / QQMusic.2.Add = QQ 音乐播放 / 加入队列
cmd = 命令提示符
Powershell = PowerShell 窗口
find = Windows 搜索
pintohomefile = 固定到开始屏幕

【术语解释】
Shell扩展：软件安装时塞进右键的附加菜单，比如 WPS、夸克、Adobe。
本工具用键名前缀 - 隐藏它，随时可以恢复。

Win10 经典 / Win11 新菜单：Windows 两种右键样式。切换后点“重启生效”。

显示系统项：显示 Windows 自带菜单。本工具已自动提权，可放心修改。

详细：显示命令、注册表键等技术信息，普通使用不用勾。

%1 / %V：新增命令时的占位符。%1 = 选中的文件，%V = 文件夹路径。

备份 / 恢复备份：任何改动前都会自动备份，出问题可以一键还原。
'@
    $help.Controls.Add($box)
    [void]$help.ShowDialog($form)
}

# ---------- 事件 ----------
$cmbSimple.Add_SelectedIndexChanged({ Reload-List })
$txtSearch.Add_TextChanged({ Reload-List })
$btnHelp.Add_Click({ Show-HelpWindow })
$dgv.Add_CellDoubleClick({ if (Get-SelectedItem) { $btnEdit.PerformClick() } })

$btnWin10.Add_Click({
    try {
        Set-MenuStyle 'win10'
        $lblStyle.Text = '当前风格：' + (Get-StyleText)
        [System.Windows.Forms.MessageBox]::Show('已切换为 Win10 经典菜单。建议点「重启资源管理器」让样式立即生效。','完成',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
    } catch { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'操作失败',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null }
})

$btnWin11.Add_Click({
    try {
        Set-MenuStyle 'win11'
        $lblStyle.Text = '当前风格：' + (Get-StyleText)
        [System.Windows.Forms.MessageBox]::Show('已切换为 Win11 新菜单。建议点「重启资源管理器」让样式立即生效。','完成',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
    } catch { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'操作失败',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null }
})

$btnRestart.Add_Click({ Restart-Explorer })

$btnAdd.Add_Click({
    $simple = $cmbSimple.SelectedItem
    $scopeId = if ($simple.Ids.Count -eq 1) { $simple.Ids[0] } else { 'CU_DESKTOP' }
    $scope = $script:Scopes | Where-Object { $_.Id -eq $scopeId } | Select-Object -First 1
    if (-not (Require-Write $scope)) { return }
    $data = Show-ItemDialog -ScopeId $scope.Id
    if (-not $data) { return }
    if (-not (Require-Write $data.Scope)) { return }
    if ([string]::IsNullOrWhiteSpace($data.Name) -or [string]::IsNullOrWhiteSpace($data.Command)) {
        [System.Windows.Forms.MessageBox]::Show('菜单名称和命令不能为空。','输入不完整',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
        return
    }
    try {
        Backup-RegPath -RegPath $data.Scope.RegPath -Tag 'ADD' | Out-Null
        $parent = Ensure-RegistryKey $data.Scope
        $keyName = $data.KeyName
        if ([string]::IsNullOrWhiteSpace($keyName)) { $keyName = 'MyMenu_' + (Get-Date -Format 'yyyyMMddHHmmss') }
        if ($keyName -match '[\\/:*?"<>|]') { throw '内部键名不能包含 \ / : * ? " < > | 这些字符。' }
        if ($parent.OpenSubKey($keyName)) { throw ('键名已存在：' + $keyName) }
        $sub = $parent.CreateSubKey($keyName)
        $sub.SetValue('MUIVerb', $data.Name, [Microsoft.Win32.RegistryValueKind]::String)
        if ($data.Icon) { $sub.SetValue('Icon', $data.Icon, [Microsoft.Win32.RegistryValueKind]::String) }
        $cmdSub = $sub.CreateSubKey('command')
        $cmdSub.SetValue('', $data.Command, [Microsoft.Win32.RegistryValueKind]::String)
        $sub.Close(); $cmdSub.Close(); $parent.Close()
        Refresh-Shell; Reload-List
        [System.Windows.Forms.MessageBox]::Show('已新增菜单项。','完成',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
    } catch { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'操作失败',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null }
})

$btnEdit.Add_Click({
    $sel = Get-SelectedItem
    if (-not $sel) { [System.Windows.Forms.MessageBox]::Show('请先在列表里选中一项。','提示',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null; return }
    if ($sel.IsShellEx) {
        [System.Windows.Forms.MessageBox]::Show('Shell 扩展的命令由 COM 组件提供，不能直接编辑；可以隐藏或删除它。','提示',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
        return
    }
    if (-not (Require-Write $sel.Scope)) { return }
    $data = Show-ItemDialog -ScopeId $sel.Scope.Id -EditItem $sel
    if (-not $data) { return }
    try {
        Backup-RegPath -RegPath $sel.Scope.RegPath -Tag 'EDIT' | Out-Null
        $parent = Get-RegistryKey $sel.Scope $true
        $sub = $parent.OpenSubKey($sel.Key, $true)
        $sub.SetValue('MUIVerb', $data.Name, [Microsoft.Win32.RegistryValueKind]::String)
        $cmdSub = $sub.OpenSubKey('command', $true)
        if (-not $cmdSub) { $cmdSub = $sub.CreateSubKey('command') }
        $cmdSub.SetValue('', $data.Command, [Microsoft.Win32.RegistryValueKind]::String)
        if ($data.Icon) { $sub.SetValue('Icon', $data.Icon, [Microsoft.Win32.RegistryValueKind]::String) }
        $sub.Close(); $cmdSub.Close(); $parent.Close()
        Refresh-Shell; Reload-List
    } catch { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'操作失败',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null }
})

$btnHide.Add_Click({
    $sel = Get-SelectedItem
    if (-not $sel) { return }
    if (-not (Require-Write $sel.Scope)) { return }
    try {
        if ($sel.IsShellEx) {
            $base = Get-ShellExPath $sel.Scope
            Backup-RegPath -RegPath $base -Tag 'TOGGLE_SHELL' | Out-Null
            if ($sel.Key.StartsWith('-')) {
                $newName = $sel.Key.Substring(1)
                $msg = '已恢复显示。'
            } else {
                $newName = '-' + $sel.Key
                $msg = '已隐藏（给键名加 - 前缀，可恢复）。'
            }
            Rename-RegKey -RegPath $sel.RegPath -NewName $newName
        } else {
            Backup-RegPath -RegPath $sel.Scope.RegPath -Tag 'TOGGLE' | Out-Null
            $parent = Get-RegistryKey $sel.Scope $true
            $sub = $parent.OpenSubKey($sel.Key, $true)
            if ($null -ne $sub.GetValue('ProgrammaticAccessOnly')) {
                $sub.DeleteValue('ProgrammaticAccessOnly', $false)
                $msg = '已恢复显示。'
            } else {
                $sub.SetValue('ProgrammaticAccessOnly', '', [Microsoft.Win32.RegistryValueKind]::String)
                $msg = '已隐藏（可随时恢复）。'
            }
            $sub.Close(); $parent.Close()
        }
        Refresh-Shell; Reload-List
        [System.Windows.Forms.MessageBox]::Show($msg,'完成',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
    } catch { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'操作失败',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null }
})

$btnDelete.Add_Click({
    $sel = Get-SelectedItem
    if (-not $sel) { return }
    if (-not (Require-Write $sel.Scope)) { return }
    $answer = [System.Windows.Forms.MessageBox]::Show(
        ('确定要删除「{0}」吗？`n{1}：{2}{3}删除前会自动备份。' -f $sel.Label, $sel.Type, $sel.Key, [Environment]::NewLine),
        '确认删除', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    try {
        if ($sel.IsShellEx) {
            $base = Get-ShellExPath $sel.Scope
            Backup-RegPath -RegPath $base -Tag 'DELETE_SHELL' | Out-Null
            $parent = Get-RegistryKey $sel.Scope $true $true
            $parent.DeleteSubKeyTree($sel.Key, $false)
            $parent.Close()
        } else {
            Backup-RegPath -RegPath $sel.Scope.RegPath -Tag 'DELETE' | Out-Null
            $parent = Get-RegistryKey $sel.Scope $true
            $parent.DeleteSubKeyTree($sel.Key, $false)
            $parent.Close()
        }
        Refresh-Shell; Reload-List
    } catch { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'操作失败',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null }
})

$btnClean.Add_Click({
    $targets = @(
        @{ScopeId='CU_FOLDER'; Key='MiDropFileTransfer'; IsShellEx=$false}
        @{ScopeId='CU_FOLDER'; Key='WeTypeFileTransfer'; IsShellEx=$false}
        @{ScopeId='CU_FILE';   Key='MiDropFileTransfer'; IsShellEx=$false}
        @{ScopeId='CU_FILE';   Key='WeTypeFileTransfer'; IsShellEx=$false}
        @{ScopeId='LM_DESKTOP';Key='GameLibrary'; IsShellEx=$false}
        @{ScopeId='LM_FOLDER'; Key='MiDropExtMenu'; IsShellEx=$false}
        @{ScopeId='LM_FOLDER'; Key='QQMusic.1.Play'; IsShellEx=$false}
        @{ScopeId='LM_FOLDER'; Key='QQMusic.2.Add'; IsShellEx=$false}
        @{ScopeId='LM_FILE';   Key='MiDropExtMenu'; IsShellEx=$false}
        @{ScopeId='LM_FILE';   Key='UpdateEncryptionSettingsWork'; IsShellEx=$false}
        @{ScopeId='CU_DESKTOP'; Key='Open With kwpsshellext'; IsShellEx=$true}
        @{ScopeId='CU_DESKTOP'; Key='Open With qingshellext'; IsShellEx=$true}
        @{ScopeId='CU_DESKTOP'; Key='QingNseContextMenu'; IsShellEx=$true}
        @{ScopeId='CU_FOLDER';  Key='Open With kwpsshellext'; IsShellEx=$true}
        @{ScopeId='CU_FOLDER';  Key='Open With qingshellext'; IsShellEx=$true}
        @{ScopeId='CU_FOLDER';  Key='QingNseContextMenu'; IsShellEx=$true}
        @{ScopeId='CU_FOLDER';  Key='qkdesktopshellext'; IsShellEx=$true}
        @{ScopeId='CU_FOLDER';  Key='QuarkAI.ContextMenu'; IsShellEx=$true}
        @{ScopeId='CU_FOLDER';  Key='QuarkCloudDriveAI.ContextMenu'; IsShellEx=$true}
        @{ScopeId='CU_FILE';    Key='Open With kwpsshellext'; IsShellEx=$true}
        @{ScopeId='CU_FILE';    Key='Open With qingshellext'; IsShellEx=$true}
        @{ScopeId='CU_FILE';    Key='QingNseContextMenu'; IsShellEx=$true}
        @{ScopeId='CU_FILE';    Key='QuarkAI.ContextMenu'; IsShellEx=$true}
        @{ScopeId='CU_FILE';    Key='QuarkCloudDriveAI.ContextMenu'; IsShellEx=$true}
        @{ScopeId='CU_LNK';     Key='Open With qingshellext'; IsShellEx=$true}
        @{ScopeId='CU_LNK';     Key='QingNseContextMenu'; IsShellEx=$true}
    )
    if (-not (Test-IsAdmin)) {
        $answer = [System.Windows.Forms.MessageBox]::Show(
            '当前不是管理员，系统级（HKLM）的冗余项无法隐藏。`n仍要隐藏当前用户下的冗余项吗？',
            '一键隐藏', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        $targets = @($targets | Where-Object { $_.ScopeId -like 'CU_*' })
    }
    $answer = [System.Windows.Forms.MessageBox]::Show(
        '将隐藏常见冗余项和第三方 Shell 扩展（WPS、夸克、小米互传、QQ音乐等），不删除，可恢复。`n继续吗？',
        '一键隐藏', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $changed = 0
    $backedUp = @{}
    try {
        foreach ($t in $targets) {
            $scope = Get-RealScopes | Where-Object { $_.Id -eq $t.ScopeId } | Select-Object -First 1
            if (-not $scope) { continue }
            if ($t.IsShellEx) {
                $base = Get-ShellExPath $scope
                if (-not $backedUp.ContainsKey($base)) { Backup-RegPath -RegPath $base -Tag 'CLEAN_SHELL' | Out-Null; $backedUp[$base] = $true }
                $parent = Get-RegistryKey $scope $true $true
                $sub = $parent.OpenSubKey($t.Key, $true)
                if ($sub) {
                    if (-not $t.Key.StartsWith('-')) {
                        Rename-RegKey -RegPath ($base + '\' + $t.Key) -NewName ('-' + $t.Key)
                        $changed++
                    }
                    $sub.Close()
                }
                $parent.Close()
            } else {
                if (-not $backedUp.ContainsKey($scope.RegPath)) { Backup-RegPath -RegPath $scope.RegPath -Tag 'CLEAN' | Out-Null; $backedUp[$scope.RegPath] = $true }
                $parent = Get-RegistryKey $scope $true
                $sub = $parent.OpenSubKey($t.Key, $true)
                if ($sub) {
                    if ($null -eq $sub.GetValue('ProgrammaticAccessOnly')) {
                        $sub.SetValue('ProgrammaticAccessOnly', '', [Microsoft.Win32.RegistryValueKind]::String)
                        $changed++
                    }
                    $sub.Close()
                }
                $parent.Close()
            }
        }
        Refresh-Shell; Reload-List
        [System.Windows.Forms.MessageBox]::Show(('已隐藏 {0} 项。' -f $changed),'完成',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
    } catch { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'操作失败',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null }
})

$btnUnhide.Add_Click({
    $answer = [System.Windows.Forms.MessageBox]::Show(
        '将恢复显示所有被本工具隐藏的菜单项和 Shell 扩展。继续吗？',
        '恢复显示', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $changed = 0
    $backedUp = @{}
    try {
        foreach ($scope in Get-RealScopes) {
            if ($scope.Hive -eq 'HKLM' -and -not (Test-IsAdmin)) { continue }
            $parent = Get-RegistryKey $scope $true
            if ($parent) {
                $scopeChanged = $false
                foreach ($name in $parent.GetSubKeyNames()) {
                    $sub = $parent.OpenSubKey($name, $true)
                    if ($sub -and $null -ne $sub.GetValue('ProgrammaticAccessOnly')) {
                        if (-not $scopeChanged) { Backup-RegPath -RegPath $scope.RegPath -Tag 'UNHIDE' | Out-Null; $scopeChanged = $true }
                        $sub.DeleteValue('ProgrammaticAccessOnly', $false)
                        $changed++
                    }
                    if ($sub) { $sub.Close() }
                }
                $parent.Close()
            }
            $sxParent = Get-RegistryKey $scope $true $true
            if ($sxParent) {
                $sxBase = Get-ShellExPath $scope
                foreach ($name in $sxParent.GetSubKeyNames()) {
                    if ($name.StartsWith('-')) {
                        if (-not $backedUp.ContainsKey($sxBase)) { Backup-RegPath -RegPath $sxBase -Tag 'UNHIDE_SHELL' | Out-Null; $backedUp[$sxBase] = $true }
                        Rename-RegKey -RegPath ($sxBase + '\' + $name) -NewName $name.Substring(1)
                        $changed++
                    }
                }
                $sxParent.Close()
            }
        }
        Refresh-Shell; Reload-List
        [System.Windows.Forms.MessageBox]::Show(('已恢复 {0} 项。' -f $changed),'完成',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
    } catch { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'操作失败',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null }
})

$btnBackup.Add_Click({
    try {
        $dir = Join-Path $env:LOCALAPPDATA 'ContextMenuManager\backups'
        $files = @()
        foreach ($scope in Get-RealScopes) {
            if ($scope.Hive -eq 'HKLM' -and -not (Test-IsAdmin)) { continue }
            $files += Backup-RegPath -RegPath $scope.RegPath -Tag 'FULLBACKUP'
            $sx = Get-ShellExPath $scope
            if (Test-Path -LiteralPath (Convert-RegPathToProvider $sx)) { $files += Backup-RegPath -RegPath $sx -Tag 'FULLBACKUP_SHELL' }
        }
        $files += Backup-RegPath -RegPath 'HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}' -Tag 'STYLEBACKUP'
        Refresh-Shell
        [System.Windows.Forms.MessageBox]::Show(('备份完成，共 {0} 个文件。`n目录：{1}' -f $files.Count, $dir),'完成',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
    } catch { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'备份失败',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null }
})

$btnRestore.Add_Click({
    $dir = Join-Path $env:LOCALAPPDATA 'ContextMenuManager\backups'
    if (-not (Test-Path -LiteralPath $dir)) {
        [System.Windows.Forms.MessageBox]::Show('还没有备份文件。','提示',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
        return
    }
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.InitialDirectory = $dir
    $ofd.Filter = '注册表备份 (*.reg)|*.reg'
    if ($ofd.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) { return }
    $answer = [System.Windows.Forms.MessageBox]::Show(
        '恢复备份会覆盖当前相关注册表设置，确定继续吗？',
        '确认恢复', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    try {
        $out = & reg.exe import $ofd.FileName 2>&1
        if ($LASTEXITCODE -ne 0) { throw ($out -join [Environment]::NewLine) }
        Refresh-Shell; Reload-List
        $lblStyle.Text = '当前风格：' + (Get-StyleText)
        [System.Windows.Forms.MessageBox]::Show('备份已恢复。建议重启资源管理器。','完成',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
    } catch { [System.Windows.Forms.MessageBox]::Show($_.Exception.Message,'恢复失败',[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null }
})

Reload-List
if ($GuiTest) {
    $form.Dispose()
    Write-Output 'GUI OK'
    exit 0
}
[void]$form.ShowDialog()
