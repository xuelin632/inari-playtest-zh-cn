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
    if ($actual -ne $config.originalSha256 -and $actual -ne $config.patchedSha256) {
        throw ('游戏版本不匹配或文件已被其他补丁修改。此包适配 Steam Build ' + $config.steamBuild + '，未修改游戏文件。')
    }
    $backup = Join-Path $GamePath 'InariChinese_Backup'
    $originalFile = Join-Path $backup 'Inari.Runtime.dll.original'
    $translationDir = Join-Path $GamePath 'Inari_Data\StreamingAssets\InariChinese'
    if ($Action -eq 'Restore') {
        if (!(Test-Path -LiteralPath $originalFile -PathType Leaf)) { throw '没有找到原版备份，未执行卸载。请使用当时安装补丁的游戏目录。' }
        if ((Get-SHA256 $originalFile) -ne $config.originalSha256) { throw '原版备份校验失败，未执行卸载。可通过 Steam 验证游戏文件恢复。' }
        Copy-Item -LiteralPath $originalFile -Destination $runtime -Force
        foreach ($file in @((Join-Path $managed 'InariChinese.dll'), (Join-Path $translationDir 'zh-Hans.json'))) {
            if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
        }
        Write-Host '已恢复原版。原版备份仍保留，游戏存档不会被删除。' -ForegroundColor Green
    }
    else {
        foreach ($item in $config.files.PSObject.Properties) {
            $file = Join-Path $packageRoot $item.Name
            if (!(Test-Path -LiteralPath $file -PathType Leaf) -or (Get-SHA256 $file) -ne $item.Value) { throw ('补丁文件缺失或损坏：' + $item.Name + '。请完整解压原始压缩包。') }
        }
        $fonts = [Environment]::GetFolderPath([Environment+SpecialFolder]::Fonts)
        if (!(Test-Path -LiteralPath (Join-Path $fonts 'msyh.ttc')) -and !(Test-Path -LiteralPath (Join-Path $fonts 'simsun.ttc'))) {
            throw '未找到微软雅黑或宋体。请先为 Windows 安装简体中文字体，再安装补丁。'
        }
        if (Test-Path -LiteralPath $originalFile -PathType Leaf) {
            if ((Get-SHA256 $originalFile) -ne $config.originalSha256) { throw '现有原版备份与支持的游戏版本不符，未覆盖备份。' }
            $source = $originalFile
        }
        elseif ($actual -eq $config.originalSha256) { $source = $runtime }
        else { throw '游戏已打补丁但原版备份缺失，请先通过 Steam 验证游戏文件，再重新安装。' }
        $temporary = Join-Path ([IO.Path]::GetTempPath()) ('InariChinese-' + [Guid]::NewGuid().ToString('N') + '.dll')
        New-ChineseRuntime -Original $source -ChineseModule (Join-Path $packageRoot 'payload\InariChinese.dll') -CecilLibrary (Join-Path $packageRoot 'lib\Mono.Cecil.dll') -ManagedDirectory $managed -Destination $temporary
        if ((Get-SHA256 $temporary) -ne $config.patchedSha256) { throw '生成的补丁与已验证版本不一致，未写入游戏文件。' }
        New-Item -ItemType Directory -Force -Path $backup, $translationDir, (Join-Path $backup 'scripts') | Out-Null
        if (!(Test-Path -LiteralPath $originalFile)) { Copy-Item -LiteralPath $runtime -Destination $originalFile }
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'InariChinese.ps1'), (Join-Path $PSScriptRoot 'Common.ps1') -Destination (Join-Path $backup 'scripts') -Force
        Copy-Item -LiteralPath (Join-Path $packageRoot 'package.json') -Destination (Join-Path $backup 'package.json') -Force
        $backupLauncher = '@echo off' + "`r`n" + 'powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0scripts\InariChinese.ps1" -Action Restore -GamePath "%~dp0.."' + "`r`n" + 'pause' + "`r`n"
        [IO.File]::WriteAllText((Join-Path $backup 'Uninstall.cmd'), $backupLauncher, [Text.Encoding]::ASCII)
        Copy-Item -LiteralPath (Join-Path $packageRoot 'payload\zh-Hans.json') -Destination (Join-Path $translationDir 'zh-Hans.json') -Force
        Copy-Item -LiteralPath (Join-Path $packageRoot 'payload\InariChinese.dll') -Destination (Join-Path $managed 'InariChinese.dll') -Force
        Copy-Item -LiteralPath $temporary -Destination $runtime -Force
        Write-Host ('简体中文补丁 ' + $config.version + ' 安装成功。') -ForegroundColor Green
        Write-Host '启动游戏，点击主菜单的 Language / 语言，切换到“语言 - 简体中文”。'
        Write-Host ('卸载入口：' + (Join-Path $backup 'Uninstall.cmd'))
    }
}
catch {
    Write-Host ('操作失败：' + $_.Exception.Message) -ForegroundColor Red
    if ($_.Exception.Message -match '拒绝访问|Access.*denied|UnauthorizedAccess') {
        Write-Host '请退出游戏后，右键安装或卸载脚本，选择“以管理员身份运行”。'
    }
    exit 1
}
finally {
    if ($temporary -and (Test-Path -LiteralPath $temporary -PathType Leaf)) { Remove-Item -LiteralPath $temporary }
}
