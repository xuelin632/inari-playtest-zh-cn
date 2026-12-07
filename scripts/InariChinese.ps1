param(
    [ValidateSet('Install', 'Restore')][string]$Action = 'Install',
    [string]$GamePath = '',
    [switch]$NonInteractive
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$packageRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'Common.ps1')
$temporary = $null
try {
    $config = Get-Content -LiteralPath (Join-Path $packageRoot 'package.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $GamePath = Resolve-GameDirectory -GamePath $GamePath -NonInteractive:$NonInteractive
    Write-Host ('游戏位置：' + $GamePath)
    if (Get-Process -Name Inari -ErrorAction SilentlyContinue) { throw '请先退出 INARI，再安装或卸载补丁。' }
    $managed = Join-Path $GamePath 'Inari_Data\Managed'
    $runtime = Join-Path $managed 'Inari.Runtime.dll'
    $actual = Get-SHA256 $runtime

    $supportedBuilds = if ($config.supportedBuilds -and @($config.supportedBuilds).Count -gt 0) {
        @($config.supportedBuilds)
    }
    else {
        @([pscustomobject]@{
            steamBuild = $config.steamBuild
            originalSha256 = $config.originalSha256
            patchedSha256 = $config.patchedSha256
        })
    }
    $targetBuild = $supportedBuilds | Where-Object { $actual -eq $_.originalSha256 -or $actual -eq $_.patchedSha256 } | Select-Object -First 1
    if (-not $targetBuild) {
        $buildList = ($supportedBuilds | ForEach-Object { $_.steamBuild }) -join ' / '
        throw ('游戏版本不匹配或文件已被其他补丁修改。此包适配 Steam Build ' + $buildList + '，未修改游戏文件。')
    }
    Write-Host ('识别到游戏版本：Steam Build ' + $targetBuild.steamBuild)

    $backup = Join-Path $GamePath 'InariChinese_Backup'
    $originalFile = Join-Path $backup 'Inari.Runtime.dll.original'
    $translationDir = Join-Path $GamePath 'Inari_Data\StreamingAssets\InariChinese'
    if ($Action -eq 'Restore') {
        if (!(Test-Path -LiteralPath $originalFile -PathType Leaf)) { throw '没有找到原版备份，未执行卸载。请使用当时安装补丁的游戏目录。' }
        if ((Get-SHA256 $originalFile) -ne $targetBuild.originalSha256) { throw '原版备份校验失败（可能是旧版游戏残留备份），未执行卸载。可通过 Steam 验证游戏文件恢复。' }
        Copy-CleanFile $originalFile $runtime
        foreach ($file in @((Join-Path $managed 'InariChinese.dll'), (Join-Path $translationDir 'zh-Hans.json'))) {
            if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file -Force }
        }
        try {
            if ([IO.Directory]::Exists($translationDir) -and @([IO.Directory]::GetFileSystemEntries($translationDir)).Count -eq 0) {
                [IO.Directory]::Delete($translationDir, $false)
            }
        }
        catch { }
        Write-Host '已恢复原版。原版备份仍保留，游戏存档不会被删除。' -ForegroundColor Green
    }
    else {
        foreach ($item in $config.files.PSObject.Properties) {
            $file = Join-Path $packageRoot $item.Name
            if (!(Test-Path -LiteralPath $file -PathType Leaf) -or (Get-SHA256 $file) -ne $item.Value) { throw ('补丁文件缺失或损坏：' + $item.Name + '。请完整解压原始压缩包。') }
        }
        $fontFiles = @('msyh.ttc', 'msyh.ttf', 'simsun.ttc', 'simsun.ttf')
        $fontDirs = @(
            [Environment]::GetFolderPath([Environment+SpecialFolder]::Fonts),
            [IO.Path]::Combine($env:LOCALAPPDATA, 'Microsoft\Windows\Fonts')
        )
        $hasChineseFont = $false
        foreach ($dir in $fontDirs) {
            if ([string]::IsNullOrWhiteSpace($dir)) { continue }
            foreach ($fontFile in $fontFiles) {
                if ([IO.File]::Exists([IO.Path]::Combine($dir, $fontFile))) {
                    $hasChineseFont = $true
                    break
                }
            }
            if ($hasChineseFont) { break }
        }
        if (!$hasChineseFont) {
            try {
                Add-Type -AssemblyName System.Drawing
                $collection = New-Object System.Drawing.Text.InstalledFontCollection
                try {
                    foreach ($family in $collection.Families) {
                        if ($family.Name -in @('Microsoft YaHei', '微软雅黑', 'SimSun', '宋体')) {
                            $hasChineseFont = $true
                            break
                        }
                    }
                }
                finally { $collection.Dispose() }
            }
            catch { }
        }
        if (!$hasChineseFont) {
            throw '未找到微软雅黑或宋体。请先为 Windows 安装简体中文字体，再安装补丁。'
        }

        $archiveOldBackup = $false
        if (Test-Path -LiteralPath $originalFile -PathType Leaf) {
            $existingBackupHash = Get-SHA256 $originalFile
            if ($existingBackupHash -eq $targetBuild.originalSha256) {
                $source = $originalFile
            }
            elseif ($actual -eq $targetBuild.originalSha256) {
                $source = $runtime
                $archiveOldBackup = $true
            }
            else {
                throw '现有原版备份与当前游戏版本不符，请先通过 Steam 验证游戏文件，再重新安装。'
            }
        }
        elseif ($actual -eq $targetBuild.originalSha256) { $source = $runtime }
        else { throw '游戏已打补丁但原版备份缺失，请先通过 Steam 验证游戏文件，再重新安装。' }

        $temporary = Join-Path ([IO.Path]::GetTempPath()) ('InariChinese-' + [Guid]::NewGuid().ToString('N') + '.dll')
        New-ChineseRuntime -Original $source -ChineseModule (Join-Path $packageRoot 'payload\InariChinese.dll') -CecilLibrary (Join-Path $packageRoot 'lib\Mono.Cecil.dll') -ManagedDirectory $managed -Destination $temporary
        if ((Get-SHA256 $temporary) -ne $targetBuild.patchedSha256) { throw '生成的补丁与已验证版本不一致，未写入游戏文件。' }
        New-Item -ItemType Directory -Force -Path $backup, $translationDir, (Join-Path $backup 'scripts') | Out-Null
        if ($archiveOldBackup) {
            $oldBackupHash = Get-SHA256 $originalFile
            $archivedBackup = Join-Path $backup ('Inari.Runtime.dll.original.old_' + $oldBackupHash.Substring(0, 8))
            Copy-CleanFile $originalFile $archivedBackup
            Copy-CleanFile $runtime $originalFile
            Write-Host ('检测到旧版本原版备份，已归档并更新为 Build ' + $targetBuild.steamBuild + ' 的原版备份。')
        }
        elseif (!(Test-Path -LiteralPath $originalFile -PathType Leaf)) {
            Copy-CleanFile $runtime $originalFile
        }
        Copy-CleanFile (Join-Path $PSScriptRoot 'InariChinese.ps1') (Join-Path $backup 'scripts\InariChinese.ps1')
        Copy-CleanFile (Join-Path $PSScriptRoot 'Common.ps1') (Join-Path $backup 'scripts\Common.ps1')
        Copy-CleanFile (Join-Path $packageRoot 'package.json') (Join-Path $backup 'package.json')
        $backupLauncher = @(
            '@echo off',
            'chcp 65001 >nul',
            'if not exist "%~dp0scripts\InariChinese.ps1" (',
            '    echo [ERROR] scripts\InariChinese.ps1 not found.',
            '    pause',
            '    exit /b 1',
            ')',
            'powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0scripts\InariChinese.ps1" -Action Restore -GamePath "%~dp0.."',
            'set "patch_exit=%errorlevel%"',
            'echo.',
            'pause',
            'exit /b %patch_exit%',
            ''
        ) -join "`r`n"
        [IO.File]::WriteAllText((Join-Path $backup 'Uninstall.cmd'), $backupLauncher, [Text.Encoding]::ASCII)
        Copy-CleanFile (Join-Path $packageRoot 'payload\zh-Hans.json') (Join-Path $translationDir 'zh-Hans.json')
        Copy-CleanFile (Join-Path $packageRoot 'payload\InariChinese.dll') (Join-Path $managed 'InariChinese.dll')
        Copy-CleanFile $temporary $runtime
        Write-Host ('简体中文补丁 ' + $config.version + ' 安装成功。') -ForegroundColor Green
        Write-Host '启动游戏，点击主菜单的 Language / 语言，切换到“语言 - 简体中文”。'
        Write-Host ('卸载入口：' + (Join-Path $backup 'Uninstall.cmd'))
    }
}
catch {
    Write-Host ('操作失败：' + $_.Exception.Message) -ForegroundColor Red
    $ex = $_.Exception
    if (($ex -is [UnauthorizedAccessException]) -or
        ($ex.InnerException -is [UnauthorizedAccessException]) -or
        ($ex.Message -match '拒绝访问|访问被拒绝|Access.*denied|UnauthorizedAccess')) {
        Write-Host '请退出游戏后，右键安装或卸载脚本，选择“以管理员身份运行”。'
    }
    exit 1
}
finally {
    if ($temporary -and (Test-Path -LiteralPath $temporary -PathType Leaf)) { Remove-Item -LiteralPath $temporary }
}