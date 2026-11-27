# 开发环境自检：构建必需项（Python / JDK / Android SDK / 插件 SDK）+ 可选设备项（adb）。
# 只读，不安装、不修改任何东西。退出码 0 表示可以开始构建。
#
# 用法：.\scripts\check-env.ps1 [-Python "C:\path\python.exe"]
[CmdletBinding()]
param([string]$Python = '')

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new() } catch { }

$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root

# 统一开发环境目录（~/ADHookDev）：存在时自动提供 JAVA_HOME / ANDROID_HOME / PYTHON。
$devEnv = Join-Path $root 'scripts\dev-env.ps1'
if (Test-Path -LiteralPath $devEnv) { . $devEnv }

function Resolve-Python {
    if ($Python) {
        if (Test-Path -LiteralPath $Python) { return $Python }
        throw "指定的 Python 不存在：$Python"
    }
    if ($env:PYTHON -and (Test-Path -LiteralPath $env:PYTHON)) { return $env:PYTHON }
    foreach ($candidate in @(
        (Join-Path $env:LOCALAPPDATA 'Programs\Python\Python311\python.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312\python.exe'))) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    foreach ($name in @('python', 'python3')) {
        $command = Get-Command $name -ErrorAction SilentlyContinue
        if ($command) { return $command.Source }
    }
    throw '找不到 Python 3.11+。安装后重试，或用 -Python <路径> 指定。'
}

$python = Resolve-Python
$env:PYTHONIOENCODING = 'utf-8'
& $python (Join-Path $root 'scripts\check-env.py')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# adb 只用于设备取证/验证，不影响构建。
$adb = $null
foreach ($candidate in @('D:\Tools\adb\adb.exe')) {
    if (Test-Path -LiteralPath $candidate) { $adb = $candidate; break }
}
if (-not $adb) {
    $command = Get-Command adb -ErrorAction SilentlyContinue
    if ($command) { $adb = $command.Source }
}
if ($adb) {
    $version = ((& $adb version 2>&1) | Select-Object -First 1)
    Write-Host ("adb         {0}  ({1})" -f $version, $adb)
    $devices = ((& $adb devices 2>&1) -join "`n")
    $ready = ([regex]::Matches($devices, '(?m)^\S+\s+device\s*$')).Count
    if ($ready -gt 0) {
        Write-Host ("devices     {0} 台已授权：可以取证与验证" -f $ready)
    } else {
        Write-Host 'devices     0 台已授权（只影响取证/验证，不影响构建）'
        Write-Host '            连接手机并开启 USB 调试后运行 adb devices 确认状态为 device'
    }
} else {
    Write-Host 'adb         未找到（只影响设备取证与验证，不影响构建）'
}
