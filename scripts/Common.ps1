function Test-GameDirectory {
    param([string]$Path)
    return (Test-Path -LiteralPath (Join-Path $Path 'Inari.exe') -PathType Leaf) -and
        (Test-Path -LiteralPath (Join-Path $Path 'Inari_Data\Managed\Inari.Runtime.dll') -PathType Leaf)
}

function Get-SteamRoots {
    $roots = @()
    foreach ($key in @('HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam')) {
        $item = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
        if ($item) {
            foreach ($property in @('SteamPath', 'InstallPath')) {
                if ($item.$property) { $roots += [string]$item.$property }
            }
        }
    }
    foreach ($parent in @(${env:ProgramFiles(x86)}, $env:ProgramFiles)) {
        if ($parent) { $roots += Join-Path $parent 'Steam' }
    }
    return $roots | Select-Object -Unique
}

function Find-GameDirectory {
    param([string[]]$SteamRoots = @())
    if (!$SteamRoots.Count) { $SteamRoots = @(Get-SteamRoots) }
    $libraries = @($SteamRoots)
    foreach ($root in $SteamRoots) {
        $vdf = Join-Path $root 'steamapps\libraryfolders.vdf'
        if (!(Test-Path -LiteralPath $vdf -PathType Leaf)) { continue }
        foreach ($match in [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s*"((?:\\.|[^"\\])*)"')) {
            $libraries += $match.Groups[1].Value.Replace('\\', '\')
        }
    }
    $candidates = @()
    foreach ($library in ($libraries | Select-Object -Unique)) {
        $steamapps = Join-Path $library 'steamapps'
        $installDir = 'INARI Playtest'
        $manifest = Join-Path $steamapps 'appmanifest_5573140.acf'
        if (Test-Path -LiteralPath $manifest -PathType Leaf) {
            $match = [regex]::Match([IO.File]::ReadAllText($manifest), '"installdir"\s*"([^"\r\n]+)"')
            if ($match.Success) { $installDir = $match.Groups[1].Value }
        }
        $candidate = Join-Path (Join-Path $steamapps 'common') $installDir
        if (Test-GameDirectory $candidate) { $candidates += [IO.Path]::GetFullPath($candidate) }
    }
    return $candidates | Select-Object -Unique
}

function Resolve-GameDirectory {
    param([string]$GamePath, [switch]$NonInteractive)
    if ([string]::IsNullOrWhiteSpace($GamePath)) {
        $candidates = @(Find-GameDirectory)
        if ($candidates.Count -eq 1) { $GamePath = $candidates[0] }
        elseif ($NonInteractive) { throw '无法唯一确定游戏位置，请使用 -GamePath 指定包含 Inari.exe 的目录。' }
        else {
            Write-Host '请选择游戏目录中的 Inari.exe（Steam -> 游戏属性 -> 已安装文件 -> 浏览）。'
            Add-Type -AssemblyName System.Windows.Forms
            $dialog = New-Object System.Windows.Forms.OpenFileDialog
            try {
                $dialog.Title = '选择 INARI Playtest 的 Inari.exe'
                $dialog.Filter = 'INARI 游戏程序 (Inari.exe)|Inari.exe'
                $dialog.CheckFileExists = $true
                if ($dialog.ShowDialog() -ne [Windows.Forms.DialogResult]::OK) { throw '已取消选择，未安装或卸载补丁。' }
                $GamePath = $dialog.FileName
            }
            finally { $dialog.Dispose() }
        }
    }
    $resolved = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($GamePath.Trim().Trim('"')))
    if (Test-Path -LiteralPath $resolved -PathType Leaf) { $resolved = Split-Path -Parent $resolved }
    if (!(Test-GameDirectory $resolved)) { throw '所选位置不是 INARI Playtest 游戏目录，请选择包含 Inari.exe 和 Inari_Data 的文件夹。' }
    return $resolved
}

function Get-SHA256 {
    param([string]$Path)
    $algorithm = [Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::OpenRead($Path)
    try { return [BitConverter]::ToString($algorithm.ComputeHash($stream)).Replace('-', '') }
    finally { $stream.Dispose(); $algorithm.Dispose() }
}

function New-ChineseRuntime {
    param([string]$Original, [string]$ChineseModule, [string]$CecilLibrary, [string]$ManagedDirectory, [string]$Destination)
    [void][Reflection.Assembly]::LoadFrom($CecilLibrary)
    $resolver = New-Object Mono.Cecil.DefaultAssemblyResolver
    $resolver.AddSearchDirectory($ManagedDirectory)
    $reader = New-Object Mono.Cecil.ReaderParameters
    $reader.AssemblyResolver = $resolver
    $reader.InMemory = $true
    $game = $null
    $patch = $null
    try {
        $game = [Mono.Cecil.AssemblyDefinition]::ReadAssembly($Original, $reader)
        $patch = [Mono.Cecil.AssemblyDefinition]::ReadAssembly($ChineseModule, $reader)
        $patchType = $patch.MainModule.Types | Where-Object FullName -eq 'InariChinese.Patch'
        $manager = $game.MainModule.Types | Where-Object Name -eq 'GameSettingManager'
        $setLanguage = $manager.Methods | Where-Object Name -eq 'SetLanguage'
        $ensure = $patchType.Methods | Where-Object Name -eq 'Ensure'
        $processor = $setLanguage.Body.GetILProcessor()
        $ensureRef = $game.MainModule.ImportReference([Mono.Cecil.MethodReference]$ensure)
        $processor.InsertBefore($setLanguage.Body.Instructions[0], $processor.Create([Mono.Cecil.Cil.OpCodes]::Call, $ensureRef))
        $systemLanguage = $manager.Methods | Where-Object Name -eq 'GetSystemLanguageCode'
        $systemLanguage.Body = New-Object Mono.Cecil.Cil.MethodBody -ArgumentList $systemLanguage
        $il = $systemLanguage.Body.GetILProcessor()
        $defaultLanguage = $patchType.Methods | Where-Object Name -eq 'DefaultLanguage'
        $defaultRef = $game.MainModule.ImportReference([Mono.Cecil.MethodReference]$defaultLanguage)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Call, $defaultRef)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ret)
        $game.Write($Destination)
    }
    finally {
        if ($patch) { $patch.Dispose() }
        if ($game) { $game.Dispose() }
        $resolver.Dispose()
    }
}
