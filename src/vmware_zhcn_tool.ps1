#Requires -Version 5.0
# =====================================================================
#  VMwareWorkstation一键汉化工具 - 内核脚本 (v1.2.4)
#  仓库: https://github.com/Dylan37670/VMware-Workstation-Hanhua-Tool
#  Copyright (C) 2026 Dylan37670
#  SPDX-License-Identifier: GPL-3.0-only
#  本工具免费提供，请勿付费购买 · 请认准官方仓库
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
$Script:ToolVersion  = '1.2.4'
$Script:DouyinUrl    = 'https://www.douyin.com/user/MS4wLjABAAAAyjtwSVzqumIDxuELwcA9B2B8A5aGBSwY_OF3CHmb3ru8_zDcINALi6-sDowwWMgc?from_tab_name=main'
$Script:BilibiliUrl  = 'https://space.bilibili.com/1161891017?spm_id_from=333.1387.follow.user_card.click'
$Script:RepoUrl      = 'https://github.com/Dylan37670/VMware-Workstation-Hanhua-Tool'
$Script:LicenseUrl   = 'https://github.com/Dylan37670/VMware-Workstation-Hanhua-Tool/blob/main/LICENSE'
$Script:VMwareDir = ($env:VMW_DIR -replace '\\+$', '')
if (-not $Script:VMwareDir) { $Script:VMwareDir = $PSScriptRoot }

$Script:BackupDirName  = 'vmware_zhcn_backup'
$Script:BackupPrefix   = 'vmware_zhcn_backup_'
$Script:ManifestName   = 'manifest.json'
$Script:ManifestId     = 'VMwareWorkstationHanhuaTool'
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

function ConvertTo-Utf8Base64 {
    param([AllowEmptyString()][string]$Value)
    if ($null -eq $Value) { $Value = '' }
    return [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Value))
}

function New-ElevationEncodedCommand {
    param(
        [Parameter(Mandatory = $true)][string]$SelfPath,
        [AllowEmptyString()][string]$AutoMode = '',
        [AllowEmptyString()][string]$LogPath = ''
    )
    # 路径和参数先转为 UTF-8 Base64，避免中文、空格和引号在二次启动时被命令行重新解释。
    $selfB64 = ConvertTo-Utf8Base64 $SelfPath
    $autoB64 = ConvertTo-Utf8Base64 $AutoMode
    $logB64 = ConvertTo-Utf8Base64 $LogPath
    $bootstrap = @"
`$decode = { param([string]`$value) [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(`$value)) }
`$selfPath = & `$decode '$selfB64'
`$autoMode = & `$decode '$autoB64'
`$logPath = & `$decode '$logB64'
if ([string]::IsNullOrEmpty(`$autoMode)) { Remove-Item Env:VMW_AUTO -ErrorAction SilentlyContinue } else { `$env:VMW_AUTO = `$autoMode }
if ([string]::IsNullOrEmpty(`$logPath)) { Remove-Item Env:VMW_LOG -ErrorAction SilentlyContinue } else { `$env:VMW_LOG = `$logPath }
& `$selfPath
exit `$LASTEXITCODE
"@
    return [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($bootstrap))
}

function Request-Elevation {
    if (Test-IsAdmin) { return $false }
    $self = $env:VMW_SELF
    if (-not $self -or -not (Test-Path $self)) { return $false }
    try {
        $encoded = New-ElevationEncodedCommand -SelfPath $self -AutoMode ([string]$env:VMW_AUTO) -LogPath ([string]$env:VMW_LOG)
        Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encoded) -Verb RunAs -WindowStyle Hidden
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
function Read-TextFilePreservingEncoding {
    param([string]$Path)
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false, $true)
    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{ Exists = $false; Lines = @(); Encoding = $utf8NoBom; EncodingName = 'UTF-8 无 BOM' }
    }

    $bytes = [IO.File]::ReadAllBytes($Path)
    $encoding = $null
    $name = ''
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        $encoding = New-Object System.Text.UTF8Encoding($true, $true)
        $name = 'UTF-8 BOM'
    } elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        $encoding = New-Object System.Text.UnicodeEncoding($false, $true, $true)
        $name = 'UTF-16 LE'
    } elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
        $encoding = New-Object System.Text.UnicodeEncoding($true, $true, $true)
        $name = 'UTF-16 BE'
    } else {
        try {
            [void]$utf8NoBom.GetString($bytes)
            $encoding = $utf8NoBom
            $name = 'UTF-8 无 BOM'
        } catch [System.Text.DecoderFallbackException] {
            $encoding = [Text.Encoding]::Default
            $name = '系统 ANSI (' + $encoding.WebName + ')'
        }
    }
    $lines = @([IO.File]::ReadAllLines($Path, $encoding))
    return [pscustomobject]@{ Exists = $true; Lines = $lines; Encoding = $encoding; EncodingName = $name }
}

function Write-TextFilePreservingEncoding {
    param([string]$Path, [string[]]$Lines, [Text.Encoding]$Encoding)
    if ($null -eq $Encoding) { $Encoding = New-Object System.Text.UTF8Encoding($false, $true) }
    [IO.File]::WriteAllLines($Path, $Lines, $Encoding)
}

function Get-PrefLocaleSnapshot {
    param([string]$Path)
    $textFile = Read-TextFilePreservingEncoding $Path
    if (-not $textFile.Exists) {
        return [pscustomobject]@{ FileExists = $false; Present = $false; Line = ''; Value = '' }
    }
    foreach ($line in @($textFile.Lines)) {
        if ($line -match '^\s*pref\.locale\s*=\s*(.*?)\s*$') {
            $value = $Matches[1].Trim().Trim('"').Trim("'")
            return [pscustomobject]@{ FileExists = $true; Present = $true; Line = $line; Value = $value }
        }
    }
    return [pscustomobject]@{ FileExists = $true; Present = $false; Line = ''; Value = '' }
}

function Set-PrefLocaleSnapshot {
    param($Snapshot)
    $textFile = Read-TextFilePreservingEncoding $Script:PrefsFile
    $existing = @($textFile.Lines | Where-Object { $_ -notmatch '^\s*pref\.locale\s*=' })
    if ([bool]$Snapshot.Present) {
        $line = [string]$Snapshot.Line
        if ([string]::IsNullOrWhiteSpace($line)) { $line = 'pref.locale = "' + [string]$Snapshot.Value + '"' }
        $existing += $line
    }
    if ($existing.Count -eq 0 -and -not [bool]$Snapshot.FileExists) {
        Remove-Item -LiteralPath $Script:PrefsFile -Force -ErrorAction SilentlyContinue
        return
    }
    if (-not (Test-Path -LiteralPath $Script:AppDataVMware)) {
        New-Item -ItemType Directory -Path $Script:AppDataVMware -Force | Out-Null
    }
    Write-TextFilePreservingEncoding $Script:PrefsFile ([string[]]$existing) $textFile.Encoding
}

function Get-DirectoryFileManifest {
    param([string]$Dir)
    if (-not (Test-Path -LiteralPath $Dir)) { return @() }
    $root = (Get-Item -LiteralPath $Dir).FullName.TrimEnd('\')
    $items = @()
    foreach ($file in @(Get-ChildItem -LiteralPath $root -File -Recurse -Force -ErrorAction Stop | Sort-Object FullName)) {
        $relative = $file.FullName.Substring($root.Length).TrimStart('\')
        $items += [pscustomobject]@{
            path = $relative
            length = [long]$file.Length
            sha256 = Get-FileSha256 $file.FullName
        }
    }
    return @($items)
}

function Test-DirectoryFileManifest {
    param([string]$Dir, $Files, [ref]$FailureReason, [switch]$AllowLegacyHiddenExtras)
    if ($null -ne $FailureReason) { $FailureReason.Value = '' }
    if (-not (Test-Path -LiteralPath $Dir -PathType Container)) {
        if ($null -ne $FailureReason) { $FailureReason.Value = "原始目录缺失: $Dir" }
        return $false
    }
    $expected = @($Files)
    $actual = @(Get-DirectoryFileManifest $Dir)
    if ($actual.Count -ne $expected.Count) {
        $legacyExtrasAreSafe = $false
        if ($AllowLegacyHiddenExtras -and $actual.Count -gt $expected.Count) {
            $legacyExtrasAreSafe = $true
            $root = (Get-Item -LiteralPath $Dir -Force).FullName.TrimEnd('\')
            foreach ($actualItem in $actual) {
                if (@($expected | Where-Object { [string]$_.path -eq [string]$actualItem.path }).Count -gt 0) { continue }
                $cursor = Join-Path $root ([string]$actualItem.path)
                $isHiddenOrSystem = $false
                while ($cursor -and -not $cursor.Equals($root, [StringComparison]::OrdinalIgnoreCase)) {
                    $entry = Get-Item -LiteralPath $cursor -Force -ErrorAction SilentlyContinue
                    if ($entry -and (($entry.Attributes -band [IO.FileAttributes]::Hidden) -or ($entry.Attributes -band [IO.FileAttributes]::System))) {
                        $isHiddenOrSystem = $true
                        break
                    }
                    $parent = Split-Path -Parent $cursor
                    if ([string]::IsNullOrWhiteSpace($parent) -or $parent -eq $cursor) { break }
                    $cursor = $parent
                }
                if (-not $isHiddenOrSystem) { $legacyExtrasAreSafe = $false; break }
            }
        }
        if (-not $legacyExtrasAreSafe) {
            if ($null -ne $FailureReason) { $FailureReason.Value = "文件数量不匹配（清单 $($expected.Count)，实际 $($actual.Count)）" }
            return $false
        }
    }
    foreach ($item in $expected) {
        $match = $actual | Where-Object { $_.path -eq [string]$item.path } | Select-Object -First 1
        if (-not $match) {
            if ($null -ne $FailureReason) { $FailureReason.Value = "文件缺失: $([string]$item.path)" }
            return $false
        }
        if ([long]$match.length -ne [long]$item.length) {
            if ($null -ne $FailureReason) { $FailureReason.Value = "文件大小不匹配: $([string]$item.path)（清单 $([long]$item.length)，实际 $([long]$match.length)）" }
            return $false
        }
        if (-not ([string]$match.sha256).Equals([string]$item.sha256, [StringComparison]::OrdinalIgnoreCase)) {
            if ($null -ne $FailureReason) { $FailureReason.Value = "文件 SHA-256 不匹配: $([string]$item.path)" }
            return $false
        }
    }
    return $true
}

function Get-FixedBackupDir {
    param([string]$VmDir)
    return (Join-Path $VmDir $Script:BackupDirName)
}

function Get-LegacyBackups {
    param([string]$VmDir)
    return @(Get-ChildItem -LiteralPath $VmDir -Directory -Filter ($Script:BackupPrefix + '*') -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^vmware_zhcn_backup_\d{8}_\d{6}(?:_\d{3})?$' } |
        Sort-Object Name)
}

function Write-BackupManifest {
    param([string]$BackupDir, $Manifest)
    $path = Join-Path $BackupDir $Script:ManifestName
    $tmp = $path + '.tmp'
    $json = $Manifest | ConvertTo-Json -Depth 8
    [IO.File]::WriteAllText($tmp, $json, (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $tmp -Destination $path -Force
}

function Read-BackupManifest {
    param([string]$BackupDir, [string]$ExpectedVmDir, [ref]$FailureReason)
    if ($null -ne $FailureReason) { $FailureReason.Value = '' }
    $path = Join-Path $BackupDir $Script:ManifestName
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        if ($null -ne $FailureReason) { $FailureReason.Value = "备份清单缺失: $path" }
        return $null
    }
    try { $json = [IO.File]::ReadAllText($path, (New-Object System.Text.UTF8Encoding($false, $true))) }
    catch {
        if ($null -ne $FailureReason) { $FailureReason.Value = '备份清单不是有效的 UTF-8 文本' }
        return $null
    }
    try { $manifest = $json | ConvertFrom-Json }
    catch {
        if ($null -ne $FailureReason) { $FailureReason.Value = '备份清单 JSON 格式无效' }
        return $null
    }
    if ([string]$manifest.toolId -ne $Script:ManifestId) {
        if ($null -ne $FailureReason) { $FailureReason.Value = '备份清单工具标识错误' }
        return $null
    }
    try { $schemaVersion = [int]$manifest.schemaVersion } catch { $schemaVersion = -1 }
    if ($schemaVersion -ne 1) {
        if ($null -ne $FailureReason) { $FailureReason.Value = "不支持的备份清单版本: $([string]$manifest.schemaVersion)" }
        return $null
    }
    if (-not [string]::IsNullOrWhiteSpace($ExpectedVmDir)) {
        $expected = $ExpectedVmDir.TrimEnd('\')
        $recorded = ([string]$manifest.vmwareDir).TrimEnd('\')
        if (-not $recorded.Equals($expected, [StringComparison]::OrdinalIgnoreCase)) {
            if ($null -ne $FailureReason) { $FailureReason.Value = "安装路径不一致（清单: $recorded；当前: $expected）" }
            return $null
        }
    }
    if ([bool]$manifest.originalZhCnExists) {
        $originalDir = Join-Path $BackupDir 'original_zh_CN'
        $directoryReason = ''
        $allowLegacyHiddenExtras = [string]$manifest.toolVersion -in @('1.2.2', '1.2.3')
        if (-not (Test-DirectoryFileManifest $originalDir $manifest.originalZhCnFiles ([ref]$directoryReason) -AllowLegacyHiddenExtras:$allowLegacyHiddenExtras)) {
            if ($null -ne $FailureReason) { $FailureReason.Value = "原始 zh_CN 校验失败: $directoryReason" }
            return $null
        }
        if ($allowLegacyHiddenExtras) {
            # v1.2.2/v1.2.3 枚举时未使用 -Force，可能只漏记隐藏/系统项；返回前在内存中补全，
            # 使本次恢复也会对这些文件做大小与 SHA-256 校验，无需重建原始备份。
            $manifest.originalZhCnFiles = @(Get-DirectoryFileManifest $originalDir)
        }
    } elseif (Test-Path -LiteralPath (Join-Path $BackupDir 'original_zh_CN')) {
        if ($null -ne $FailureReason) { $FailureReason.Value = '清单记录原始 zh_CN 不存在，但备份目录中存在该目录' }
        return $null
    }
    return $manifest
}

function Remove-LegacyBackups {
    param([string]$VmDir)
    $removed = 0
    foreach ($legacy in @(Get-LegacyBackups $VmDir)) {
        try {
            Remove-Item -LiteralPath $legacy.FullName -Recurse -Force
            $removed++
        } catch {
            Write-Log "警告: 无法清理旧备份 $($legacy.Name): $($_.Exception.Message)"
        }
    }
    if ($removed -gt 0) { Write-Log "已清理 $removed 个旧时间戳备份目录。" }
}

function New-PersistentBackup {
    param([string]$VmDir, [string]$VmVersion, [switch]$ForRestore)
    $fixed = Get-FixedBackupDir $VmDir
    if (Test-Path -LiteralPath $fixed) {
        $validationReason = ''
        $existing = Read-BackupManifest $fixed $VmDir ([ref]$validationReason)
        if (-not $existing) { throw "固定备份目录损坏或清单无效: $validationReason（$fixed）" }
        Write-Log "已复用原始备份: $fixed"
        Remove-LegacyBackups $VmDir
        return [pscustomobject]@{ Dir = $fixed; Manifest = $existing; Created = $false }
    }

    $legacy = @(Get-LegacyBackups $VmDir)
    $sourceBackup = $null
    if ($legacy.Count -gt 0) {
        $sourceBackup = $legacy | Where-Object {
            -not (Test-Path -LiteralPath (Join-Path $_.FullName "messages\$($Script:LocaleDir)"))
        } | Select-Object -First 1
        if (-not $sourceBackup) { $sourceBackup = $legacy[0] }
    }

    $liveZh = Join-Path $VmDir "messages\$($Script:LocaleDir)"
    $sourceZh = $liveZh
    $prefSource = $Script:PrefsFile
    $migratedFrom = ''
    if ($sourceBackup) {
        $sourceZh = Join-Path $sourceBackup.FullName "messages\$($Script:LocaleDir)"
        $candidatePref = Join-Path $sourceBackup.FullName 'preferences.ini'
        if (Test-Path -LiteralPath $candidatePref) { $prefSource = $candidatePref }
        elseif (Test-Path -LiteralPath (Join-Path $sourceBackup.FullName 'preferences.missing')) { $prefSource = '' }
        else { $prefSource = '' }
        $migratedFrom = $sourceBackup.Name
    }

    $originalZhExists = Test-Path -LiteralPath $sourceZh
    $prefSnapshot = if ($prefSource) { Get-PrefLocaleSnapshot $prefSource } else {
        [pscustomobject]@{ FileExists = $false; Present = $false; Line = ''; Value = '' }
    }
    # 旧版可能留下 pref.locale=zh_CN，但同一份最早备份中根本没有中文资源；
    # 这种组合不能生成中文界面，应按英文基线处理。
    if (-not $originalZhExists -and $prefSnapshot.Present -and $prefSnapshot.Value -eq $Script:LocaleDir) {
        $prefSnapshot = [pscustomobject]@{ FileExists = [bool]$prefSnapshot.FileExists; Present = $false; Line = ''; Value = '' }
    }

    $temp = Join-Path $VmDir ($Script:BackupDirName + '.creating.' + [guid]::NewGuid().ToString('N'))
    try {
        New-Item -ItemType Directory -Path $temp | Out-Null
        if ($originalZhExists) {
            Copy-Item -LiteralPath $sourceZh -Destination (Join-Path $temp 'original_zh_CN') -Recurse -Force
        }
        $originalFiles = if ($originalZhExists) { @(Get-DirectoryFileManifest (Join-Path $temp 'original_zh_CN')) } else { @() }
        $state = if ($ForRestore) { 'legacy-recovery' } else { 'prepared' }
        $manifest = [ordered]@{
            schemaVersion = 1
            toolId = $Script:ManifestId
            toolVersion = $Script:ToolVersion
            vmwareDir = $VmDir.TrimEnd('\')
            vmwareVersionAtBackup = $VmVersion
            createdAt = (Get-Date).ToUniversalTime().ToString('o')
            state = $state
            migratedFrom = $migratedFrom
            originalZhCnExists = [bool]$originalZhExists
            originalZhCnFiles = @($originalFiles)
            originalPrefsFileExisted = [bool]$prefSnapshot.FileExists
            originalPrefLocalePresent = [bool]$prefSnapshot.Present
            originalPrefLocaleLine = [string]$prefSnapshot.Line
            originalPrefLocaleValue = [string]$prefSnapshot.Value
            installedPackFiles = @($Script:PackRequired | ForEach-Object {
                [ordered]@{ name = $_.Name; sha256 = $_.Hash }
            })
        }
        Write-BackupManifest $temp $manifest
        $validationReason = ''
        if (-not (Read-BackupManifest $temp $VmDir ([ref]$validationReason))) { throw "新备份校验失败: $validationReason" }
        Move-Item -LiteralPath $temp -Destination $fixed
        $temp = $null
        $validationReason = ''
        $verified = Read-BackupManifest $fixed $VmDir ([ref]$validationReason)
        if (-not $verified) {
            Remove-Item -LiteralPath $fixed -Recurse -Force -ErrorAction SilentlyContinue
            throw "固定备份写入后校验失败: $validationReason"
        }
        if ($migratedFrom) { Write-Log "已迁移旧备份 $migratedFrom -> $($Script:BackupDirName)" }
        else { Write-Log "已创建唯一原始备份 -> $fixed" }
        Remove-LegacyBackups $VmDir
        return [pscustomobject]@{ Dir = $fixed; Manifest = $verified; Created = $true }
    } finally {
        if ($temp -and (Test-Path -LiteralPath $temp)) {
            Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Set-BackupState {
    param([string]$BackupDir, [string]$VmDir, [string]$State, [string]$VmVersion)
    $manifest = Read-BackupManifest $BackupDir $VmDir
    if (-not $manifest) { throw '无法更新无效的备份清单。' }
    $manifest | Add-Member -NotePropertyName state -NotePropertyValue $State -Force
    $manifest | Add-Member -NotePropertyName toolVersion -NotePropertyValue $Script:ToolVersion -Force
    $manifest | Add-Member -NotePropertyName lastAppliedAt -NotePropertyValue ((Get-Date).ToUniversalTime().ToString('o')) -Force
    $manifest | Add-Member -NotePropertyName vmwareVersionLastApplied -NotePropertyValue $VmVersion -Force
    Write-BackupManifest $BackupDir $manifest
}

function Invoke-Restore {
    param([string]$VmDir)
    # 图形界面启动器会把脚本解压到临时目录；恢复时必须重新定位 VMware。
    $vm = Get-VMwareInfo
    if ($vm) {
        $VmDir = $vm.Dir
        $Script:VMwareDir = $vm.Dir
    }
    if (-not (Test-Path -LiteralPath (Join-Path $VmDir 'vmware.exe'))) {
        return '错误: 未找到 vmware.exe，无法确定需要恢复的 VMware 安装目录。'
    }
    if (-not (Confirm-StopVMware)) { return '已取消: 请先关闭 VMware 再恢复。' }
    if (-not (Ensure-VMwareWritable $VmDir)) {
        if ($Script:RelaunchedElevated) { return '正在以管理员权限重新启动工具...' }
        return '错误: VMware 安装目录没有写入权限。'
    }

    $fixed = Get-FixedBackupDir $VmDir
    $validationReason = ''
    $manifest = if (Test-Path -LiteralPath $fixed) { Read-BackupManifest $fixed $VmDir ([ref]$validationReason) } else { $null }
    if ((Test-Path -LiteralPath $fixed) -and -not $manifest) {
        return "错误: 固定备份损坏或清单无效，为避免错误恢复已停止: $validationReason（$fixed）"
    }
    if (-not $manifest -and @(Get-LegacyBackups $VmDir).Count -gt 0) {
        $backup = New-PersistentBackup $VmDir $vm.FileVersion -ForRestore
        $fixed = $backup.Dir
        $manifest = $backup.Manifest
    }
    if (-not $manifest) {
        $liveZh = Join-Path $VmDir "messages\$($Script:LocaleDir)"
        $prefNow = Get-PrefLocaleSnapshot $Script:PrefsFile
        if (-not (Test-Path -LiteralPath $liveZh) -and $prefNow.Present -and $prefNow.Value -eq $Script:LocaleDir) {
            Remove-PrefLocale
            return '已清理残留语言偏好，当前为英文界面。'
        }
        return '未找到可验证的原始备份，无法安全恢复。'
    }

    Write-Log "找到持久化备份: $($Script:BackupDirName)（状态: $($manifest.state)）"
    $msgsDir = Join-Path $VmDir 'messages'
    if (-not (Test-Path -LiteralPath $msgsDir)) { New-Item -ItemType Directory -Path $msgsDir -Force | Out-Null }
    $liveZhDir = Join-Path $msgsDir $Script:LocaleDir
    $srcZhDir = Join-Path $fixed 'original_zh_CN'
    $tmpZhDir = Join-Path $msgsDir ('.zh_CN_restore_tmp_' + [guid]::NewGuid().ToString('N'))
    $oldZhDir = Join-Path $msgsDir ('.zh_CN_restore_old_' + [guid]::NewGuid().ToString('N'))
    $prefBefore = Get-PrefLocaleSnapshot $Script:PrefsFile
    if ([bool]$manifest.originalZhCnExists) {
        Copy-Item -LiteralPath $srcZhDir -Destination $tmpZhDir -Recurse -Force
    }
    try {
        if (Test-Path -LiteralPath $liveZhDir) { Move-Item -LiteralPath $liveZhDir -Destination $oldZhDir }
        if (Test-Path -LiteralPath $tmpZhDir) { Move-Item -LiteralPath $tmpZhDir -Destination $liveZhDir }
        $prefOriginal = [pscustomobject]@{
            FileExists = [bool]$manifest.originalPrefsFileExisted
            Present = [bool]$manifest.originalPrefLocalePresent
            Line = [string]$manifest.originalPrefLocaleLine
            Value = [string]$manifest.originalPrefLocaleValue
        }
        Set-PrefLocaleSnapshot $prefOriginal

        if ([bool]$manifest.originalZhCnExists) {
            if (-not (Test-DirectoryFileManifest $liveZhDir $manifest.originalZhCnFiles)) { throw '恢复后的 zh_CN 校验失败。' }
        } elseif (Test-Path -LiteralPath $liveZhDir) {
            throw '原始状态不含 zh_CN，但恢复后目录仍然存在。'
        }
        $prefAfter = Get-PrefLocaleSnapshot $Script:PrefsFile
        if ([bool]$manifest.originalPrefLocalePresent -ne [bool]$prefAfter.Present) { throw '恢复后的语言偏好校验失败。' }
        if ([bool]$manifest.originalPrefLocalePresent -and [string]$prefAfter.Value -ne [string]$manifest.originalPrefLocaleValue) {
            throw '恢复后的语言偏好值不一致。'
        }
    } catch {
        try { Set-PrefLocaleSnapshot $prefBefore } catch { }
        if (Test-Path -LiteralPath $liveZhDir) { Remove-Item -LiteralPath $liveZhDir -Recurse -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $oldZhDir) { Move-Item -LiteralPath $oldZhDir -Destination $liveZhDir -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $tmpZhDir) { Remove-Item -LiteralPath $tmpZhDir -Recurse -Force -ErrorAction SilentlyContinue }
        throw
    }
    if (Test-Path -LiteralPath $oldZhDir) { Remove-Item -LiteralPath $oldZhDir -Recurse -Force }
    Remove-Item -LiteralPath $fixed -Recurse -Force
    Write-Log '已删除工具备份与状态清单，卸载 VMware 时不会遗留本工具数据。'

    if ([bool]$manifest.originalZhCnExists -or [bool]$manifest.originalPrefLocalePresent) {
        return '已恢复汉化前状态。'
    }
    return '已恢复英文界面。'
}

# =====================================================================
#  汉化
# =====================================================================
function Remove-PrefLocale {
    if (-not (Test-Path $Script:PrefsFile)) { return }
    try {
        $textFile = Read-TextFilePreservingEncoding $Script:PrefsFile
        $lines = @($textFile.Lines | Where-Object { $_ -notmatch '^\s*pref\.locale\s*=' })
        if ($lines.Count -eq 0) {
            Remove-Item $Script:PrefsFile -Force
        } else {
            Write-TextFilePreservingEncoding $Script:PrefsFile ([string[]]$lines) $textFile.Encoding
        }
        Write-Log '已移除汉化工具写入的语言偏好。'
    } catch {
        Write-Log "清理语言偏好失败: $($_.Exception.Message)"
        throw
    }
}

function Set-PrefLocale {
    param([string]$Locale)
    $textFile = Read-TextFilePreservingEncoding $Script:PrefsFile
    if (-not $textFile.Exists) {
        New-Item -ItemType Directory -Path $Script:AppDataVMware -Force | Out-Null
    }
    $lines = @($textFile.Lines)
    $newLine = "pref.locale = `"$Locale`""
    $idx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*pref\.locale\s*=') { $idx = $i; break }
    }
    if ($idx -ge 0) { $lines[$idx] = $newLine } else { $lines += $newLine }
    try {
        Write-TextFilePreservingEncoding $Script:PrefsFile ([string[]]$lines) $textFile.Encoding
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

    # ---- 2) 唯一原始备份 / 旧版备份迁移 ----
    $backup = $null
    try {
        $backup = New-PersistentBackup $vm.Dir $vm.FileVersion

        # ---- 3) 写入 messages\zh_CN ----
        $target = Join-Path $msgsDir $Script:LocaleDir
        if (-not (Test-Path -LiteralPath $target)) { New-Item -ItemType Directory -Path $target -Force | Out-Null }
        foreach ($req in $Script:PackRequired) {
            $src = Join-Path $zhDir $req.Name
            if (Test-Path -LiteralPath $src) {
                Copy-Item -LiteralPath $src -Destination $target -Force
                Write-Log "已写入: messages\$($Script:LocaleDir)\$($req.Name)  ($((Get-Item (Join-Path $target $req.Name)).Length) bytes)"
            }
        }
        if (-not (Test-PackComplete $target)) { throw '写入后的语言包完整性校验失败。' }
        Set-PrefLocale $Script:LocaleDir
        Set-BackupState $backup.Dir $vm.Dir 'active' $vm.FileVersion
    } finally {
        # 内嵌包解压到专用临时目录；复制结束后立即清理。
        Remove-Item -LiteralPath $zhDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    # 详细信息写入日志, 弹窗只保留一句话
    if ($label -eq '26H1') {
        Write-Log '提示: 26H1 新增界面的部分内容无中文翻译属正常现象。'
    }
    Write-Log '提示: 若仍是英文, 请确认 preferences.ini 中存在 pref.locale = "zh_CN" 后重试。'
    Write-Log '提示: 卸载 VMware 前请先点击 [恢复原状]，避免语言文件和偏好残留。'
    return '汉化完成！请重启 VMware，界面即为简体中文。'
}

function Get-LocalizationStatus {
    param($VmInfo)
    if (-not $VmInfo) { return '状态: 未检测到 VMware' }
    $fixed = Get-FixedBackupDir $VmInfo.Dir
    if (Test-Path -LiteralPath $fixed) {
        $manifest = Read-BackupManifest $fixed $VmInfo.Dir
        if (-not $manifest) { return '状态: 备份清单异常，请勿继续操作' }
        $live = Join-Path $VmInfo.Dir "messages\$($Script:LocaleDir)"
        try {
            if (Test-PackComplete $live) { return '状态: 本工具已汉化 · 可恢复原状' }
        } catch { }
        return '状态: 语言文件已变化或操作未完成 · 可恢复原状'
    }
    if (@(Get-LegacyBackups $VmInfo.Dir).Count -gt 0) { return '状态: 发现历史汉化备份 · 可迁移恢复' }
    $live = Join-Path $VmInfo.Dir "messages\$($Script:LocaleDir)"
    if (Test-Path -LiteralPath $live) { return '状态: 发现历史或第三方 zh_CN · 汉化时会先备份' }
    $pref = Get-PrefLocaleSnapshot $Script:PrefsFile
    if ($pref.Present -and $pref.Value -eq $Script:LocaleDir) { return '状态: 发现残留中文语言偏好 · 可恢复英文' }
    return '状态: 未汉化'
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
    $navHint.Size = New-Object System.Drawing.Size(145, 82)
    $navHint.ForeColor = [System.Drawing.Color]::FromArgb(190, 204, 221)
    $navHint.Text = "离线语言包`r`n唯一备份，可随时恢复`r`n卸载前请先恢复原状"
    $nav.Controls.Add($navHint)

    $navFoot = New-Object System.Windows.Forms.Label
    $navFoot.Location = New-Object System.Drawing.Point(23, 515)
    $navFoot.Size = New-Object System.Drawing.Size(150, 82)
    $navFoot.ForeColor = [System.Drawing.Color]::FromArgb(150, 174, 202)
    $navFoot.Text = "v$($Script:ToolVersion)`r`n适用于 25H2 / 26H1`r`n重启 VMware 后生效`r`n卸载前先恢复原状"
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

    $licenseLink = New-Object System.Windows.Forms.LinkLabel
    $licenseLink.Location = New-Object System.Drawing.Point(23, 270)
    $licenseLink.Size = New-Object System.Drawing.Size(145, 22)
    $licenseLink.Text = '查看许可 · GPL-3.0'
    $licenseLink.LinkColor = [System.Drawing.Color]::FromArgb(118, 190, 255)
    $licenseLink.ActiveLinkColor = [System.Drawing.Color]::White
    $licenseLink.Add_LinkClicked({ Open-PublisherPage $Script:LicenseUrl '许可证' })
    $nav.Controls.Add($licenseLink)

    $licenseNotice = New-Object System.Windows.Forms.LinkLabel
    $licenseNotice.Location = New-Object System.Drawing.Point(23, 296)
    $licenseNotice.Size = New-Object System.Drawing.Size(145, 48)
    $licenseNotice.ForeColor = [System.Drawing.Color]::FromArgb(150, 174, 202)
    $licenseNotice.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 8)
    $licenseNotice.Text = '本工具免费提供，请勿付费购买 · 请认准官方仓库'
    $licenseNotice.LinkColor = [System.Drawing.Color]::FromArgb(118, 190, 255)
    $licenseNotice.ActiveLinkColor = [System.Drawing.Color]::White
    [void]$licenseNotice.Links.Add($licenseNotice.Text.IndexOf('官方仓库'), '官方仓库'.Length)
    $licenseNotice.Add_LinkClicked({ Open-PublisherPage $Script:RepoUrl '官方仓库' })
    $nav.Controls.Add($licenseNotice)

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
    $subtitle.Text = '开始前请退出 VMware；卸载 VMware 前请先恢复原状。'
    $content.Controls.Add($subtitle)

    $statusCard = New-Object System.Windows.Forms.Panel
    $statusCard.Location = New-Object System.Drawing.Point(24, 88)
    $statusCard.Size = New-Object System.Drawing.Size(602, 92)
    $statusCard.BackColor = [System.Drawing.Color]::White
    $statusCard.BorderStyle = 'FixedSingle'
    $statusCard.Anchor = 'Top, Left, Right'
    $content.Controls.Add($statusCard)

    $lblInfo = New-Object System.Windows.Forms.Label
    $lblInfo.Location = New-Object System.Drawing.Point(15, 12)
    $lblInfo.Size = New-Object System.Drawing.Size(570, 68)
    $lblInfo.TextAlign = 'MiddleLeft'
    $lblInfo.ForeColor = [System.Drawing.Color]::FromArgb(55, 68, 84)
    $refreshStatus = {
        $currentVm = Get-VMwareInfo
        if ($currentVm) {
            $lbl = Get-VersionLabel $currentVm.FileVersion
            $lblInfo.Text = "已检测到 VMware Workstation $($currentVm.FileVersion)  ·  $lbl`r`n$($currentVm.Dir)`r`n$(Get-LocalizationStatus $currentVm)"
        } else {
            $lblInfo.Text = "未检测到 VMware Workstation。`r`n请把本工具放到含 vmware.exe 的安装目录后再试。`r`n状态: 无法操作"
        }
    }
    & $refreshStatus
    $statusCard.Controls.Add($lblInfo)

    $actionsLabel = New-Object System.Windows.Forms.Label
    $actionsLabel.Location = New-Object System.Drawing.Point(24, 197)
    $actionsLabel.Size = New-Object System.Drawing.Size(300, 22)
    $actionsLabel.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10, [System.Drawing.FontStyle]::Bold)
    $actionsLabel.Text = '选择操作'
    $content.Controls.Add($actionsLabel)

    $btnHanhua = New-Object System.Windows.Forms.Button
    $btnHanhua.Text = '一键汉化  ›'
    $btnHanhua.Location = New-Object System.Drawing.Point(24, 225)
    $btnHanhua.Size = New-Object System.Drawing.Size(293, 62)
    $btnHanhua.FlatStyle = 'Flat'
    $btnHanhua.FlatAppearance.BorderSize = 0
    $btnHanhua.BackColor = [System.Drawing.Color]::FromArgb(25, 118, 210)
    $btnHanhua.ForeColor = [System.Drawing.Color]::White
    $btnHanhua.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 12, [System.Drawing.FontStyle]::Bold)
    $btnHanhua.Anchor = 'Top, Left'

    $btnRestore = New-Object System.Windows.Forms.Button
    $btnRestore.Text = '恢复原状  ›'
    $btnRestore.Location = New-Object System.Drawing.Point(333, 225)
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
            & $refreshStatus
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
            & $refreshStatus
            Show-Msg $r
        } catch { Write-Log ('错误: ' + $_.Exception.Message); Show-Msg $_.Exception.Message '错误' 'Err' }
        finally { $btnRestore.Enabled = $true }
    })
    $btnExit.Add_Click({ $form.Close() })

    $content.Controls.Add($btnHanhua)
    $content.Controls.Add($btnRestore)
    $content.Controls.Add($btnExit)

    $logTitle = New-Object System.Windows.Forms.Label
    $logTitle.Location = New-Object System.Drawing.Point(24, 307)
    $logTitle.Size = New-Object System.Drawing.Size(300, 22)
    $logTitle.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10, [System.Drawing.FontStyle]::Bold)
    $logTitle.Text = '操作日志'
    $content.Controls.Add($logTitle)

    $txtLog = New-Object System.Windows.Forms.TextBox
    $txtLog.Multiline = $true
    $txtLog.ReadOnly = $true
    $txtLog.ScrollBars = 'Vertical'
    $txtLog.Location = New-Object System.Drawing.Point(24, 333)
    $txtLog.Size = New-Object System.Drawing.Size(602, 232)
    $txtLog.BorderStyle = 'FixedSingle'
    $txtLog.BackColor = [System.Drawing.Color]::White
    $txtLog.ForeColor = [System.Drawing.Color]::FromArgb(61, 75, 91)
    $txtLog.Font = New-Object System.Drawing.Font('Consolas', 9)
    $txtLog.Anchor = 'Top, Bottom, Left, Right'

    # 使用自定义中文菜单，避免 WinForms 原生 TextBox 菜单跟随英文系统语言。
    $logMenu = New-Object System.Windows.Forms.ContextMenuStrip
    $menuCopySelection = New-Object System.Windows.Forms.ToolStripMenuItem('复制所选内容')
    $menuCopyAll = New-Object System.Windows.Forms.ToolStripMenuItem('复制全部')
    $menuSelectAll = New-Object System.Windows.Forms.ToolStripMenuItem('全选')
    $menuClear = New-Object System.Windows.Forms.ToolStripMenuItem('清空日志')
    [void]$logMenu.Items.Add($menuCopySelection)
    [void]$logMenu.Items.Add($menuCopyAll)
    [void]$logMenu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    [void]$logMenu.Items.Add($menuSelectAll)
    [void]$logMenu.Items.Add($menuClear)
    $logMenu.Add_Opening({
        $menuCopySelection.Enabled = $txtLog.SelectionLength -gt 0
        $menuCopyAll.Enabled = $txtLog.TextLength -gt 0
        $menuSelectAll.Enabled = $txtLog.TextLength -gt 0
        $menuClear.Enabled = $txtLog.TextLength -gt 0
    })
    $menuCopySelection.Add_Click({
        if ($txtLog.SelectionLength -gt 0) {
            try { [System.Windows.Forms.Clipboard]::SetText($txtLog.SelectedText) }
            catch { Show-Msg "复制失败，请稍后重试：$($_.Exception.Message)" '复制日志' 'Warn' }
        }
    })
    $menuCopyAll.Add_Click({
        if ($txtLog.TextLength -gt 0) {
            try { [System.Windows.Forms.Clipboard]::SetText($txtLog.Text) }
            catch { Show-Msg "复制失败，请稍后重试：$($_.Exception.Message)" '复制日志' 'Warn' }
        }
    })
    $menuSelectAll.Add_Click({ $txtLog.SelectAll() })
    $menuClear.Add_Click({ $txtLog.Clear() })
    $txtLog.ContextMenuStrip = $logMenu
    $txtLog.Add_KeyDown({
        if ($_.Control -and $_.KeyCode -eq [System.Windows.Forms.Keys]::A) {
            $txtLog.SelectAll()
            $_.SuppressKeyPress = $true
        } elseif ($_.Control -and $_.KeyCode -eq [System.Windows.Forms.Keys]::C -and $txtLog.SelectionLength -gt 0) {
            try { [System.Windows.Forms.Clipboard]::SetText($txtLog.SelectedText) }
            catch { Show-Msg "复制失败，请稍后重试：$($_.Exception.Message)" '复制日志' 'Warn' }
            $_.SuppressKeyPress = $true
        }
    })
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

        $btnHanhua.Location = [System.Drawing.Point]::new(24, 225)
        $btnHanhua.Size = [System.Drawing.Size]::new($buttonWidth, 62)
        $btnRestore.Location = [System.Drawing.Point]::new((24 + $buttonWidth + $buttonGap), 225)
        $btnRestore.Size = [System.Drawing.Size]::new($buttonWidth, 62)

        $txtLog.Width = $usableWidth
        $txtLog.Height = [Math]::Max(78, $contentHeight - 388)
        $btnExit.Location = [System.Drawing.Point]::new(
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
    Write-Log '开源许可: GPL-3.0-only，完整条款请点击左侧 [查看许可]。'
    Write-Log '提示: 本工具免费提供，请勿付费购买 · 请认准官方仓库'
    Write-Log '卸载提示: 请先点击 [恢复原状]，否则重新安装 VMware 后可能继续显示中文。'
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
