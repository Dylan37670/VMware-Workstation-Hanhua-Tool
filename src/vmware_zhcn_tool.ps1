#Requires -Version 5.0
# =====================================================================
#  VMware Workstation 汉化一键工具 - 内核脚本 (v4)
#  仓库: https://github.com/<your-name>/VMware-Workstation-Hanhua-Tool
#  原理(社区已验证, 适用于 25H2 / 25H2u1 / 26H1 等新命名体系版本):
#    1) 把旧版(17.6.4)提取的中文语言文件放入安装目录 messages\zh_CN\
#       (vmappsdk-zh_CN.dll / vmui-zh_CN.dll / vmware.vmsg)
#    2) 在 %APPDATA%\VMware\preferences.ini 设置 pref.locale = "zh_CN"
#    3) 重启 VMware
#  语言包来源: 仅使用打包在 bat 内的内置语言包, 全程离线, 不联网。
#  内置语言包出处: https://github.com/Hermione027/VMware-Workstation-Pro-25H2-zh_CN
#    (Apache-2.0, 语言文件提取自 VMware Workstation 17.6.4, 版权归 VMware/Broadcom)
#  方法参考: https://github.com/Kuroba-Sayuki/VMware-Workstation-Chinese-Localization
#    (仅参考其思路, 未分发其任何文件; 其仓库禁止二次分发)
#  本脚本通常由 .bat 启动器调用; 也支持自动化模式: $env:VMW_AUTO=hanhua/restore
# =====================================================================
param([string]$Auto = '')

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$Script:Headless = $false
if ($Auto -in @('hanhua', 'restore')) { $Script:Headless = $true }

# ---------- 路径 ----------
$Script:VMwareDir = ($env:VMW_DIR -replace '\\+$', '')
if (-not $Script:VMwareDir) { $Script:VMwareDir = $PSScriptRoot }

$Script:BackupPrefix   = 'vmware_zhcn_backup_'
$Script:LocaleDir      = 'zh_CN'                       # messages 下的中文目录名
$Script:AppDataVMware  = Join-Path $env:APPDATA 'VMware'
$Script:PrefsFile      = Join-Path $Script:AppDataVMware 'preferences.ini'
$Script:LogBox         = $null

# 语言包完整性要求
$Script:PackRequired = @(
    @{ Name = 'vmappsdk-zh_CN.dll'; Min = 5MB },
    @{ Name = 'vmui-zh_CN.dll';     Min = 50KB },
    @{ Name = 'vmware.vmsg';        Min = 100KB }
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
    param([string]$Text, [string]$Title = 'VMware 汉化工具', [string]$Type = 'Info')
    if ($Script:Headless) { Write-Log "GUI提示($Type): $Text"; return }
    $icon = [System.Windows.Forms.MessageBoxIcon]::Information
    if ($Type -eq 'Warn') { $icon = [System.Windows.Forms.MessageBoxIcon]::Warning }
    if ($Type -eq 'Err')  { $icon = [System.Windows.Forms.MessageBoxIcon]::Error }
    [System.Windows.Forms.MessageBox]::Show($Text, $Title, [System.Windows.Forms.MessageBoxButtons]::OK, $icon) | Out-Null
}

function Test-IsAdmin {
    $id = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $p  = New-Object System.Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}

# =====================================================================
#  版本检测
# =====================================================================
function Get-VMwareInfo {
    $testFile = Join-Path $Script:VMwareDir '__vmw_version_test.txt'
    if (Test-Path $testFile) {
        $v = (Get-Content $testFile -Raw -ErrorAction SilentlyContinue).Trim()
        return [pscustomobject]@{ Dir = $Script:VMwareDir; FileVersion = $v; ProductVersion = $v }
    }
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
        Write-Log '警告: VMware 正在运行, 自动化模式不自动关闭, 请先手动关闭再执行。'
        return $false
    }
    $r = [System.Windows.Forms.MessageBox]::Show(
        '检测到 VMware 正在运行, 修改语言文件前需要先关闭它。是否自动关闭?',
        '确认', [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Warning)
    if ($r -eq [System.Windows.Forms.DialogResult]::Yes) {
        Get-Process -Name 'vmware', 'vmware-vmx' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
        return $true
    }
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

function Test-PackComplete {
    param([string]$Dir)
    foreach ($req in $Script:PackRequired) {
        $f = Join-Path $Dir $req.Name
        if (-not (Test-Path $f)) { return $false }
        $len = (Get-Item $f).Length
        if ($len -lt $req.Min) { return $false }
    }
    return $true
}

function Get-EmbeddedPack {
    # 读取 bat 尾部内嵌的 zh_CN.zip (仅用内置, 无需联网) 并解压, 返回包含三件套的目录
    $self = $env:VMW_SELF
    if (-not $self -or -not (Test-Path $self)) { return $null }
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
        $dir = Find-ZhCnDir $extract
        if ($dir -and (Test-PackComplete $dir)) { return $dir }
    } catch { }
    return $null
}

# =====================================================================
#  备份 / 恢复
# =====================================================================
function New-Backup {
    param([string]$VmDir)
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $dest  = Join-Path $VmDir ($Script:BackupPrefix + $stamp)
    $msgsDir = Join-Path $VmDir 'messages'
    if (Test-Path $msgsDir) {
        Copy-Item $msgsDir (Join-Path $dest 'messages') -Recurse -Force
    }
    if (Test-Path $Script:PrefsFile) {
        try { Copy-Item $Script:PrefsFile (Join-Path $dest 'preferences.ini') -Force }
        catch { Write-Log "警告: 备份 preferences.ini 失败(不影响汉化): $($_.Exception.Message)" }
    }
    return $dest
}

function Invoke-Restore {
    param([string]$VmDir)
    $msgsDir = Join-Path $VmDir 'messages'
    $backups = @(Get-ChildItem $VmDir -Directory -Filter ($Script:BackupPrefix + '*') -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending)
    if ($backups.Count -eq 0) { return '未找到任何备份, 无法恢复。' }
    # 优先选最近一次"未汉化"备份(不含 messages\zh_CN 的); 若全部已汉化, 回退最旧
    $b = $backups | Where-Object { -not (Test-Path (Join-Path $_.FullName "messages\$($Script:LocaleDir)")) } | Select-Object -First 1
    if (-not $b) { $b = $backups[$backups.Count - 1] }
    Write-Log "找到备份: $($b.Name)"
    $srcMsgs = Join-Path $b.FullName 'messages'
    if (-not (Test-Path $srcMsgs)) { return "备份结构异常, 缺少 messages 目录: $srcMsgs" }
    $tmp = Join-Path $VmDir ('.restore_tmp_' + [guid]::NewGuid().ToString('N'))
    Copy-Item $srcMsgs $tmp -Recurse -Force
    if (Test-Path $msgsDir) { Remove-Item $msgsDir -Recurse -Force }
    Move-Item $tmp $msgsDir
    $pref = Join-Path $b.FullName 'preferences.ini'
    if (Test-Path $pref) {
        try {
            if (-not (Test-Path $Script:AppDataVMware)) { New-Item -ItemType Directory -Path $Script:AppDataVMware -Force | Out-Null }
            Copy-Item $pref $Script:PrefsFile -Force
            Write-Log '已还原语言偏好设置 preferences.ini。'
        } catch { Write-Log "警告: 还原 preferences.ini 失败(不影响语言文件): $($_.Exception.Message)" }
    }
    return "已恢复原状(英文/原界面), 来自备份: $($b.Name)。"
}

# =====================================================================
#  汉化
# =====================================================================
function Set-PrefLocale {
    param([string]$Locale)
    if (-not (Test-Path $Script:PrefsFile)) {
        Write-Log "未找到 preferences.ini, 跳过语言偏好设置(可手动添加 pref.locale = `"$Locale`")。"
        return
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
    } catch { Write-Log "写入语言偏好失败(不影响汉化): $($_.Exception.Message)" }
}

function Invoke-Hanhua {
    $vm = Get-VMwareInfo
    if (-not $vm) { return '错误: 未找到 vmware.exe。请把本工具放到 VMware 安装根目录, 或确认已安装 VMware Workstation。' }
    $Script:VMwareDir = $vm.Dir
    $label = Get-VersionLabel $vm.FileVersion
    Write-Log ("检测到 VMware Workstation: 版本 {0}  (识别为: {1})" -f $vm.FileVersion, $label)
    Write-Log "安装目录: $($vm.Dir)"

    if ($label -eq '17x') {
        return '检测到 VMware Workstation 17.x: 官方自带简体中文, 无需汉化。可在 编辑 -> 首选项 -> 语言 中切换。'
    }
    if ($label -eq 'unknown' -or $label -eq 'other') {
        if (-not $Script:Headless) {
            $r = [System.Windows.Forms.MessageBox]::Show(
                "未能确认版本 ($($vm.FileVersion))。仍要尝试汉化吗? (若失败请检查语言包是否匹配)",
                '版本未知', [System.Windows.Forms.MessageBoxButtons]::YesNo,
                [System.Windows.Forms.MessageBoxIcon]::Question)
            if ($r -ne [System.Windows.Forms.DialogResult]::Yes) { return '已取消。' }
        } else {
            Write-Log '警告: 版本未能识别, 继续尝试汉化。'
        }
    }

    if (-not (Confirm-StopVMware)) { return '已取消: 请先关闭 VMware 再汉化。' }

    $msgsDir = Join-Path $vm.Dir 'messages'
    if (-not (Test-Path $msgsDir)) { New-Item -ItemType Directory -Path $msgsDir -Force | Out-Null }

    # ---- 1) 语言包: 仅使用工具内置语言包 ----
    Write-Log '使用工具内置语言包...'
    $zhDir = Get-EmbeddedPack
    $sourceNote = '(内置语言包)'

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
    foreach ($req in $Script:PackRequired) {
        $src = Join-Path $zhDir $req.Name
        if (Test-Path $src) {
            Copy-Item $src $target -Force
            Write-Log "已写入: messages\$($Script:LocaleDir)\$($req.Name)  ($((Get-Item (Join-Path $target $req.Name)).Length) bytes)"
        }
    }

    Set-PrefLocale $Script:LocaleDir

    $note = ''
    if ($label -eq '26H1') { $note = "`n提示: 26H1 使用的也是同一套方案(Kuroba-Sayuki 标注已测试可用), 若个别新界面无翻译属正常现象。" }
    return ("汉化完成! $sourceNote`n`n请完全退出 VMware 后重新启动, 界面即为简体中文:`n" +
            "若仍是英文, 请确认 %APPDATA%\VMware\preferences.ini 中存在 pref.locale = `"$($Script:LocaleDir)`" 后重试。$note")
}

# =====================================================================
#  图形界面
# =====================================================================
function Show-GUI {
    param($VmInfo)
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'VMware Workstation 汉化一键工具'
    $form.Size = New-Object System.Drawing.Size(720, 500)
    $form.StartPosition = 'CenterScreen'
    $form.MaximizeBox = $false
    $form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)

    $lblInfo = New-Object System.Windows.Forms.Label
    $lblInfo.Location = New-Object System.Drawing.Point(12, 10)
    $lblInfo.Size = New-Object System.Drawing.Size(680, 46)
    $lblInfo.TextAlign = 'MiddleLeft'
    if ($VmInfo) {
        $lbl = Get-VersionLabel $VmInfo.FileVersion
        $lblInfo.Text = "检测到: VMware Workstation $($VmInfo.FileVersion)  (识别为: $lbl)`r`n安装目录: $($VmInfo.Dir)"
    } else {
        $lblInfo.Text = '未检测到 VMware Workstation (本工具目录下没有 vmware.exe, 也未在注册表/常见路径找到)。' +
                       '请把本工具放到 VMware 安装根目录后再试。'
    }
    $form.Controls.Add($lblInfo)

    $txtLog = New-Object System.Windows.Forms.TextBox
    $txtLog.Multiline = $true
    $txtLog.ReadOnly = $true
    $txtLog.ScrollBars = 'Vertical'
    $txtLog.Location = New-Object System.Drawing.Point(12, 64)
    $txtLog.Size = New-Object System.Drawing.Size(680, 330)
    $txtLog.Font = New-Object System.Drawing.Font('Consolas', 9)
    $form.Controls.Add($txtLog)
    $Script:LogBox = $txtLog

    $btnHanhua = New-Object System.Windows.Forms.Button
    $btnHanhua.Text = '一键汉化'
    $btnHanhua.Location = New-Object System.Drawing.Point(12, 410)
    $btnHanhua.Size = New-Object System.Drawing.Size(120, 36)

    $btnRestore = New-Object System.Windows.Forms.Button
    $btnRestore.Text = '一键恢复(还原)'
    $btnRestore.Location = New-Object System.Drawing.Point(142, 410)
    $btnRestore.Size = New-Object System.Drawing.Size(150, 36)

    $btnOpen = New-Object System.Windows.Forms.Button
    $btnOpen.Text = '打开安装目录'
    $btnOpen.Location = New-Object System.Drawing.Point(302, 410)
    $btnOpen.Size = New-Object System.Drawing.Size(120, 36)

    $btnExit = New-Object System.Windows.Forms.Button
    $btnExit.Text = '退出'
    $btnExit.Location = New-Object System.Drawing.Point(432, 410)
    $btnExit.Size = New-Object System.Drawing.Size(110, 36)

    $btnHanhua.Add_Click({
        $btnHanhua.Enabled = $false
        try { $r = Invoke-Hanhua; Write-Log ('>>> ' + $r); Show-Msg $r } catch { Write-Log ('错误: ' + $_.Exception.Message); Show-Msg $_.Exception.Message '错误' 'Err' }
        finally { $btnHanhua.Enabled = $true }
    })
    $btnRestore.Add_Click({
        $btnRestore.Enabled = $false
        try { $r = Invoke-Restore $Script:VMwareDir; Write-Log ('>>> ' + $r); Show-Msg $r } catch { Write-Log ('错误: ' + $_.Exception.Message); Show-Msg $_.Exception.Message '错误' 'Err' }
        finally { $btnRestore.Enabled = $true }
    })
    $btnOpen.Add_Click({ try { if (Test-Path $Script:VMwareDir) { Start-Process explorer.exe $Script:VMwareDir } } catch { } })
    $btnExit.Add_Click({ $form.Close() })

    $form.Controls.Add($btnHanhua)
    $form.Controls.Add($btnRestore)
    $form.Controls.Add($btnOpen)
    $form.Controls.Add($btnExit)

    Write-Log '欢迎使用 VMware Workstation 汉化一键工具'
    Write-Log '使用: 点击 [一键汉化] 自动备份并写入简体中文; [一键恢复] 还原原状。'
    Write-Log '原理: 语言文件放入 messages\zh_CN, 并设置 pref.locale = "zh_CN"。'
    Write-Log '语言包: 已内置在工具内, 全程离线, 无需联网。'
    [void]$form.ShowDialog()
}

# =====================================================================
#  入口
# =====================================================================
$vm = Get-VMwareInfo
if ($Script:Headless) {
    if ($Auto -eq 'hanhua') { try { Write-Log (Invoke-Hanhua) } catch { Write-Log ('错误: ' + $_.Exception.Message) } }
    elseif ($Auto -eq 'restore') { try { Write-Log (Invoke-Restore $Script:VMwareDir) } catch { Write-Log ('错误: ' + $_.Exception.Message) } }
    return
}
Show-GUI $vm
