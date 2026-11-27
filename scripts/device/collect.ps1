# 只读取证：把诊断一个宿主所需的现场信息收集到 build/evidence/ 下。
# 不会点击、不会强退应用、不会修改任何设置。
#
# 用法：
#   .\scripts\device\collect.ps1 -Package com.example.app
#   .\scripts\device\collect.ps1 -Package com.example.app -Serial <serial> -Adb "C:\path\adb.exe"
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)][string]$Package,
    [string]$Adb = '',
    [string]$Serial = '',
    [string]$OutRoot = ''
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new() } catch { }

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

# 统一开发环境目录：存在时把 platform-tools 加进 PATH，adb 直接可用。
$devEnv = Join-Path $repoRoot 'scripts\dev-env.ps1'
if (Test-Path -LiteralPath $devEnv) { . $devEnv }

function Resolve-Adb {
    if ($Adb) {
        if (Test-Path -LiteralPath $Adb) { return $Adb }
        throw "指定的 adb 不存在：$Adb"
    }
    foreach ($candidate in @('D:\Tools\adb\adb.exe')) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    $command = Get-Command adb -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    throw '找不到 adb：用 -Adb <路径> 指定，或把 adb 加入 PATH。'
}

$adbPath = Resolve-Adb
$adbPrefix = @()
if ($Serial) { $adbPrefix = @('-s', $Serial) }

function Invoke-Adb([string[]]$Arguments) {
    $output = & $adbPath @adbPrefix @Arguments 2>&1
    return (($output | Out-String).TrimEnd())
}

$devices = Invoke-Adb @('devices')
if ($devices -notmatch '(?m)^\S+\s+device\s*$') {
    throw "没有已授权的设备。先运行 adb devices，确认状态是 device（unauthorized / offline 都不行）。`n当前输出：`n$devices"
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$safePackage = $Package -replace '[^A-Za-z0-9._-]', '_'
$out = if ($OutRoot) { Join-Path $OutRoot "$stamp-$safePackage" } else { Join-Path $repoRoot "build\evidence\$stamp-$safePackage" }
New-Item -ItemType Directory -Force -Path $out | Out-Null

$meta = New-Object System.Collections.Generic.List[string]
function Add-Section([string]$Title, [string]$Body) {
    $meta.Add("## $Title")
    $meta.Add([string]$Body)
    $meta.Add('')
}

Add-Section '设备列表' $devices
Add-Section '机型与系统' ((@(
    (Invoke-Adb @('shell', 'getprop', 'ro.product.model')),
    (Invoke-Adb @('shell', 'getprop', 'ro.product.manufacturer')),
    (Invoke-Adb @('shell', 'getprop', 'ro.build.version.release')),
    (Invoke-Adb @('shell', 'getprop', 'ro.build.version.sdk'))
)) -join "`n")

$installed = Invoke-Adb @('shell', 'pm', 'path', $Package)
Add-Section "包信息 $Package" (@(
    $installed,
    (Invoke-Adb @('shell', "dumpsys package $Package | grep -E 'versionName|versionCode|codePath'")),
    (Invoke-Adb @('shell', "ps -A | grep $Package"))
) -join "`n")

Add-Section '当前前台' (@(
    (Invoke-Adb @('shell', "dumpsys window | grep -E 'mCurrentFocus|mFocusedApp'")),
    (Invoke-Adb @('shell', "dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity'"))
) -join "`n")

# 界面树：Compose/自绘界面可能为空或缺少目标节点，属于已知限制。
$uiNote = ''
try {
    $uiNote = Invoke-Adb @('shell', 'uiautomator', 'dump', '/sdcard/adhook-ui.xml')
    Invoke-Adb @('pull', '/sdcard/adhook-ui.xml', (Join-Path $out 'ui.xml')) | Out-Null
    Invoke-Adb @('shell', 'rm', '-f', '/sdcard/adhook-ui.xml') | Out-Null
} catch {
    $uiNote = "uiautomator dump 失败：$($_.Exception.Message)"
}
Add-Section 'UI dump' $uiNote

$shotNote = ''
try {
    $shotNote = Invoke-Adb @('shell', 'screencap', '-p', '/sdcard/adhook-shot.png')
    Invoke-Adb @('pull', '/sdcard/adhook-shot.png', (Join-Path $out 'screenshot.png')) | Out-Null
    Invoke-Adb @('shell', 'rm', '-f', '/sdcard/adhook-shot.png') | Out-Null
} catch {
    $shotNote = "截图失败：$($_.Exception.Message)"
}
Add-Section '截图' $shotNote

$logcat = Invoke-Adb @('logcat', '-d', '-t', '500')
Set-Content -LiteralPath (Join-Path $out 'logcat.txt') -Value $logcat -Encoding UTF8
$filtered = ($logcat -split "`n" | Where-Object { $_ -match 'PluginBootstrap|FeatureGuard|adhook|PluginRuntimeTable' }) -join "`n"
Set-Content -LiteralPath (Join-Path $out 'logcat-adhook.txt') -Value $filtered -Encoding UTF8

if (-not $installed -or $installed -match '^\s*$') {
    Add-Section '注意' "pm path 没找到 $Package：包名可能写错，或该应用没有安装在这台设备上。"
}

Set-Content -LiteralPath (Join-Path $out 'meta.txt') -Value ($meta -join "`n") -Encoding UTF8

Write-Host ''
Write-Host "证据目录：$out" -ForegroundColor Cyan
Write-Host '  meta.txt            机型/版本/进程/前台 Activity'
Write-Host '  ui.xml              uiautomator 界面树（搜 text 与 resource-id）'
Write-Host '  screenshot.png      当前界面'
Write-Host '  logcat.txt          最近 500 行日志'
Write-Host '  logcat-adhook.txt   只含 PluginBootstrap / FeatureGuard 等关键行'
Write-Host ''
Write-Host '下一步：在 ui.xml 里搜目标文案（例如 Select-String -Path ui.xml -Pattern "视频"），' -ForegroundColor Cyan
Write-Host '找到节点的 resource-id 与父链后再写匹配逻辑；找不到就停下来问人。'
