#Requires -Version 5.0
# =====================================================================
#  VMware Workstation 汉化一键工具 - 构建脚本
#  用法(仓库根目录):
#     powershell -ExecutionPolicy Bypass -File build/build.ps1
#  产物: release/VMwareWorkstation汉化一键工具.bat (单文件, 语言包内嵌, 纯离线)
#  语言包: 从 Hermione027 的 GitHub Release 下载 zh_CN.zip (Apache-2.0)
# =====================================================================
$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Parent $PSScriptRoot
$SrcPs1   = Join-Path $RepoRoot 'src\vmware_zhcn_tool.ps1'
$PackZip  = Join-Path $RepoRoot 'build\zh_CN_pack.zip'
$ReleaseDir = Join-Path $RepoRoot 'release'
$OutBat   = Join-Path $ReleaseDir 'VMwareWorkstation汉化一键工具.bat'
$PackUrl  = 'https://github.com/Hermione027/VMware-Workstation-Pro-25H2-zh_CN/releases/download/Luo/zh_CN.zip'

if (-not (Test-Path $SrcPs1)) { throw "未找到源码: $SrcPs1" }

# ---------- 1) 语言包 ----------
if (-not (Test-Path $PackZip)) {
    Write-Host "下载语言包 (Apache-2.0, 来自 Hermione027 Release):"
    Write-Host "  $PackUrl"
    try {
        Invoke-WebRequest -Uri $PackUrl -OutFile $PackZip -UseBasicParsing -TimeoutSec 180
    } catch {
        Write-Host "下载失败: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "请手动下载 zh_CN.zip 后放到: $PackZip" -ForegroundColor Yellow
        exit 1
    }
    $len = (Get-Item $PackZip).Length
    if ($len -lt 100KB) { throw "语言包异常(过小): $len bytes" }
    Write-Host "  下载完成: $len bytes"
} else {
    Write-Host "使用已存在的语言包: $PackZip"
}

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
title VMware Workstation Hanhua Tool

rem ============================================================
rem  VMware Workstation One-Click Chinese Localization Tool
rem  https://github.com/<your-name>/VMware-Workstation-Hanhua-Tool
rem  Place this file in the VMware Workstation installation
rem  root folder, then double-click it.
rem  Language pack is embedded - no network needed.
rem ============================================================
set "VMW_DIR=%~dp0"
set "VMW_SELF=%~f0"

rem ---- check writable; if not, relaunch elevated ----
set "TESTFILE=%VMW_DIR%.__vmw_write_test_%RANDOM%.tmp"
echo ok > "%TESTFILE%" 2>nul
if exist "%TESTFILE%" (
  del /q "%TESTFILE%" >nul 2>nul
) else (
  echo Requesting administrator privileges. Please click Yes on the UAC prompt...
  powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

rem ---- extract embedded PowerShell payload and run ----
powershell -NoProfile -ExecutionPolicy Bypass -Sta -Command "$f='%~f0';$L=[IO.File]::ReadAllLines($f);$i=0;while($i -lt $L.Count -and $L[$i] -ne '__DSH_PAYLOAD__'){$i++};if($i -ge $L.Count){Write-Host 'payload not found';exit 1};$j=$i+1;while($j -lt $L.Count -and $L[$j] -ne '__DSH_PAYLOAD_ZIP__'){$j++};$b=($L[($i+1)..($j-1)] -join '');$p=Join-Path $env:TEMP ('vmw_zhcn_'+[guid]::NewGuid().ToString('N')+'.ps1');[IO.File]::WriteAllBytes($p,[Convert]::FromBase64String($b));try{& $p -Auto $env:VMW_AUTO}finally{Remove-Item $p -Force -ErrorAction SilentlyContinue}"
exit /b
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
Write-Host "用法: 把该 bat 放到 VMware 安装根目录, 双击运行, 点 [一键汉化]。"
Write-Host "注意: 产物内含 Apache-2.0 语言包(源自 VMware 17.6.4), 分发请遵守 NOTICE.md。"
