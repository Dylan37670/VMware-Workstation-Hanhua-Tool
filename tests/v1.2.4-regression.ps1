#Requires -Version 5.1
$ErrorActionPreference = 'Stop'

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

function Assert-Equal {
    param($Expected, $Actual, [string]$Message)
    if ($Expected -ne $Actual) { throw "ASSERT FAILED: $Message (expected=[$Expected], actual=[$Actual])" }
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$sourcePath = Join-Path $repoRoot 'src\vmware_zhcn_tool.ps1'
$source = [IO.File]::ReadAllText($sourcePath, (New-Object Text.UTF8Encoding($false, $true)))
$entryMarker = "# =====================================================================`r`n#  " + [char]0x5165 + [char]0x53E3
$entryIndex = $source.IndexOf($entryMarker, [StringComparison]::Ordinal)
if ($entryIndex -lt 0) {
    $entryMarker = "# =====================================================================`n#  " + [char]0x5165 + [char]0x53E3
    $entryIndex = $source.IndexOf($entryMarker, [StringComparison]::Ordinal)
}
if ($entryIndex -lt 0) { throw 'Could not locate source entry marker.' }
. ([scriptblock]::Create($source.Substring(0, $entryIndex)))

$testRoot = Join-Path $env:TEMP ('vmw_v124_regression_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $testRoot | Out-Null
try {
    $cn = ([string][char]0x4E2D) + ([string][char]0x6587)
    $vmDir = Join-Path $testRoot ('VMware_' + $cn + '_path')
    $liveZh = Join-Path $vmDir 'messages\zh_CN'
    $nested = Join-Path $liveZh ($cn + '_nested')
    New-Item -ItemType Directory -Path $nested -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $liveZh 'plain.txt'), 'plain', [Text.Encoding]::ASCII)
    [IO.File]::WriteAllText((Join-Path $nested ($cn + '.txt')), $cn, (New-Object Text.UTF8Encoding($false)))
    $hiddenPath = Join-Path $liveZh 'hidden.bin'
    [IO.File]::WriteAllBytes($hiddenPath, [byte[]](1, 2, 3, 4))
    [IO.File]::SetAttributes($hiddenPath, [IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System -bor [IO.FileAttributes]::ReadOnly)

    $Script:AppDataVMware = Join-Path $testRoot 'profile\VMware'
    $Script:PrefsFile = Join-Path $Script:AppDataVMware 'preferences.ini'
    New-Item -ItemType Directory -Path $Script:AppDataVMware -Force | Out-Null
    [IO.File]::WriteAllLines($Script:PrefsFile, [string[]]@('pref.locale = "en_US"', ('note = "' + $cn + '"')), (New-Object Text.UTF8Encoding($false)))

    $backup = New-PersistentBackup $vmDir '26.0.1'
    Assert-True (Test-Path -LiteralPath $backup.Dir -PathType Container) 'fixed backup was not created'
    $reason = ''
    $manifest = Read-BackupManifest $backup.Dir $vmDir ([ref]$reason)
    Assert-True ($null -ne $manifest) ("Chinese path manifest validation failed: " + $reason)
    Assert-Equal 3 (@($manifest.originalZhCnFiles).Count) 'hidden/system file was omitted from manifest'
    Assert-True (@($manifest.originalZhCnFiles | Where-Object { $_.path -eq 'hidden.bin' }).Count -eq 1) 'hidden file entry missing'

    $manifestPath = Join-Path $backup.Dir $Script:ManifestName
    $validManifestBytes = [IO.File]::ReadAllBytes($manifestPath)
    # A schema-v1 manifest written by v1.2.3 remains readable even if it omitted hidden/system entries.
    $legacyManifest = $manifest | ConvertTo-Json -Depth 8 | ConvertFrom-Json
    $legacyManifest.toolVersion = '1.2.3'
    $legacyManifest.originalZhCnFiles = @($legacyManifest.originalZhCnFiles | Where-Object { $_.path -ne 'hidden.bin' })
    Write-BackupManifest $backup.Dir $legacyManifest
    $reason = ''
    $legacyRead = Read-BackupManifest $backup.Dir $vmDir ([ref]$reason)
    Assert-True ($null -ne $legacyRead) ("v1.2.3 schema-v1 compatibility failed: " + $reason)
    Assert-Equal 3 (@($legacyRead.originalZhCnFiles).Count) 'legacy hidden entries were not completed for current validation'
    [IO.File]::WriteAllBytes($manifestPath, $validManifestBytes)

    [IO.File]::WriteAllBytes($manifestPath, [byte[]](0xFF, 0xFF, 0xFF))
    $reason = ''
    Assert-True ($null -eq (Read-BackupManifest $backup.Dir $vmDir ([ref]$reason))) 'invalid UTF-8 manifest was accepted'
    Assert-True ($reason -match 'UTF-8') 'invalid UTF-8 reason was not specific'

    [IO.File]::WriteAllText($manifestPath, '{broken', (New-Object Text.UTF8Encoding($false)))
    $reason = ''
    Assert-True ($null -eq (Read-BackupManifest $backup.Dir $vmDir ([ref]$reason))) 'invalid JSON manifest was accepted'
    Assert-True ($reason -match 'JSON') 'invalid JSON reason was not specific'
    [IO.File]::WriteAllBytes($manifestPath, $validManifestBytes)

    $manifest = Read-BackupManifest $backup.Dir $vmDir
    $manifest.toolId = 'wrong-tool'
    Write-BackupManifest $backup.Dir $manifest
    $reason = ''
    Assert-True ($null -eq (Read-BackupManifest $backup.Dir $vmDir ([ref]$reason))) 'wrong tool id was accepted'
    Assert-True ($reason -match (([string][char]0x6807) + ([string][char]0x8BC6))) 'wrong tool id reason was not specific'
    [IO.File]::WriteAllBytes($manifestPath, $validManifestBytes)

    $reason = ''
    Assert-True ($null -eq (Read-BackupManifest $backup.Dir ($vmDir + '_other') ([ref]$reason))) 'path mismatch was accepted'
    Assert-True ($reason -match (([string][char]0x8DEF) + ([string][char]0x5F84))) 'path mismatch reason was not specific'

    $originalDir = Join-Path $backup.Dir 'original_zh_CN'
    $movedOriginalDir = $originalDir + '.moved'
    Move-Item -LiteralPath $originalDir -Destination $movedOriginalDir
    $reason = ''
    Assert-True ($null -eq (Read-BackupManifest $backup.Dir $vmDir ([ref]$reason))) 'missing original directory was accepted'
    Assert-True ($reason -match (([string][char]0x7F3A) + ([string][char]0x5931))) 'missing directory reason was not specific'
    Move-Item -LiteralPath $movedOriginalDir -Destination $originalDir

    $manifest = Read-BackupManifest $backup.Dir $vmDir
    $manifest.originalZhCnFiles[0].length = [long]$manifest.originalZhCnFiles[0].length + 1
    Write-BackupManifest $backup.Dir $manifest
    $reason = ''
    Assert-True ($null -eq (Read-BackupManifest $backup.Dir $vmDir ([ref]$reason))) 'length mismatch was accepted'
    Assert-True ($reason -match (([string][char]0x5927) + ([string][char]0x5C0F))) 'length mismatch reason was not specific'
    [IO.File]::WriteAllBytes($manifestPath, $validManifestBytes)

    $manifest = Read-BackupManifest $backup.Dir $vmDir
    $manifest.originalZhCnFiles[0].sha256 = ('0' * 64)
    Write-BackupManifest $backup.Dir $manifest
    $reason = ''
    Assert-True ($null -eq (Read-BackupManifest $backup.Dir $vmDir ([ref]$reason))) 'hash mismatch was accepted'
    Assert-True ($reason -match 'SHA-256') 'hash mismatch reason was not specific'
    [IO.File]::WriteAllBytes($manifestPath, $validManifestBytes)

    $manifest = Read-BackupManifest $backup.Dir $vmDir
    $manifest.originalZhCnFiles = @($manifest.originalZhCnFiles | Select-Object -Skip 1)
    Write-BackupManifest $backup.Dir $manifest
    $reason = ''
    Assert-True ($null -eq (Read-BackupManifest $backup.Dir $vmDir ([ref]$reason))) 'file count mismatch was accepted'
    Assert-True ($reason -match (([string][char]0x6570) + ([string][char]0x91CF))) 'file count reason was not specific'
    [IO.File]::WriteAllBytes($manifestPath, $validManifestBytes)

    # Reopening/reapplying reuses the fixed baseline; restore returns to that baseline and removes it.
    $reused = New-PersistentBackup $vmDir '26.0.1'
    Assert-True (-not $reused.Created) 'repeat localization replaced the original baseline'
    Get-ChildItem -LiteralPath $liveZh -Recurse -Force | ForEach-Object { try { $_.Attributes = [IO.FileAttributes]::Normal } catch { } }
    Remove-Item -LiteralPath $liveZh -Recurse -Force
    New-Item -ItemType Directory -Path $liveZh -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $liveZh 'localized.txt'), 'localized', [Text.Encoding]::ASCII)
    Set-PrefLocale 'zh_CN'
    Set-BackupState $backup.Dir $vmDir 'active' '26.0.1'
    [IO.File]::WriteAllText((Join-Path $vmDir 'vmware.exe'), 'fixture', [Text.Encoding]::ASCII)
    $Script:RegressionVmDir = $vmDir
    $savedGetVmwareInfo = ${function:Get-VMwareInfo}
    $savedConfirmStop = ${function:Confirm-StopVMware}
    Set-Item Function:Get-VMwareInfo -Value {
        [pscustomobject]@{ Dir = $Script:RegressionVmDir; FileVersion = '26.0.1'; ProductVersion = '26.0.1' }
    }
    Set-Item Function:Confirm-StopVMware -Value { return $true }
    try { $restoreResult = Invoke-Restore $vmDir }
    finally {
        Set-Item Function:Get-VMwareInfo -Value $savedGetVmwareInfo
        Set-Item Function:Confirm-StopVMware -Value $savedConfirmStop
    }
    Assert-Equal ([string][char]0x5DF2 + [char]0x6062 + [char]0x590D + [char]0x6C49 + [char]0x5316 + [char]0x524D + [char]0x72B6 + [char]0x6001 + [char]0x3002) $restoreResult 'restore result was unexpected'
    Assert-True (-not (Test-Path -LiteralPath $backup.Dir)) 'successful restore did not remove fixed backup'
    Assert-True (Test-Path -LiteralPath (Join-Path $liveZh 'hidden.bin')) 'restore lost hidden original file'
    Assert-Equal 'en_US' (Get-PrefLocaleSnapshot $Script:PrefsFile).Value 'restore did not restore original locale'

    # Locale changes must preserve all other text and the original encoding/BOM.
    $encodings = @(
        [pscustomobject]@{ Name = 'utf8-bom'; Encoding = (New-Object Text.UTF8Encoding($true)); Bom = [byte[]](0xEF, 0xBB, 0xBF) },
        [pscustomobject]@{ Name = 'utf8-no-bom'; Encoding = (New-Object Text.UTF8Encoding($false)); Bom = [byte[]]@() },
        [pscustomobject]@{ Name = 'utf16-le'; Encoding = (New-Object Text.UnicodeEncoding($false, $true)); Bom = [byte[]](0xFF, 0xFE) },
        [pscustomobject]@{ Name = 'utf16-be'; Encoding = (New-Object Text.UnicodeEncoding($true, $true)); Bom = [byte[]](0xFE, 0xFF) },
        [pscustomobject]@{ Name = 'ansi'; Encoding = [Text.Encoding]::Default; Bom = [byte[]]@() }
    )
    foreach ($case in $encodings) {
        $prefDir = Join-Path $testRoot ('prefs_' + $case.Name)
        New-Item -ItemType Directory -Path $prefDir -Force | Out-Null
        $Script:AppDataVMware = $prefDir
        $Script:PrefsFile = Join-Path $prefDir 'preferences.ini'
        $expectedLines = [string[]]@('alpha = "1"', 'pref.locale = "en_US"', ('note = "' + $cn + '"'))
        [IO.File]::WriteAllLines($Script:PrefsFile, $expectedLines, $case.Encoding)
        $snapshot = Get-PrefLocaleSnapshot $Script:PrefsFile
        Set-PrefLocale 'zh_CN'
        $during = [IO.File]::ReadAllLines($Script:PrefsFile, $case.Encoding)
        Assert-True (($during -join "`n") -match [regex]::Escape($cn)) ($case.Name + ': non-locale Unicode text was damaged while applying')
        Set-PrefLocaleSnapshot $snapshot
        $afterLines = [IO.File]::ReadAllLines($Script:PrefsFile, $case.Encoding)
        $expectedOther = @($expectedLines | Where-Object { $_ -notmatch '^\s*pref\.locale\s*=' })
        $actualOther = @($afterLines | Where-Object { $_ -notmatch '^\s*pref\.locale\s*=' })
        Assert-Equal ($expectedOther -join "`n") ($actualOther -join "`n") ($case.Name + ': non-locale text changed after restore')
        $afterSnapshot = Get-PrefLocaleSnapshot $Script:PrefsFile
        Assert-Equal 'en_US' $afterSnapshot.Value ($case.Name + ': locale value was not restored')
        $afterBytes = [IO.File]::ReadAllBytes($Script:PrefsFile)
        for ($i = 0; $i -lt $case.Bom.Count; $i++) {
            Assert-Equal $case.Bom[$i] $afterBytes[$i] ($case.Name + ': BOM changed')
        }
        if ($case.Bom.Count -eq 0 -and $afterBytes.Length -ge 3) {
            Assert-True (-not ($afterBytes[0] -eq 0xEF -and $afterBytes[1] -eq 0xBB -and $afterBytes[2] -eq 0xBF)) ($case.Name + ': unexpected UTF-8 BOM')
        }
    }

    # The elevation bootstrap must carry automation and log settings even with Unicode paths.
    $elevationDir = Join-Path $testRoot ('elevation_' + $cn)
    New-Item -ItemType Directory -Path $elevationDir -Force | Out-Null
    $dummy = Join-Path $elevationDir 'capture.ps1'
    $captured = Join-Path $elevationDir 'captured.txt'
    $dummySource = '[IO.File]::WriteAllText((Join-Path $PSScriptRoot ''captured.txt''), $env:VMW_AUTO + ''|'' + $env:VMW_LOG, (New-Object Text.UTF8Encoding($false)))'
    [IO.File]::WriteAllText($dummy, $dummySource, (New-Object Text.UTF8Encoding($true)))
    $logPath = Join-Path $elevationDir ($cn + '_log.txt')
    $encoded = New-ElevationEncodedCommand -SelfPath $dummy -AutoMode 'restore' -LogPath $logPath
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -EncodedCommand $encoded
    if ($LASTEXITCODE -ne 0) { throw "Elevation bootstrap child exited with $LASTEXITCODE" }
    Assert-Equal ('restore|' + $logPath) ([IO.File]::ReadAllText($captured, (New-Object Text.UTF8Encoding($false, $true)))) 'elevation parameters were not preserved'

    # English paths plus absent, empty, and single-file zh_CN baselines.
    foreach ($shape in @('absent', 'empty', 'single')) {
        $shapeVm = Join-Path $testRoot ('shape_' + $shape)
        New-Item -ItemType Directory -Path (Join-Path $shapeVm 'messages') -Force | Out-Null
        $shapeZh = Join-Path $shapeVm 'messages\zh_CN'
        if ($shape -ne 'absent') { New-Item -ItemType Directory -Path $shapeZh -Force | Out-Null }
        if ($shape -eq 'single') { [IO.File]::WriteAllText((Join-Path $shapeZh 'one.txt'), 'one', [Text.Encoding]::ASCII) }
        $Script:PrefsFile = Join-Path $testRoot ('prefs_missing_' + $shape + '.ini')
        $shapeBackup = New-PersistentBackup $shapeVm '26.0.1'
        $reason = ''
        $shapeManifest = Read-BackupManifest $shapeBackup.Dir $shapeVm ([ref]$reason)
        Assert-True ($null -ne $shapeManifest) ($shape + ': baseline validation failed: ' + $reason)
        Assert-Equal ($shape -ne 'absent') ([bool]$shapeManifest.originalZhCnExists) ($shape + ': original directory state was wrong')
        $expectedCount = if ($shape -eq 'single') { 1 } else { 0 }
        Assert-Equal $expectedCount (@($shapeManifest.originalZhCnFiles).Count) ($shape + ': original file count was wrong')
    }

    # Legacy timestamp backups migrate from the earliest clean baseline and are removed afterward.
    $migrationVm = Join-Path $testRoot 'legacy_migration'
    New-Item -ItemType Directory -Path (Join-Path $migrationVm 'messages\zh_CN') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $migrationVm 'messages\zh_CN\live.txt'), 'localized', [Text.Encoding]::ASCII)
    $legacyClean = Join-Path $migrationVm 'vmware_zhcn_backup_20260820_120000_001'
    $legacyLater = Join-Path $migrationVm 'vmware_zhcn_backup_20260821_120000_001'
    New-Item -ItemType Directory -Path $legacyClean -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $legacyLater 'messages\zh_CN') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $legacyClean 'preferences.ini'), 'pref.locale = "zh_CN"', (New-Object Text.UTF8Encoding($false)))
    $Script:PrefsFile = Join-Path $testRoot 'migration_live_preferences.ini'
    $migrationBackup = New-PersistentBackup $migrationVm '26.0.1'
    Assert-Equal $legacyClean.Substring($legacyClean.LastIndexOf('\') + 1) ([string]$migrationBackup.Manifest.migratedFrom) 'wrong legacy baseline was selected'
    Assert-True (-not [bool]$migrationBackup.Manifest.originalZhCnExists) 'clean legacy baseline was treated as localized'
    Assert-True (-not [bool]$migrationBackup.Manifest.originalPrefLocalePresent) 'legacy residual zh_CN preference was treated as original'
    Assert-Equal 0 (@(Get-LegacyBackups $migrationVm).Count) 'legacy timestamp backups were not cleaned'

    # A failed post-write validation must leave neither the fixed backup nor .creating.*.
    $failureVm = Join-Path $testRoot 'forced_failure'
    New-Item -ItemType Directory -Path (Join-Path $failureVm 'messages\zh_CN') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $failureVm 'messages\zh_CN\x.txt'), 'x', [Text.Encoding]::ASCII)
    $Script:PrefsFile = Join-Path $testRoot 'missing_preferences.ini'
    $savedReadManifest = ${function:Read-BackupManifest}
    Set-Item Function:Read-BackupManifest -Value {
        param([string]$BackupDir, [string]$ExpectedVmDir, [ref]$FailureReason)
        if ($null -ne $FailureReason) { $FailureReason.Value = 'forced validation failure' }
        return $null
    }
    $failed = $false
    try { [void](New-PersistentBackup $failureVm '26.0.1') } catch { $failed = $true }
    finally { Set-Item Function:Read-BackupManifest -Value $savedReadManifest }
    Assert-True $failed 'forced validation failure did not stop backup creation'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $failureVm $Script:BackupDirName))) 'fixed backup remained after validation failure'
    Assert-Equal 0 (@(Get-ChildItem -LiteralPath $failureVm -Directory -Filter ($Script:BackupDirName + '.creating.*') -Force).Count) '.creating directory remained after validation failure'

    Write-Host 'v1.2.4 regression tests: PASS' -ForegroundColor Green
} finally {
    if ($testRoot.StartsWith(([IO.Path]::GetFullPath($env:TEMP)).TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase) -and
        (Split-Path -Leaf $testRoot) -like 'vmw_v124_regression_*') {
        Get-ChildItem -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object {
            try { $_.Attributes = [IO.FileAttributes]::Normal } catch { }
        }
        Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
