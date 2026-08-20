#Requires -Version 5.0
# =====================================================================
#  VMwareWorkstation一键汉化工具 - 内核脚本 (v1.2.1)
#  仓库: https://github.com/Dylan37670/VMware-Workstation-Hanhua-Tool
#  原理(社区已验证, 适用于 25H2 / 25H2u1 / 26H1 等新命名体系版本):
#    1) 把旧版(17.6.4)的中文语言文件放入安装目录 messages\zh_CN\
#       (vmappsdk-zh_CN.dll / vmui-zh_CN.dll / vmware.vmsg)
#    2) 在 %APPDATA%\VMware\preferences.ini 设置 pref.locale = "zh_CN"
#    3) 重启 VMware
#  语言包来源: 仅使用打包在 bat 内的内置语言包, 全程离线, 不联网。
#  内置语言包: 提取自 VMware Workstation 官方安装包 17.6.4-24832109
#    (安装目录 messages\zh_CN\ 三件套, 版权归 VMware/Broadcom, 仅供个人学习研究)
#  本脚本通常由 .bat 启动器调用; 也支持自动化模式: $env:VMW_AUTO=hanhua/restore
# =====================================================================
param([string]$Auto = '')

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$Script:Headless = $false
if ($Auto -in @('hanhua', 'restore')) { $Script:Headless = $true }
$Script:RelaunchedElevated = $false

# ---------- 路径 ----------
$Script:ToolVersion  = '1.2.1'
$Script:DouyinUrl    = 'https://www.douyin.com/user/MS4wLjABAAAAyjtwSVzqumIDxuELwcA9B2B8A5aGBSwY_OF3CHmb3ru8_zDcINALi6-sDowwWMgc?from_tab_name=main'
$Script:BilibiliUrl  = 'https://space.bilibili.com/1161891017?spm_id_from=333.1387.follow.user_card.click'
$Script:VMwareDir = ($env:VMW_DIR -replace '\\+$', '')
if (-not $Script:VMwareDir) { $Script:VMwareDir = $PSScriptRoot }

$Script:BackupPrefix   = 'vmware_zhcn_backup_'
$Script:LocaleDir      = 'zh_CN'                       # messages 下的中文目录名
$Script:AppDataVMware  = Join-Path $env:APPDATA 'VMware'
$Script:PrefsFile      = Join-Path $Script:AppDataVMware 'preferences.ini'
$Script:LogBox         = $null

# 语言包完整性要求
$Script:PackRequired = @(
    @{ Name = 'vmappsdk-zh_CN.dll'; Min = 5MB;  Hash = '5E6BB72D90562A2CB20B10A8D92E4A4ACEB4A0265396AA85265DC37934302FF7' },
    @{ Name = 'vmui-zh_CN.dll';     Min = 50KB; Hash = 'EB184CBF2620CF78A2115981EECE6A605CCD9EDBC09F0DC22A3F30AE5E52876E' },
    @{ Name = 'vmware.vmsg';        Min = 100KB; Hash = '1B0D67EC612C1EE3999D6E739363E191654F02BB699CAD9D4868EB72FD526C7D' }
)

# =====================================================================
#  日志 / 提示
# =====================================================================
function Write-Log {
    param([string]$Msg)
    $line = '[' + (Get-Date -Format 'HH:mm:ss') + '] ' + $Msg
    if ($env:VMW_LOG) { try { [IO.File]::AppendAllText($env:VMW_LOG, $line + [Environment]::NewLine) } catch { } }
    if ($Script:LogBox) {
        $Script:LogBox.AppendText($line + [Environment]::NewLine)
        $Script:LogBox.SelectionStart = $Script:LogBox.TextLength
        $Script:LogBox.ScrollToCaret()
    } else {
        try { [Console]::WriteLine($line) } catch { }
    }
}

function Show-Msg {
    param([string]$Text, [string]$Title = 'VMwareWorkstation一键汉化工具', [string]$Type = 'Info')
    if ($Script:Headless) { Write-Log "GUI提示($Type): $Text"; return }
    $icon = [System.Windows.Forms.MessageBoxIcon]::Information
    if ($Type -eq 'Warn') { $icon = [System.Windows.Forms.MessageBoxIcon]::Warning }
    if ($Type -eq 'Err')  { $icon = [System.Windows.Forms.MessageBoxIcon]::Error }
    [System.Windows.Forms.MessageBox]::Show($Text, $Title, [System.Windows.Forms.MessageBoxButtons]::OK, $icon) | Out-Null
}

function Open-PublisherPage {
    param([string]$Url, [string]$Platform)
    if ([string]::IsNullOrWhiteSpace($Url)) {
        Show-Msg "作者尚未配置 $Platform 主页链接。" '作者 / 教程 / 反馈' 'Warn'
        return
    }
    try { Start-Process $Url } catch { Show-Msg "无法打开 $Platform 链接：$($_.Exception.Message)" '错误' 'Err' }
}

function Test-IsAdmin {
    $id = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $p  = New-Object System.Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-DirectoryWritable {
    param([string]$Path)
    $probe = Join-Path $Path ('.__vmw_write_probe_' + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [IO.File]::WriteAllText($probe, 'ok', [Text.Encoding]::ASCII)
        Remove-Item $probe -Force -ErrorAction SilentlyContinue
        return $true
    } catch {
        Remove-Item $probe -Force -ErrorAction SilentlyContinue
        return $false
    }
}

function Request-Elevation {
    if (Test-IsAdmin) { return $false }
    $self = $env:VMW_SELF
    if (-not $self -or -not (Test-Path $self)) { return $false }
    try {
        Start-Process -FilePath $self -Verb RunAs
        $Script:RelaunchedElevated = $true
        return $true
    } catch {
        Write-Log '未获得管理员权限，已取消操作。'
        return $false
    }
}

function Ensure-VMwareWritable {
    param([string]$VmDir)
    if (Test-DirectoryWritable $VmDir) { return $true }
    Write-Log 'VMware 安装目录需要管理员权限，正在请求 UAC 授权...'
    [void](Request-Elevation)
    return $false
}

# =====================================================================
#  版本检测
# =====================================================================
function Get-VMwareInfo {
    $exe = Join-Path $Script:VMwareDir 'vmware.exe'
    if (Test-Path $exe) {
        $vi = (Get-Item $exe).VersionInfo
        return [pscustomobject]@{ Dir = $Script:VMwareDir; FileVersion = $vi.FileVersion; ProductVersion = $vi.ProductVersion }
    }
    $regs = @('HKLM:\SOFTWARE\WOW6432Node\VMware, Inc.\VMware Workstation',
              'HKLM:\SOFTWARE\VMware, Inc.\VMware Workstation')
    foreach ($r in $regs) {
        if (Test-Path $r) {
            $p = (Get-ItemProperty $r -ErrorAction SilentlyContinue).InstallPath
            if ($p -and (Test-Path (Join-Path $p 'vmware.exe'))) {
                $vi = (Get-Item (Join-Path $p 'vmware.exe')).VersionInfo
                return [pscustomobject]@{ Dir = $p; FileVersion = $vi.FileVersion; ProductVersion = $vi.ProductVersion }
            }
        }
    }
    $commons = @((Join-Path ${env:ProgramFiles(x86)} 'VMware\VMware Workstation'),
                 (Join-Path $env:ProgramFiles 'VMware\VMware Workstation'),
                 (Join-Path ${env:ProgramFiles(x86)} 'VMware\VMware Workstation Pro'),
                 (Join-Path $env:ProgramFiles 'VMware\VMware Workstation Pro'))
    foreach ($c in $commons) {
        if (Test-Path (Join-Path $c 'vmware.exe')) {
            $vi = (Get-Item (Join-Path $c 'vmware.exe')).VersionInfo
            return [pscustomobject]@{ Dir = $c; FileVersion = $vi.FileVersion; ProductVersion = $vi.ProductVersion }
        }
    }
    return $null
}

function Get-VersionLabel {
    param([string]$FileVersion)
    if ($FileVersion -match '^(\d+)\.(\d+)(?:\.(\d+))?') {
        $maj = [int]$Matches[1]; $min = [int]$Matches[2]
        $patch = 0
        if ($Matches[3]) { $patch = [int]$Matches[3] }
        if ($maj -eq 17)                                    { return '17x' }
        if ($maj -eq 25 -and $min -eq 0 -and $patch -eq 0)  { return '25H2' }
        if ($maj -eq 25)                                    { return '25H2u1' }
        if ($maj -eq 26)                                    { return '26H1' }
        return 'other'
    }
    return 'unknown'
}

# =====================================================================
#  进程检查
# =====================================================================
function Test-VMwareRunning {
    return [bool](Get-Process -Name 'vmware', 'vmware-vmx' -ErrorAction SilentlyContinue)
}

function Confirm-StopVMware {
    if (-not (Test-VMwareRunning)) { return $true }
    if ($Script:Headless) {
        Write-Log '警告: VMware 或虚拟机正在运行，请先正常关机并退出 VMware 后再执行。'
        return $false
    }
    [System.Windows.Forms.MessageBox]::Show(
        "检测到 VMware 或虚拟机正在运行。`r`n`r`n请先让所有虚拟机正常关机，再完全退出 VMware，然后重新点击操作。",
        '请先关闭 VMware', [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
    return $false
}

# =====================================================================
#  语言包识别 (本地)
# =====================================================================
function Find-ZhCnDir {
    # 在 Root 下寻找包含三件套(vmappsdk-zh_CN.dll 等)的目录
    param([string]$Root)
    if (-not (Test-Path $Root)) { return $null }
    $vmMessages = Join-Path $Script:VMwareDir 'messages'
    $vmMessagesPrefix = $vmMessages + [IO.Path]::DirectorySeparatorChar
    $cands = @(Get-ChildItem -Path $Root -Recurse -Depth 3 -Directory -ErrorAction SilentlyContinue |
        Where-Object {
            $_.Name -eq $Script:LocaleDir -and
            (Test-Path (Join-Path $_.FullName 'vmappsdk-zh_CN.dll')) -and
            $_.FullName -ne $vmMessages -and
            -not $_.FullName.StartsWith($vmMessagesPrefix, [StringComparison]::OrdinalIgnoreCase) -and
            $_.FullName -notmatch [regex]::Escape($Script:BackupPrefix)
        })
    if ($cands.Count -gt 0) { return $cands[0].FullName }
    $dlls = @(Get-ChildItem -Path $Root -Recurse -Depth 3 -File -Filter 'vmappsdk-zh_CN.dll' -ErrorAction SilentlyContinue |
        Where-Object {
            $_.DirectoryName -ne $vmMessages -and
            -not $_.DirectoryName.StartsWith($vmMessagesPrefix, [StringComparison]::OrdinalIgnoreCase) -and
            $_.DirectoryName -notmatch [regex]::Escape($Script:BackupPrefix)
        })
    if ($dlls.Count -gt 0) { return $dlls[0].DirectoryName }
    return $null
}

function Get-FileSha256 {
    param([string]$Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    $stream = $null
    try {
        $stream = [IO.File]::OpenRead($Path)
        return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '')
    } finally {
        if ($stream) { $stream.Dispose() }
        $sha.Dispose()
    }
}

function Test-PackComplete {
    param([string]$Dir)
    foreach ($req in $Script:PackRequired) {
        $f = Join-Path $Dir $req.Name
        if (-not (Test-Path $f)) { return $false }
        $len = (Get-Item $f).Length
        if ($len -lt $req.Min) { return $false }
        if ((Get-FileSha256 $f) -ne $req.Hash) { return $false }
    }
    return $true
}

function Get-EmbeddedPack {
    # 读取 bat 尾部内嵌的 zh_CN.zip (仅用内置, 无需联网) 并解压, 返回包含三件套的目录
    $self = $env:VMW_SELF
    if (-not $self -or -not (Test-Path $self)) { return $null }
    $zip = $null
    $extract = $null
    try {
        $lines = [IO.File]::ReadAllLines($self)
        $idx = [Array]::IndexOf($lines, '__DSH_PAYLOAD_ZIP__')
        if ($idx -lt 0) { return $null }
        $b64 = ($lines[($idx + 1)..($lines.Count - 1)] -join '')
        if ([string]::IsNullOrWhiteSpace($b64)) { return $null }
        $zip = Join-Path $env:TEMP ('vmw_embedded_' + [guid]::NewGuid().ToString('N') + '.zip')
        [IO.File]::WriteAllBytes($zip, [Convert]::FromBase64String($b64))
        $extract = Join-Path $env:TEMP ('vmw_embedded_x_' + [guid]::NewGuid().ToString('N'))
        Expand-Archive -Path $zip -DestinationPath $extract -Force
        Remove-Item $zip -Force -ErrorAction SilentlyContinue
        $zip = $null
        $dir = Find-ZhCnDir $extract
        if ($dir -and (Test-PackComplete $dir)) { return $dir }
    } catch {
        Write-Log "读取内嵌语言包失败: $($_.Exception.Message)"
    }
    if ($zip) { Remove-Item $zip -Force -ErrorAction SilentlyContinue }
    if ($extract) { Remove-Item $extract -Recurse -Force -ErrorAction SilentlyContinue }
    return $null
}

# =====================================================================
#  备份 / 恢复
# =====================================================================
function New-Backup {
    param([string]$VmDir)
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $dest  = Join-Path $VmDir ($Script:BackupPrefix + $stamp)
    New-Item -ItemType Directory -Path $dest -Force | Out-Null
    $msgsDir = Join-Path $VmDir 'messages'
    if (Test-Path $msgsDir) {
        Copy-Item $msgsDir (Join-Path $dest 'messages') -Recurse -Force
    }
    if (Test-Path $Script:PrefsFile) {
        try { Copy-Item $Script:PrefsFile (Join-Path $dest 'preferences.ini') -Force }
        catch {
            Write-Log "备份 preferences.ini 失败，已停止汉化: $($_.Exception.Message)"
            throw
        }
    } else {
        New-Item -ItemType File -Path (Join-Path $dest 'preferences.missing') -Force | Out-Null
    }
    return $dest
}

function Invoke-Restore {
    param([string]$VmDir)
    # 图形界面启动器会把脚本解压到临时目录；恢复时必须重新定位 VMware，
    # 不能把该临时目录误认为安装目录。
    $vm = Get-VMwareInfo
    if ($vm) {
        $VmDir = $vm.Dir
        $Script:VMwareDir = $vm.Dir
    }
    if (-not (Test-Path (Join-Path $VmDir 'vmware.exe'))) {
        return '错误: 未找到 vmware.exe，无法确定需要恢复的 VMware 安装目录。'
    }
    if (-not (Confirm-StopVMware)) { return '已取消: 请先关闭 VMware 再恢复。' }
    if (-not (Ensure-VMwareWritable $VmDir)) {
        if ($Script:RelaunchedElevated) { return '正在以管理员权限重新启动工具...' }
        return '错误: VMware 安装目录没有写入权限。'
    }
    $msgsDir = Join-Path $VmDir 'messages'
    $liveZhDir = Join-Path $msgsDir $Script:LocaleDir
    $backups = @(Get-ChildItem $VmDir -Directory -Filter ($Script:BackupPrefix + '*') -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending)
    if ($backups.Count -eq 0) { return '未找到任何备份, 无法恢复。' }

    # 选择最近一次不含“本工具语言包”的备份作为原始状态。恢复时只处理 zh_CN，
    # 不覆盖其他 messages 子目录，避免 VMware 升级后被旧备份降级。
    $b = $backups | Where-Object {
        -not (Test-PackComplete (Join-Path $_.FullName "messages\$($Script:LocaleDir)"))
    } | Select-Object -First 1
    $cleanupOnly = $false
    if (-not $b) {
        $b = $backups[0]
        $cleanupOnly = $true
        Write-Log '未找到干净的汉化前备份，将仅移除本工具写入的语言包与语言偏好。'
    }
    Write-Log "找到备份: $($b.Name)"

    if ((Test-Path $liveZhDir) -and -not (Test-PackComplete $liveZhDir)) {
        return "错误: 当前 messages\$($Script:LocaleDir) 不是本工具写入的语言包，为避免误删已停止恢复。"
    }

    $srcZhDir = Join-Path $b.FullName "messages\$($Script:LocaleDir)"
    $tmpZhDir = Join-Path $msgsDir ('.zh_CN_restore_tmp_' + [guid]::NewGuid().ToString('N'))
    $oldZhDir = Join-Path $msgsDir ('.zh_CN_restore_old_' + [guid]::NewGuid().ToString('N'))
    if (-not $cleanupOnly -and (Test-Path $srcZhDir)) {
        Copy-Item $srcZhDir $tmpZhDir -Recurse -Force
    }
    try {
        if (Test-Path $liveZhDir) { Move-Item $liveZhDir $oldZhDir }
        if (Test-Path $tmpZhDir) { Move-Item $tmpZhDir $liveZhDir }
    } catch {
        if (-not (Test-Path $liveZhDir) -and (Test-Path $oldZhDir)) {
            Move-Item $oldZhDir $liveZhDir -ErrorAction SilentlyContinue
        }
        if (Test-Path $tmpZhDir) { Remove-Item $tmpZhDir -Recurse -Force -ErrorAction SilentlyContinue }
        throw
    }
    if (Test-Path $oldZhDir) {
        try { Remove-Item $oldZhDir -Recurse -Force }
        catch { Write-Log "警告: 无法清理临时旧语言目录: $oldZhDir" }
    }

    $pref = Join-Path $b.FullName 'preferences.ini'
    if (-not $cleanupOnly -and (Test-Path $pref)) {
        try {
            if (-not (Test-Path $Script:AppDataVMware)) { New-Item -ItemType Directory -Path $Script:AppDataVMware -Force | Out-Null }
            Copy-Item $pref $Script:PrefsFile -Force
            Write-Log '已还原语言偏好设置 preferences.ini。'
        } catch {
            Write-Log "还原 preferences.ini 失败: $($_.Exception.Message)"
            throw
        }
    } else {
        Remove-PrefLocale
    }
    return '已恢复英文界面。'
}

# =====================================================================
#  汉化
# =====================================================================
function Remove-PrefLocale {
    if (-not (Test-Path $Script:PrefsFile)) { return }
    try {
        $lines = @(Get-Content $Script:PrefsFile | Where-Object { $_ -notmatch '^\s*pref\.locale\s*=' })
        if ($lines.Count -eq 0) {
            Remove-Item $Script:PrefsFile -Force
        } else {
            [IO.File]::WriteAllLines($Script:PrefsFile, $lines, (New-Object System.Text.UTF8Encoding($false)))
        }
        Write-Log '已移除汉化工具写入的语言偏好。'
    } catch {
        Write-Log "清理语言偏好失败: $($_.Exception.Message)"
        throw
    }
}

function Set-PrefLocale {
    param([string]$Locale)
    if (-not (Test-Path $Script:PrefsFile)) {
        New-Item -ItemType Directory -Path $Script:AppDataVMware -Force | Out-Null
        New-Item -ItemType File -Path $Script:PrefsFile -Force | Out-Null
    }
    $lines = @(Get-Content $Script:PrefsFile)
    $newLine = "pref.locale = `"$Locale`""
    $idx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*pref\.locale\s*=') { $idx = $i; break }
    }
    if ($idx -ge 0) { $lines[$idx] = $newLine } else { $lines += $newLine }
    try {
        [IO.File]::WriteAllLines($Script:PrefsFile, $lines, (New-Object System.Text.UTF8Encoding($false)))
        Write-Log "已写入语言偏好: $newLine"
    } catch {
        Write-Log "写入语言偏好失败: $($_.Exception.Message)"
        throw
    }
}

function Invoke-Hanhua {
    $vm = Get-VMwareInfo
    if (-not $vm) { return '错误: 未找到 vmware.exe。请确认 VMware Workstation 已安装；非标准安装路径可将工具放到安装根目录后重试。' }
    $Script:VMwareDir = $vm.Dir
    $label = Get-VersionLabel $vm.FileVersion
    Write-Log ("检测到 VMware Workstation: 版本 {0}  (识别为: {1})" -f $vm.FileVersion, $label)
    Write-Log "安装目录: $($vm.Dir)"

    if ($label -eq '17x') {
        Write-Log '提示: 17.x 可在 编辑 -> 首选项 -> 语言 中切换界面语言。'
        return '17.x 官方自带简体中文，无需汉化。'
    }
    if ($label -eq 'unknown' -or $label -eq 'other') {
        if (-not $Script:Headless) {
            $r = [System.Windows.Forms.MessageBox]::Show(
                "未能确认版本 ($($vm.FileVersion))。仍要尝试汉化吗? (若失败请检查语言包是否匹配)",
                '版本未知', [System.Windows.Forms.MessageBoxButtons]::YesNo,
                [System.Windows.Forms.MessageBoxIcon]::Question)
            if ($r -ne [System.Windows.Forms.DialogResult]::Yes) { return '已取消。' }
        } else {
            return "错误: 自动化模式不处理无法识别的版本 ($($vm.FileVersion))。"
        }
    }

    if (-not (Confirm-StopVMware)) { return '已取消: 请先关闭 VMware 再汉化。' }
    if (-not (Ensure-VMwareWritable $vm.Dir)) {
        if ($Script:RelaunchedElevated) { return '正在以管理员权限重新启动工具...' }
        return '错误: VMware 安装目录没有写入权限。'
    }

    $msgsDir = Join-Path $vm.Dir 'messages'
    if (-not (Test-Path $msgsDir)) { New-Item -ItemType Directory -Path $msgsDir -Force | Out-Null }

    # ---- 1) 语言包: 仅使用工具内置语言包 ----
    Write-Log '使用工具内置语言包...'
    $zhDir = Get-EmbeddedPack

    if (-not $zhDir -or -not (Test-PackComplete $zhDir)) {
        return ('错误: 工具内置语言包缺失或损坏, 无法汉化。`n' +
                '请重新从原来源下载本工具(语言包已打包在 bat 内, 无需联网)。')
    }

    # ---- 3) 备份 ----
    $backup = New-Backup $vm.Dir
    Write-Log "已备份 -> $backup"

    # ---- 4) 写入 messages\zh_CN ----
    $target = Join-Path $msgsDir $Script:LocaleDir
    if (-not (Test-Path $target)) { New-Item -ItemType Directory -Path $target -Force | Out-Null }
    try {
        foreach ($req in $Script:PackRequired) {
            $src = Join-Path $zhDir $req.Name
            if (Test-Path $src) {
                Copy-Item $src $target -Force
                Write-Log "已写入: messages\$($Script:LocaleDir)\$($req.Name)  ($((Get-Item (Join-Path $target $req.Name)).Length) bytes)"
            }
        }
    } finally {
        # 内嵌包解压到专用临时目录；复制结束后立即清理。
        Remove-Item $zhDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    Set-PrefLocale $Script:LocaleDir

    # 详细信息写入日志, 弹窗只保留一句话
    if ($label -eq '26H1') {
        Write-Log '提示: 26H1 新增界面的部分内容无中文翻译属正常现象。'
    }
    Write-Log '提示: 若仍是英文, 请确认 preferences.ini 中存在 pref.locale = "zh_CN" 后重试。'
    return '汉化完成！请重启 VMware，界面即为简体中文。'
}

# =====================================================================
#  图形界面
# =====================================================================
function Show-GUI {
    param($VmInfo)
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "VMwareWorkstation一键汉化工具 v$($Script:ToolVersion)"
    $form.ClientSize = New-Object System.Drawing.Size(840, 620)
    $form.StartPosition = 'CenterScreen'
    $form.MinimumSize = New-Object System.Drawing.Size(680, 500)
    $form.MaximizeBox = $true
    $form.MinimizeBox = $true
    $form.FormBorderStyle = 'Sizable'
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::Dpi
    $form.BackColor = [System.Drawing.Color]::FromArgb(245, 247, 250)
    $form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)

    $nav = New-Object System.Windows.Forms.Panel
    $nav.Dock = 'Left'
    $nav.Width = 190
    $nav.BackColor = [System.Drawing.Color]::FromArgb(27, 42, 67)
    $form.Controls.Add($nav)

    $brand = New-Object System.Windows.Forms.Label
    $brand.Location = New-Object System.Drawing.Point(22, 30)
    $brand.Size = New-Object System.Drawing.Size(150, 54)
    $brand.ForeColor = [System.Drawing.Color]::White
    $brand.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 14, [System.Drawing.FontStyle]::Bold)
    $brand.Text = "VMware`r`n汉化工具"
    $nav.Controls.Add($brand)

    $navHint = New-Object System.Windows.Forms.Label
    $navHint.Location = New-Object System.Drawing.Point(23, 104)
    $navHint.Size = New-Object System.Drawing.Size(145, 64)
    $navHint.ForeColor = [System.Drawing.Color]::FromArgb(190, 204, 221)
    $navHint.Text = "离线语言包`r`n自动备份，可随时恢复"
    $nav.Controls.Add($navHint)

    $navFoot = New-Object System.Windows.Forms.Label
    $navFoot.Location = New-Object System.Drawing.Point(23, 525)
    $navFoot.Size = New-Object System.Drawing.Size(150, 70)
    $navFoot.ForeColor = [System.Drawing.Color]::FromArgb(150, 174, 202)
    $navFoot.Text = "v$($Script:ToolVersion)`r`n适用于 25H2 / 26H1`r`n重启 VMware 后生效"
    $navFoot.Anchor = 'Bottom, Left'
    $nav.Controls.Add($navFoot)

    $publisherTitle = New-Object System.Windows.Forms.Label
    $publisherTitle.Location = New-Object System.Drawing.Point(23, 207)
    $publisherTitle.Size = New-Object System.Drawing.Size(145, 22)
    $publisherTitle.ForeColor = [System.Drawing.Color]::FromArgb(190, 204, 221)
    $publisherTitle.Text = '作者 / 教程 / 反馈'
    $nav.Controls.Add($publisherTitle)

    $douyinLink = New-Object System.Windows.Forms.LinkLabel
    $douyinLink.Location = New-Object System.Drawing.Point(23, 235)
    $douyinLink.Size = New-Object System.Drawing.Size(60, 22)
    $douyinLink.Text = '抖音'
    $douyinLink.LinkColor = [System.Drawing.Color]::FromArgb(118, 190, 255)
    $douyinLink.ActiveLinkColor = [System.Drawing.Color]::White
    $douyinLink.Add_LinkClicked({ Open-PublisherPage $Script:DouyinUrl '抖音' })
    $nav.Controls.Add($douyinLink)

    $bilibiliLink = New-Object System.Windows.Forms.LinkLabel
    $bilibiliLink.Location = New-Object System.Drawing.Point(91, 235)
    $bilibiliLink.Size = New-Object System.Drawing.Size(60, 22)
    $bilibiliLink.Text = 'B站'
    $bilibiliLink.LinkColor = [System.Drawing.Color]::FromArgb(118, 190, 255)
    $bilibiliLink.ActiveLinkColor = [System.Drawing.Color]::White
    $bilibiliLink.Add_LinkClicked({ Open-PublisherPage $Script:BilibiliUrl 'B站' })
    $nav.Controls.Add($bilibiliLink)

    $content = New-Object System.Windows.Forms.Panel
    # 不使用 Fill 停靠，避免与左侧栏重叠；窗口放大时内容区域随右边界扩展。
    $content.Location = New-Object System.Drawing.Point(190, 0)
    $content.Size = New-Object System.Drawing.Size(650, 620)
    $content.Anchor = 'Top, Bottom, Left, Right'
    $form.Controls.Add($content)

    $title = New-Object System.Windows.Forms.Label
    $title.Location = New-Object System.Drawing.Point(24, 20)
    $title.Size = New-Object System.Drawing.Size(500, 29)
    $title.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 16, [System.Drawing.FontStyle]::Bold)
    $title.ForeColor = [System.Drawing.Color]::FromArgb(35, 48, 65)
    $title.Text = 'VMware Workstation 汉化'
    $content.Controls.Add($title)

    $subtitle = New-Object System.Windows.Forms.Label
    $subtitle.Location = New-Object System.Drawing.Point(26, 53)
    $subtitle.Size = New-Object System.Drawing.Size(500, 22)
    $subtitle.ForeColor = [System.Drawing.Color]::FromArgb(101, 113, 128)
    $subtitle.Text = '开始前请退出 VMware；操作前会自动创建完整备份。'
    $content.Controls.Add($subtitle)

    $statusCard = New-Object System.Windows.Forms.Panel
    $statusCard.Location = New-Object System.Drawing.Point(24, 88)
    $statusCard.Size = New-Object System.Drawing.Size(602, 78)
    $statusCard.BackColor = [System.Drawing.Color]::White
    $statusCard.BorderStyle = 'FixedSingle'
    $statusCard.Anchor = 'Top, Left, Right'
    $content.Controls.Add($statusCard)

    $lblInfo = New-Object System.Windows.Forms.Label
    $lblInfo.Location = New-Object System.Drawing.Point(15, 12)
    $lblInfo.Size = New-Object System.Drawing.Size(570, 53)
    $lblInfo.TextAlign = 'MiddleLeft'
    $lblInfo.ForeColor = [System.Drawing.Color]::FromArgb(55, 68, 84)
    if ($VmInfo) {
        $lbl = Get-VersionLabel $VmInfo.FileVersion
        $lblInfo.Text = "已检测到 VMware Workstation $($VmInfo.FileVersion)  ·  $lbl`r`n$($VmInfo.Dir)"
    } else {
        $lblInfo.Text = '未检测到 VMware Workstation。`r`n请把本工具放到含 vmware.exe 的安装目录后再试。'
    }
    $statusCard.Controls.Add($lblInfo)

    $actionsLabel = New-Object System.Windows.Forms.Label
    $actionsLabel.Location = New-Object System.Drawing.Point(24, 183)
    $actionsLabel.Size = New-Object System.Drawing.Size(300, 22)
    $actionsLabel.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10, [System.Drawing.FontStyle]::Bold)
    $actionsLabel.Text = '选择操作'
    $content.Controls.Add($actionsLabel)

    $btnHanhua = New-Object System.Windows.Forms.Button
    $btnHanhua.Text = '一键汉化  ›'
    $btnHanhua.Location = New-Object System.Drawing.Point(24, 211)
    $btnHanhua.Size = New-Object System.Drawing.Size(293, 62)
    $btnHanhua.FlatStyle = 'Flat'
    $btnHanhua.FlatAppearance.BorderSize = 0
    $btnHanhua.BackColor = [System.Drawing.Color]::FromArgb(25, 118, 210)
    $btnHanhua.ForeColor = [System.Drawing.Color]::White
    $btnHanhua.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 12, [System.Drawing.FontStyle]::Bold)
    $btnHanhua.Anchor = 'Top, Left'

    $btnRestore = New-Object System.Windows.Forms.Button
    $btnRestore.Text = '恢复原状  ›'
    $btnRestore.Location = New-Object System.Drawing.Point(333, 211)
    $btnRestore.Size = New-Object System.Drawing.Size(293, 62)
    $btnRestore.FlatStyle = 'Flat'
    $btnRestore.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(190, 199, 209)
    $btnRestore.BackColor = [System.Drawing.Color]::White
    $btnRestore.ForeColor = [System.Drawing.Color]::FromArgb(52, 69, 88)
    $btnRestore.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 12, [System.Drawing.FontStyle]::Bold)
    $btnRestore.Anchor = 'Top, Right'

    $btnExit = New-Object System.Windows.Forms.Button
    $btnExit.Text = '退出'
    $btnExit.Location = New-Object System.Drawing.Point(546, 574)
    $btnExit.Size = New-Object System.Drawing.Size(80, 30)
    $btnExit.FlatStyle = 'Flat'
    $btnExit.FlatAppearance.BorderSize = 0
    $btnExit.BackColor = $form.BackColor
    $btnExit.ForeColor = [System.Drawing.Color]::FromArgb(91, 104, 120)
    $btnExit.Anchor = 'Bottom, Right'

    $btnHanhua.Add_Click({
        $btnHanhua.Enabled = $false
        try {
            $r = Invoke-Hanhua
            Write-Log ('>>> ' + $r)
            if ($Script:RelaunchedElevated) { $form.Close(); return }
            Show-Msg $r
        } catch { Write-Log ('错误: ' + $_.Exception.Message); Show-Msg $_.Exception.Message '错误' 'Err' }
        finally { $btnHanhua.Enabled = $true }
    })
    $btnRestore.Add_Click({
        $btnRestore.Enabled = $false
        try {
            $r = Invoke-Restore $Script:VMwareDir
            Write-Log ('>>> ' + $r)
            if ($Script:RelaunchedElevated) { $form.Close(); return }
            Show-Msg $r
        } catch { Write-Log ('错误: ' + $_.Exception.Message); Show-Msg $_.Exception.Message '错误' 'Err' }
        finally { $btnRestore.Enabled = $true }
    })
    $btnExit.Add_Click({ $form.Close() })

    $content.Controls.Add($btnHanhua)
    $content.Controls.Add($btnRestore)
    $content.Controls.Add($btnExit)

    $logTitle = New-Object System.Windows.Forms.Label
    $logTitle.Location = New-Object System.Drawing.Point(24, 293)
    $logTitle.Size = New-Object System.Drawing.Size(300, 22)
    $logTitle.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10, [System.Drawing.FontStyle]::Bold)
    $logTitle.Text = '操作日志'
    $content.Controls.Add($logTitle)

    $txtLog = New-Object System.Windows.Forms.TextBox
    $txtLog.Multiline = $true
    $txtLog.ReadOnly = $true
    $txtLog.ScrollBars = 'Vertical'
    $txtLog.Location = New-Object System.Drawing.Point(24, 319)
    $txtLog.Size = New-Object System.Drawing.Size(602, 246)
    $txtLog.BorderStyle = 'FixedSingle'
    $txtLog.BackColor = [System.Drawing.Color]::White
    $txtLog.ForeColor = [System.Drawing.Color]::FromArgb(61, 75, 91)
    $txtLog.Font = New-Object System.Drawing.Font('Consolas', 9)
    $txtLog.Anchor = 'Top, Bottom, Left, Right'
    $content.Controls.Add($txtLog)
    $Script:LogBox = $txtLog

    # 根据内容区实际尺寸重排控件。缩小窗口时按钮等宽收缩，日志保留最小可用高度；
    # 放大或最大化时状态卡和日志自动铺满剩余空间。
    $updateLayout = {
        $contentWidth = $content.ClientSize.Width
        $contentHeight = $content.ClientSize.Height
        $usableWidth = [Math]::Max(360, $contentWidth - 48)
        $buttonGap = 16
        $buttonWidth = [Math]::Max(160, [Math]::Floor(($usableWidth - $buttonGap) / 2))

        $title.Width = $usableWidth
        $subtitle.Width = $usableWidth
        $statusCard.Width = $usableWidth
        $lblInfo.Width = [Math]::Max(330, $statusCard.ClientSize.Width - 30)

        $btnHanhua.Location = New-Object System.Drawing.Point(24, 211)
        $btnHanhua.Size = New-Object System.Drawing.Size($buttonWidth, 62)
        $btnRestore.Location = New-Object System.Drawing.Point((24 + $buttonWidth + $buttonGap), 211)
        $btnRestore.Size = New-Object System.Drawing.Size($buttonWidth, 62)

        $txtLog.Width = $usableWidth
        $txtLog.Height = [Math]::Max(78, $contentHeight - 374)
        $btnExit.Location = New-Object System.Drawing.Point(
            [Math]::Max(24, $contentWidth - $btnExit.Width - 24),
            [Math]::Max(405, $contentHeight - $btnExit.Height - 16)
        )
    }
    $content.Add_Resize($updateLayout)
    & $updateLayout

    Write-Log "欢迎使用 VMwareWorkstation一键汉化工具 v$($Script:ToolVersion)"
    Write-Log '使用: 点击 [一键汉化] 自动备份并写入简体中文; [一键恢复] 还原原状。'
    Write-Log '原理: 语言文件放入 messages\zh_CN, 并设置 pref.locale = "zh_CN"。'
    Write-Log '语言包: 已内置在工具内, 全程离线, 无需联网。'
    [void]$form.ShowDialog()
}

# =====================================================================
#  入口
# =====================================================================
$vm = Get-VMwareInfo
if ($vm) { $Script:VMwareDir = $vm.Dir }
if ($Script:Headless) {
    $result = if ($Auto -eq 'hanhua') { Invoke-Hanhua } else { Invoke-Restore $Script:VMwareDir }
    Write-Log $result
    if ($result -match '^(错误|已取消|未找到)') { throw $result }
    return
}
Show-GUI $vm
