#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string]$Archives,
    [ValidatePattern('^(touristappid|wx[0-9a-fA-F]{16})$')] [string]$AppId = 'touristappid',
    [ValidatePattern('^[a-z0-9-]+$')] [string]$CloudEnv,
    [string]$Output = "$PSScriptRoot\..\..\build\wechat",
    [switch]$NoZip
)
$ErrorActionPreference = 'Stop'
if ($CloudEnv -and $AppId -eq 'touristappid') { throw 'Ranking builds need a registered -AppId' }
$project = (Resolve-Path "$PSScriptRoot\..\..").Path
$Archives = (Resolve-Path -LiteralPath $Archives).Path
$Output = [IO.Path]::GetFullPath($Output)
if (Test-Path -LiteralPath $Output) { throw "Output exists. Choose a new -Output to keep existing IDE settings: $Output" }
$work = Join-Path ([IO.Path]::GetTempPath()) ("SpaceRoge-wx-" + [guid]::NewGuid().ToString('N'))
$source = "$work\source"
$plugin = "$source\addons\godot_mini_game"
$template = "$Archives\godot_minigame_template_4.7.2-stable_emsdk-4.0.3_2d-full_release_abi-1_r2.zip"
$raw = "$work\export"
$bundle = "$work\wechat"
New-Item -ItemType Directory -Path $source,"$source\art","$source\tests",$bundle | Out-Null
Write-Host "Isolated 4.7.2 build in $work"
[IO.Compression.ZipFile]::ExtractToDirectory("$Archives\Godot_v4.7.2-stable_win64.exe.zip", $work)
[IO.Compression.ZipFile]::ExtractToDirectory("$Archives\godot_mini_game_v0.3.4.zip", $source)
$godot = "$work\Godot_v4.7.2-stable_win64_console.exe"
if (!(Test-Path -LiteralPath $template)) { throw "Missing $template" }

# Never open the 4.8 project or its import cache with the older editor.
foreach ($folder in 'game','input','ui','planet','sfx') {
    Copy-Item -LiteralPath "$project\$folder" -Destination $source -Recurse
}
Get-ChildItem "$project\art" -File | Copy-Item -Destination "$source\art"
Copy-Item -Path "$project\*.tscn","$project\icon.svg*" -Destination $source
Copy-Item "$PSScriptRoot\export.gd" "$source\tests\wx_export.gd"
$config = Get-Content "$project\project.godot" -Raw
$config.Replace('"4.8"', '"4.7"') | Set-Content "$source\project.godot" -Encoding utf8NoBOM
$presets = Get-Content "$project\export_presets.cfg" -Raw
$presets = $presets.Replace('custom_features="portrait"', 'custom_features="portrait,wechat"')
if ($CloudEnv) {
    $presets = $presets.Replace('"portrait,wechat"', '"portrait,wechat,wechat_rank"')
    # Debug actions must not mint leaderboard scores. Keep the editor scene unchanged.
    $scene = Get-Content "$source\SpaceRoge.tscn" -Raw
    $scene.Replace('show_test_buttons = true','show_test_buttons = false') |
        Set-Content "$source\SpaceRoge.tscn" -Encoding utf8NoBOM
}
$presets.Replace('exclude_filter="','exclude_filter="addons/*,') | Set-Content "$source\export_presets.cfg" -Encoding utf8NoBOM
& $godot --headless --path $source --import *> "$work\import.log"
if ($LASTEXITCODE -or (Select-String 'ERROR:' "$work\import.log" -Quiet)) { throw "Import failed, see $work\import.log" }
& $godot --headless --path $source --script res://tests/wx_export.gd -- $template $AppId $raw *> "$work\export.log"
if ($LASTEXITCODE -or (Select-String 'ERROR:' "$work\export.log" -Quiet)) { throw "Export failed, see $work\export.log" }

# Only ship public runtime files. Keep both subpackages ordinary and install
# both before the engine starts. This preserves the adapter's local WASM path.
Copy-Item -Path "$raw\*.js","$raw\game.json","$raw\js","$raw\audio","$raw\subpacks" -Destination $bundle -Recurse
New-Item -ItemType Directory "$bundle\images" | Out-Null
Copy-Item -LiteralPath "$raw\images\logo.png","$PSScriptRoot\stardust.jpg","$PSScriptRoot\p_8.png" -Destination "$bundle\images"
Copy-Item -LiteralPath "$PSScriptRoot\loading_screen.js" -Destination "$bundle\js"
New-Item -ItemType Directory "$bundle\engine" | Out-Null
Copy-Item -Path "$raw\engine\game.js","$raw\engine\godot.wasm.br" -Destination "$bundle\engine"
Copy-Item -LiteralPath "$raw\engine\godot.zip" -Destination "$bundle\subpacks"
$settings = Get-Content "$raw\project.config.json" -Raw | ConvertFrom-Json
$settings.description = '星辰守卫者 · 竖屏版'
$settings.projectname = 'SpaceRoge-WeChat'
$settings.setting.urlCheck = $true
if ($CloudEnv) {
    $settings.projectname = 'SpaceRoge-Ranking'
    $settings | Add-Member -Force -NotePropertyMembers @{
        miniprogramRoot = 'minigame/'
        cloudfunctionRoot = 'cloudfunctions/'
    }
    $game = Get-Content "$bundle\game.json" -Raw | ConvertFrom-Json
    $game | Add-Member -Force -NotePropertyName openDataContext -NotePropertyValue 'openDataContext'
    $game | ConvertTo-Json -Depth 10 | Set-Content "$bundle\game.json" -Encoding utf8NoBOM
    Copy-Item -LiteralPath "$PSScriptRoot\openDataContext" -Destination $bundle -Recurse
    Copy-Item -LiteralPath "$PSScriptRoot\ranking.js" -Destination "$bundle\js"
}
$settings | ConvertTo-Json -Depth 12 | Set-Content "$bundle\project.config.json" -Encoding utf8NoBOM

$loader = Get-Content "$bundle\js\loader.js" -Raw
$method = @'
  async loadSubpackages() {
    const install = name => new Promise((resolve, reject) => {
      _api.loadSubpackage({ name, success: resolve, fail: reject });
    });
    await Promise.all([install("engine"), install("subpacks")]);
    this._step();
  }
'@
$loader = $loader -replace '(?s)  async loadSubpackages\(\) \{.*?\r?\n  \}', $method
$loader = $loader.Replace('"engine/godot.zip"', '"subpacks/godot.zip"')
# Extend the template's image lifecycle; keep its DPR and WebGL ownership intact.
$loader = $loader -replace '(?s)const LoaderConfig = \{.*?\n\};', @'
const LoaderConfig = {
  logo: "images/logo.png",
  background: "images/stardust.jpg",
  rating: "images/p_8.png",
};
'@
$loader = $loader.Replace('import "./libs/godot";', @'
import "./libs/godot";
import { drawLoadingScreen } from "./loading_screen";
'@)
$loader = $loader.Replace('    this.logoImage.src = this.config.logo;', @'
    this.logoImage.src = this.config.logo;
    this.ratingImage = _api.createImage();
    this.ratingImage.src = this.config.rating;
'@)
$loader = $loader.Replace('!this.logoImage.complete;', '!this.logoImage.complete || !this.ratingImage.complete;')
$loader = $loader.Replace('            waitForImage(this.logoImage),', @'
            waitForImage(this.logoImage),
            waitForImage(this.ratingImage),
'@)
$loader = $loader.Replace('    this.logoImage = null;', @'
    this.logoImage = null;
    this.ratingImage = null;
'@)
$loader = $loader -replace '(?s)    const ctx = this\.loadingCtx;.*?    this\._blit\(\);', @'
    const size = this._syncLoadingSurfaceSize();
    drawLoadingScreen(this.loadingCtx, size, PlatformRuntime.getSystemInfo(), this);
    this._blit();
'@
foreach ($required in 'install("subpacks")','"subpacks/godot.zip"','"images/stardust.jpg"','from "./loading_screen"',
                       'this.ratingImage.src','!this.ratingImage.complete','waitForImage(this.ratingImage)',
                       'this.ratingImage = null','drawLoadingScreen(this.loadingCtx') {
    if (!$loader.Contains($required)) { throw "Loader template changed, missing $required" }
}
if ($CloudEnv) {
    $loader = 'import { createRankBridge } from "./ranking";' + [Environment]::NewLine + $loader
    $loader = $loader.Replace('const godotSdk = new GodotSDK();',
        "const spaceRanks = createRankBridge(_api, '$CloudEnv');" + [Environment]::NewLine + 'const godotSdk = new GodotSDK();')
    $loader = $loader.Replace('_safeSet(target, "godotSdk", godotSdk);',
        '_safeSet(target, "godotSdk", godotSdk); _safeSet(target, "spaceRanks", spaceRanks);')
    if (!$loader.Contains('const spaceRanks =') -or !$loader.Contains('"spaceRanks", spaceRanks')) {
        throw 'Cannot register leaderboard bridge in this template'
    }
}
$loader | Set-Content "$bundle\js\loader.js" -Encoding utf8NoBOM
$pack = [IO.Compression.ZipFile]::OpenRead("$bundle\subpacks\godot.zip")
try {
    if (!$pack.GetEntry('project.binary') -or $pack.Entries.FullName -match '^(addons|tests|previews|art/source)/') { throw 'Unexpected resource archive' }
} finally { $pack.Dispose() }

# Keep the distribution notices with the engine in an allowed text resource.
$notice = Get-Content -Raw -LiteralPath "$plugin\LICENSE","$plugin\THIRD_PARTY_NOTICES.md"
$zip = [IO.Compression.ZipFile]::OpenRead($template)
try {
    $reader = [IO.StreamReader]::new($zip.GetEntry("GODOT_COPYRIGHT.txt").Open())
    $notice += $reader.ReadToEnd()
    $reader.Dispose()
} finally { $zip.Dispose() }
$notice | Set-Content "$bundle\engine\LICENSE.txt" -Encoding utf8NoBOM

function Get-PackageBytes([string]$path) {
    return (Get-ChildItem -LiteralPath $path -File -Recurse | Measure-Object Length -Sum).Sum
}
$total = Get-PackageBytes $bundle
$engine = Get-PackageBytes "$bundle\engine"
$assets = Get-PackageBytes "$bundle\subpacks"
$main = $total - $engine - $assets
if ($main -gt 4MB -or $total -gt 30MB) { throw "WeChat package budget exceeded" }
Write-Host "Bytes: main=$main engine=$engine resources=$assets total=$total"
if ($CloudEnv) {
    # The game upload root and private server sources are siblings in the IDE.
    $workspace = "$work\rank-project"
    New-Item -ItemType Directory -Path "$workspace\minigame","$workspace\cloudfunctions\spaceRank" | Out-Null
    Copy-Item -LiteralPath "$bundle\project.config.json" -Destination $workspace
    Get-ChildItem -LiteralPath $bundle | Where-Object Name -ne 'project.config.json' |
        Copy-Item -Destination "$workspace\minigame" -Recurse
    Copy-Item -LiteralPath "$PSScriptRoot\RANKING.md" -Destination $workspace
    foreach ($name in 'index.js','ranking.js','package.json') {
        Copy-Item -LiteralPath "$PSScriptRoot\cloudfunctions\spaceRank\$name" -Destination "$workspace\cloudfunctions\spaceRank"
    }
    $bundle = $workspace
}
$parent = Split-Path -Parent $Output
New-Item -ItemType Directory -Force -Path $parent | Out-Null
if ($parent -eq "$project\build" -and !(Test-Path "$parent\.gdignore")) {
    New-Item -ItemType File -Path "$parent\.gdignore" | Out-Null
}
if (!$NoZip) {
    if (Test-Path -LiteralPath "$Output.zip") { throw "Archive already exists: $Output.zip" }
    [IO.Compression.ZipFile]::CreateFromDirectory($bundle, "$Output.zip")
}
Copy-Item -LiteralPath $bundle -Destination $Output -Recurse
Write-Host "Import $Output in WeChat DevTools"
$work = (Resolve-Path -LiteralPath $work).Path
if ((Split-Path -Leaf $work) -match '^SpaceRoge-wx-[a-f0-9]{32}$' -and (Split-Path -Parent $work) -eq [IO.Path]::GetTempPath().TrimEnd('\') -and (Test-Path "$work\export.log")) {
    Remove-Item -LiteralPath $work -Force -Recurse
}
