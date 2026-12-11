function Test-GameDirectory {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    try {
        return [IO.File]::Exists([IO.Path]::Combine($Path, 'Inari.exe')) -and
            [IO.File]::Exists([IO.Path]::Combine($Path, 'Inari_Data\Managed\Inari.Runtime.dll'))
    }
    catch {
        return $false
    }
}

function Add-NormalizedPath {
    param(
        [System.Collections.Generic.HashSet[string]]$Set,
        [System.Collections.Generic.List[string]]$List,
        [string]$Path
    )
    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    try {
        $normalized = [IO.Path]::GetFullPath($Path.Trim().Trim('"'))
        if ($normalized.Length -gt 3) { $normalized = $normalized.TrimEnd('\', '/') }
        if ($Set.Add($normalized)) { [void]$List.Add($normalized) }
    }
    catch { }
}

function Get-SteamRoots {
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $roots = New-Object 'System.Collections.Generic.List[string]'
    foreach ($key in @('HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam')) {
        $item = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
        if ($item) {
            foreach ($property in @('SteamPath', 'InstallPath')) {
                if ($item.$property) { Add-NormalizedPath -Set $seen -List $roots -Path ([string]$item.$property) }
            }
        }
    }
    foreach ($parent in @(${env:ProgramFiles(x86)}, $env:ProgramFiles)) {
        if (![string]::IsNullOrWhiteSpace($parent)) {
            Add-NormalizedPath -Set $seen -List $roots -Path ([IO.Path]::Combine($parent, 'Steam'))
        }
    }
    return @($roots)
}

function Find-GameDirectory {
    param([string[]]$SteamRoots = @())
    if (!$SteamRoots.Count) { $SteamRoots = @(Get-SteamRoots) }
    $libSeen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $libraries = New-Object 'System.Collections.Generic.List[string]'
    foreach ($root in $SteamRoots) {
        Add-NormalizedPath -Set $libSeen -List $libraries -Path $root
        try {
            $vdf = [IO.Path]::Combine($root, 'steamapps\libraryfolders.vdf')
            if (![IO.File]::Exists($vdf)) { continue }
            $vdfText = [IO.File]::ReadAllText($vdf, [Text.Encoding]::UTF8)
            foreach ($match in [regex]::Matches($vdfText, '"path"\s*"((?:\\.|[^"\\])*)"')) {
                Add-NormalizedPath -Set $libSeen -List $libraries -Path ($match.Groups[1].Value.Replace('\\', '\'))
            }
        }
        catch { continue }
    }
    $candSeen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $candidates = New-Object 'System.Collections.Generic.List[string]'
    foreach ($library in $libraries) {
        try {
            $steamapps = [IO.Path]::Combine($library, 'steamapps')
            $installDir = 'INARI Playtest'
            $manifest = [IO.Path]::Combine($steamapps, 'appmanifest_5573140.acf')
            if ([IO.File]::Exists($manifest)) {
                $match = [regex]::Match([IO.File]::ReadAllText($manifest, [Text.Encoding]::UTF8), '"installdir"\s*"([^"\r\n]+)"')
                if ($match.Success) { $installDir = $match.Groups[1].Value }
            }
            $candidate = [IO.Path]::Combine([IO.Path]::Combine($steamapps, 'common'), $installDir)
            if (Test-GameDirectory $candidate) { Add-NormalizedPath -Set $candSeen -List $candidates -Path $candidate }
        }
        catch { continue }
    }
    return @($candidates)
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
            Add-Type -AssemblyName System.Drawing
            $owner = New-Object System.Windows.Forms.Form
            $dialog = New-Object System.Windows.Forms.OpenFileDialog
            try {
                $owner.TopMost = $true
                $owner.ShowInTaskbar = $false
                $owner.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
                $owner.Location = New-Object System.Drawing.Point(-32000, -32000)
                $owner.Size = New-Object System.Drawing.Size(1, 1)
                $dialog.Title = '选择 INARI Playtest 的 Inari.exe'
                $dialog.Filter = 'INARI 游戏程序 (Inari.exe)|Inari.exe'
                $dialog.CheckFileExists = $true
                if ($dialog.ShowDialog($owner) -ne [Windows.Forms.DialogResult]::OK) { throw '已取消选择，未安装或卸载补丁。' }
                $GamePath = $dialog.FileName
            }
            finally {
                $dialog.Dispose()
                $owner.Dispose()
            }
        }
    }
    $resolved = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($GamePath.Trim().Trim('"')))
    if ([IO.File]::Exists($resolved)) { $resolved = [IO.Path]::GetDirectoryName($resolved) }
    if (!(Test-GameDirectory $resolved)) { throw '所选位置不是 INARI Playtest 游戏目录，请选择包含 Inari.exe 和 Inari_Data 的文件夹。' }
    return $resolved
}

function Copy-CleanFile {
    param([string]$Source, [string]$Destination)
    if ([IO.File]::Exists($Destination)) {
        $attrs = [IO.File]::GetAttributes($Destination)
        if ($attrs -band [IO.FileAttributes]::ReadOnly) {
            [IO.File]::SetAttributes($Destination, ($attrs -band (-bnot [IO.FileAttributes]::ReadOnly)))
        }
    }
    [IO.File]::WriteAllBytes($Destination, [IO.File]::ReadAllBytes($Source))
}

function Get-SHA256 {
    param([string]$Path)
    $algorithm = [Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::OpenRead($Path)
    try { return [BitConverter]::ToString($algorithm.ComputeHash($stream)).Replace('-', '') }
    finally { $stream.Dispose(); $algorithm.Dispose() }
}

function Test-UnchangedLanguageResources {
    param([string]$GameDirectory, $Resources)
    if (!$Resources -or !$Resources.files) { return $false }
    $directory = Join-Path $GameDirectory $Resources.directory
    if (![IO.Directory]::Exists($directory)) { return $false }
    $expected = @($Resources.files.PSObject.Properties)
    $actual = @([IO.Directory]::GetFiles($directory, 'localization-*.bundle'))
    if (!$expected.Count -or $actual.Count -ne $expected.Count) { return $false }
    foreach ($entry in $expected) {
        $file = Join-Path $directory $entry.Name
        if (![IO.File]::Exists($file) -or (Get-SHA256 $file) -ne $entry.Value) { return $false }
    }
    return $true
}

function Get-GameBuildLabel {
    param([string]$GameDirectory)
    $steamapps = [IO.Directory]::GetParent([IO.Directory]::GetParent($GameDirectory).FullName).FullName
    $manifest = Join-Path $steamapps 'appmanifest_5573140.acf'
    if ([IO.File]::Exists($manifest)) {
        $match = [regex]::Match([IO.File]::ReadAllText($manifest), '"buildid"\s+"(\d+)"')
        if ($match.Success) { return $match.Groups[1].Value }
    }
    return '自动适配'
}

function New-ChineseRuntime {
    param([string]$Original, [string]$ChineseModule, [string]$CecilLibrary, [string]$ManagedDirectory, [string]$Destination)
    if (!([AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'Mono.Cecil' })) {
        [void][Reflection.Assembly]::Load([IO.File]::ReadAllBytes($CecilLibrary))
    }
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
        if (@($game.MainModule.AssemblyReferences | Where-Object Name -eq 'InariChinese').Count) {
            throw '检测到已有中文补丁，但没有可验证的匹配原版备份。请先通过 Steam 验证游戏文件。'
        }
        $managers = @($game.MainModule.Types | Where-Object FullName -eq 'GameSettingManager')
        if ($managers.Count -ne 1) { throw '游戏语言入口结构已变化，未修改游戏文件，请等待新版补丁。' }
        $manager = $managers[0]
        $setMethods = @($manager.Methods | Where-Object {
            $_.Name -eq 'SetLanguage' -and $_.ReturnType.FullName -eq 'System.Void' -and
            $_.Parameters.Count -eq 1 -and $_.Parameters[0].ParameterType.FullName -eq 'System.String' -and $_.HasBody
        })
        $systemMethods = @($manager.Methods | Where-Object {
            $_.Name -eq 'GetSystemLanguageCode' -and $_.ReturnType.FullName -eq 'System.String' -and
            $_.Parameters.Count -eq 0 -and $_.HasBody
        })
        if ($setMethods.Count -ne 1 -or $systemMethods.Count -ne 1 -or !$setMethods[0].Body.Instructions.Count) {
            throw '游戏语言入口结构已变化，未修改游戏文件，请等待新版补丁。'
        }
        $setLanguage = $setMethods[0]
        $ensure = $patchType.Methods | Where-Object Name -eq 'Ensure'
        $processor = $setLanguage.Body.GetILProcessor()
        $ensureRef = $game.MainModule.ImportReference([Mono.Cecil.MethodReference]$ensure)
        $processor.InsertBefore($setLanguage.Body.Instructions[0], $processor.Create([Mono.Cecil.Cil.OpCodes]::Call, $ensureRef))
        $systemLanguage = $systemMethods[0]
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
