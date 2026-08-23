#Requires -Version 5.0
# =====================================================================
#  VMwareWorkstation一键汉化工具 - 构建脚本
#  用法(仓库根目录):
#     powershell -ExecutionPolicy Bypass -File build/build.ps1
#  产物: release/VMwareWorkstation一键汉化工具.bat (单文件, 语言包内嵌, 纯离线)
#  语言包: 官方 17.6.4 提取 (优先 build/zh_CN_pack.zip, 否则自动从已安装的 17.x 提取)
# =====================================================================
$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Parent $PSScriptRoot
$SrcPs1   = Join-Path $RepoRoot 'src\vmware_zhcn_tool.ps1'
$PackZip  = Join-Path $RepoRoot 'build\zh_CN_pack.zip'
$ReleaseDir = Join-Path $RepoRoot 'release'
$OutBat   = Join-Path $ReleaseDir 'VMwareWorkstation一键汉化工具.bat'

if (-not (Test-Path $SrcPs1)) { throw "未找到源码: $SrcPs1" }

# ---------- 1) 语言包(官方 17.6.4 提取) ----------
if (-not (Test-Path $PackZip)) {
    Write-Host "未找到 build/zh_CN_pack.zip, 尝试从已安装的 VMware 17.x 提取官方语言包..."
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $found = $null
    foreach ($d in @('C:\Program Files (x86)\VMware\VMware Workstation',
                     'C:\Program Files\VMware\VMware Workstation',
                     'C:\Program Files (x86)\VMware\VMware Workstation Pro',
                     'C:\Program Files\VMware\VMware Workstation Pro')) {
        if (Test-Path (Join-Path $d 'messages\zh_CN\vmappsdk-zh_CN.dll')) { $found = Join-Path $d 'messages\zh_CN'; break }
    }
    if (-not $found) {
        Write-Host "错误: 找不到官方语言包。" -ForegroundColor Red
        Write-Host "请任选其一:" -ForegroundColor Yellow
        Write-Host "  a) 安装官方 VMware Workstation 17.6.4, 然后重试本脚本(自动提取)" -ForegroundColor Yellow
        Write-Host "  b) 手动把 17.6.4 安装目录 messages\zh_CN\ 下的三个文件打成 zip, 放到: $PackZip" -ForegroundColor Yellow
        exit 1
    }
    $z = [System.IO.Compression.ZipFile]::Open($PackZip, 'Create')
    $okAll = $true
    foreach ($f in @('vmappsdk-zh_CN.dll', 'vmui-zh_CN.dll', 'vmware.vmsg')) {
        $src = Join-Path $found $f
        if (-not (Test-Path $src)) { $okAll = $false; break }
        $e = $z.CreateEntry($f)
        $es = $e.Open()
        $fs = [IO.File]::OpenRead($src)
        $fs.CopyTo($es)
        $fs.Close(); $es.Close()
    }
    $z.Dispose()
    if (-not $okAll) {
        Remove-Item $PackZip -Force -ErrorAction SilentlyContinue
        throw "提取失败: $found 缺少必要语言文件"
    }
    Write-Host "  已从 $found 提取官方语言包 ($((Get-Item $PackZip).Length) bytes)"
} else {
    Write-Host "使用已存在的语言包: $PackZip"
}

# 构建产物会把该 zip 原样内嵌；构建前按文件逐一校验，避免把损坏或来源不明的文件发布出去。
function Test-LanguagePack {
    param([string]$ZipPath)
    $expected = @{
        'vmappsdk-zh_CN.dll' = '5E6BB72D90562A2CB20B10A8D92E4A4ACEB4A0265396AA85265DC37934302FF7'
        'vmui-zh_CN.dll'     = 'EB184CBF2620CF78A2115981EECE6A605CCD9EDBC09F0DC22A3F30AE5E52876E'
        'vmware.vmsg'        = '1B0D67EC612C1EE3999D6E739363E191654F02BB699CAD9D4868EB72FD526C7D'
    }
    $temp = Join-Path $env:TEMP ('vmw_pack_verify_' + [guid]::NewGuid().ToString('N'))
    try {
        Expand-Archive -LiteralPath $ZipPath -DestinationPath $temp -Force
        foreach ($name in $expected.Keys) {
            $file = Join-Path $temp $name
            if (-not (Test-Path $file)) { throw "语言包缺少文件: $name" }
            if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $expected[$name]) {
                throw "语言包哈希不匹配: $name"
            }
        }
    } finally {
        Remove-Item $temp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Test-LanguagePack $PackZip
Write-Host "语言包 SHA256 校验通过。" -ForegroundColor Green

# ---------- 2) 生成单文件 bat ----------
function Get-B64Lines([byte[]]$bytes) {
    $b64 = [Convert]::ToBase64String($bytes)
    $chunks = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $b64.Length; $i += 4000) {
        $len = [Math]::Min(4000, $b64.Length - $i)
        $chunks.Add($b64.Substring($i, $len))
    }
    return $chunks
}

$header = @'
@echo off
setlocal EnableExtensions
title VMware Workstation Hanhua Tool v1.2.3

rem ============================================================
rem  VMwareWorkstation One-Click Chinese Localization Tool v1.2.3
rem  Copyright (c) 2026 Dylan37670
rem  License: PolyForm Perimeter License 1.0.1
rem  Required Notice: Copyright (c) 2026 Dylan37670.
rem  No unauthorized resale, repackaging, or competitive distribution.
rem  https://github.com/Dylan37670/VMware-Workstation-Hanhua-Tool
rem  Place this file in any local folder, then double-click it.
rem  VMware is detected automatically; UAC is requested only when needed.
rem  Language pack is embedded - no network needed.
rem ============================================================
set "VMW_DIR=%~dp0"
set "VMW_SELF=%~f0"

rem ---- extract embedded PowerShell payload and run ----
powershell -NoProfile -ExecutionPolicy Bypass -Sta -Command "$f=$env:VMW_SELF;$L=[IO.File]::ReadAllLines($f);$i=0;while($i -lt $L.Count -and $L[$i] -ne '__DSH_PAYLOAD__'){$i++};if($i -ge $L.Count){Write-Host 'payload not found';exit 1};$j=$i+1;while($j -lt $L.Count -and $L[$j] -ne '__DSH_PAYLOAD_ZIP__'){$j++};$b=($L[($i+1)..($j-1)] -join '');$p=Join-Path $env:TEMP ('vmw_zhcn_'+[guid]::NewGuid().ToString('N')+'.ps1');[IO.File]::WriteAllBytes($p,[Convert]::FromBase64String($b));$code=0;try{& $p -Auto $env:VMW_AUTO;if($LASTEXITCODE){$code=$LASTEXITCODE}}catch{if($_.Exception.Message -notmatch '^错误'){Write-Host ('错误: '+$_.Exception.Message) -ForegroundColor Red};$code=1}finally{Remove-Item $p -Force -ErrorAction SilentlyContinue};exit $code"
set "VMW_EXIT=%ERRORLEVEL%"
exit /b %VMW_EXIT%
__DSH_PAYLOAD__
'@

# PS payload: UTF-8 with BOM (PowerShell 5.1 需要 BOM 才能正确读取中文)
$bytes = [IO.File]::ReadAllBytes($SrcPs1)
$bom = [byte[]](0xEF, 0xBB, 0xBF)
if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
    $all = $bytes
} else {
    $all = $bom + $bytes
}

$content = $header + "`r`n" + ((Get-B64Lines $all) -join "`r`n") + "`r`n"

$zipBytes = [IO.File]::ReadAllBytes($PackZip)
$content += '__DSH_PAYLOAD_ZIP__' + "`r`n" + ((Get-B64Lines $zipBytes) -join "`r`n") + "`r`n"

if (-not (Test-Path $ReleaseDir)) { New-Item -ItemType Directory -Path $ReleaseDir -Force | Out-Null }
[IO.File]::WriteAllBytes($OutBat, [Text.Encoding]::ASCII.GetBytes($content))

$sz = [Math]::Round((Get-Item $OutBat).Length / 1MB, 2)
Write-Host ""
Write-Host "构建完成: $OutBat ($sz MB)" -ForegroundColor Green
Write-Host "用法: 把该 bat 放在任意本地文件夹, 双击运行, 点 [一键汉化]。"
Write-Host "注意: 产物内含语言包(提取自 VMware 官方 17.6.4, 版权归 VMware/Broadcom, 仅供个人学习), 分发请遵守 NOTICE.md。"
