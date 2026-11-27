# 一句话安装 Windows 开发环境：把 JDK + Android SDK（+ Python）全部装进同一个目录。
# 不修改系统 PATH、不需要管理员权限；卸载 = 删除该目录。
#
# 用法：
#   .\scripts\install-env.ps1                 # 装到 %USERPROFILE%\ADHookDev
#   .\scripts\install-env.ps1 -DryRun         # 只打印计划，不下载
#   .\scripts\install-env.ps1 -DevHome D:\ADHookDev
#   .\scripts\install-env.ps1 -SkipPython     # 用系统 Python（需 3.11+）
[CmdletBinding()]
param(
    [string]$DevHome = '',
    [switch]$DryRun,
    [switch]$Force,
    [switch]$SkipJdk,
    [switch]$SkipSdk,
    [switch]$SkipPython,
    [switch]$AcceptAndroidLicenses,
    [string]$JdkUrl = 'https://api.adoptium.net/v3/binary/latest/21/ga/windows/x64/jdk/hotspot/normal/eclipse',
    [string]$CmdlineToolsUrl = 'https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip',
    [string]$PythonUrl = 'https://www.python.org/ftp/python/3.11.9/python-3.11.9-embed-amd64.zip'
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new() } catch { }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'

if (-not $IsWindows -and $PSVersionTable.PSVersion.Major -ge 6) {
    throw 'Windows 安装脚本请在 Windows 上运行；macOS/Linux 用 scripts/install-env.sh。'
}

$devHome = if ($DevHome) {
    $DevHome
} elseif ($env:ADHOOK_DEV_HOME) {
    $env:ADHOOK_DEV_HOME
} else {
    Join-Path $env:USERPROFILE 'ADHookDev'
}
$devHome = [System.IO.Path]::GetFullPath($devHome)
$jdkDir = Join-Path $devHome 'jdk'
$sdkDir = Join-Path $devHome 'android-sdk'
$pythonDir = Join-Path $devHome 'python'
$downloads = Join-Path $devHome 'downloads'

if ($DryRun) {
    Write-Host '开发环境安装计划（-DryRun，不会下载或修改任何东西）：' -ForegroundColor Cyan
    Write-Host "  统一目录 : $devHome"
    Write-Host "  JDK      : $jdkDir"
    Write-Host "  Android  : $sdkDir"
    if (-not $SkipPython) { Write-Host "  Python   : $pythonDir" }
    Write-Host "  下载缓存 : $downloads"
    Write-Host ''
    if (-not $SkipJdk) { Write-Host "  JDK 来源      : $JdkUrl" }
    if (-not $SkipSdk) { Write-Host "  cmdline-tools : $CmdlineToolsUrl"; Write-Host '  SDK 组件      : platforms;android-36, build-tools;36.0.0, platform-tools' }
    if (-not $SkipPython) { Write-Host "  Python 来源   : $PythonUrl" }
    Write-Host ''
    Write-Host '  预计下载约 520 MB（JDK ≈200 MB、cmdline-tools ≈150 MB、SDK 组件 ≈150 MB），安装后约 900 MB；需要联网，且会接受 Android SDK 许可。'
    Write-Host '  去掉 -DryRun 并加 -AcceptAndroidLicenses 即开始安装；卸载只需删除上面的统一目录。'
    exit 0
}

if (-not $SkipSdk -and -not $AcceptAndroidLicenses) {
    throw '安装 Android SDK 会要求接受许可：请加 -AcceptAndroidLicenses 重新运行（只看计划用 -DryRun，不需要该参数）。'
}

$drive = (Get-Item -LiteralPath $devHome -ErrorAction SilentlyContinue)
if (-not $drive) {    $root = [System.IO.Path]::GetPathRoot($devHome)
    $free = (Get-PSDrive -Name $root.Substring(0, 1)).Free
    if ($free -lt [int64]2GB) {
        throw "磁盘剩余空间不足 2 GB（$root 当前剩余 $([math]::Round($free / 1GB, 1)) GB）。"
    }
}

foreach ($directory in @($devHome, $downloads)) {
    New-Item -ItemType Directory -Force -Path $directory | Out-Null
}
Write-Host "[1/5] 统一目录：$devHome" -ForegroundColor Green

function Get-RemoteFile([string]$Url, [string]$Destination) {
    if ((Test-Path -LiteralPath $Destination) -and
        (Get-Item -LiteralPath $Destination).Length -gt 1MB -and -not $Force) {
        Write-Host "      已存在，跳过下载：$([System.IO.Path]::GetFileName($Destination))"
        return
    }
    Write-Host "      下载 $Url"
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        # Windows 10+ 自带 curl：大文件比 Invoke-WebRequest 稳，且失败退出码明确。
        & $curl.Source -fL --retry 3 --proto '=https' --tlsv1.2 --connect-timeout 30 --max-time 1800 -o $Destination $Url
        if ($LASTEXITCODE -ne 0) { throw "下载失败（curl 退出码 $LASTEXITCODE）：$Url" }
    } else {
        Invoke-WebRequest -Uri $Url -OutFile $Destination -UseBasicParsing -MaximumRedirection 5
    }
    if (-not (Test-Path -LiteralPath $Destination) -or (Get-Item $Destination).Length -lt 1MB) {
        throw "下载失败或文件过小：$Destination"
    }
}

# --- JDK -------------------------------------------------------------------------
if ($SkipJdk) {
    Write-Host '[2/5] 跳过 JDK（-SkipJdk）'
} else {
    if (-not (Test-Path -LiteralPath (Join-Path $jdkDir 'bin\java.exe'))) {
        $zip = Join-Path $downloads 'jdk.zip'
        Get-RemoteFile $JdkUrl $zip
        Write-Host '      解压 JDK…'
        $tmp = Join-Path $devHome 'tmp-jdk'
        if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
        Expand-Archive -Path $zip -DestinationPath $tmp -Force
        $found = Get-ChildItem -LiteralPath $tmp -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'bin\java.exe') } | Select-Object -First 1
        if (-not $found) { throw 'JDK 压缩包里没有找到 bin\java.exe' }
        if (Test-Path $jdkDir) { Remove-Item -Recurse -Force $jdkDir }
        Move-Item -LiteralPath $found.FullName -Destination $jdkDir
        Remove-Item -Recurse -Force $tmp
    }
    $javaVersion = ((& (Join-Path $jdkDir 'bin\java.exe') -version 2>&1) -join "`n")
    if ($javaVersion -notmatch 'version "(\d+)') { throw "JDK 无法运行：$jdkDir\bin\java.exe`n$javaVersion" }
    if ([int]$Matches[1] -lt 17) { throw "JDK 版本过低：$($Matches[1])，需要 17+" }
    Write-Host "[2/5] JDK OK：$($Matches[1])  $jdkDir" -ForegroundColor Green
}

# --- Android SDK -----------------------------------------------------------------
if ($SkipSdk) {
    Write-Host '[3/5] 跳过 Android SDK（-SkipSdk）'
} else {
    $sdkmanager = Join-Path $sdkDir 'cmdline-tools\latest\bin\sdkmanager.bat'
    if (-not (Test-Path -LiteralPath $sdkmanager)) {
        $zip = Join-Path $downloads 'commandlinetools.zip'
        Get-RemoteFile $CmdlineToolsUrl $zip
        Write-Host '      解压 cmdline-tools…'
        $tmp = Join-Path $devHome 'tmp-cmdline'
        if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
        Expand-Archive -Path $zip -DestinationPath $tmp -Force
        $found = Get-ChildItem -LiteralPath $tmp -Directory -Recurse |
            Where-Object { Test-Path (Join-Path $_.FullName 'bin\sdkmanager.bat') } | Select-Object -First 1
        if (-not $found) { throw 'cmdline-tools 压缩包里没有找到 bin\sdkmanager.bat' }
        $latest = Join-Path $sdkDir 'cmdline-tools\latest'
        New-Item -ItemType Directory -Force -Path (Split-Path $latest) | Out-Null
        if (Test-Path $latest) { Remove-Item -Recurse -Force $latest }
        Move-Item -LiteralPath $found.FullName -Destination $latest
        Remove-Item -Recurse -Force $tmp
    }

    $env:JAVA_HOME = $jdkDir
    $env:PATH = "$jdkDir\bin;$env:PATH"
    if ($AcceptAndroidLicenses) {
        Write-Host '      接受 Android SDK 许可…'
        $yes = ("y`r`n" * 100)
        $yes | & $sdkmanager --licenses 2>&1 | Out-Null
    }
    Write-Host '      安装 platforms;android-36 / build-tools;36.0.0 / platform-tools…'
    & $sdkmanager 'platforms;android-36' 'build-tools;36.0.0' 'platform-tools'
    if ($LASTEXITCODE -ne 0) {
        throw 'SDK 组件安装失败。若提示许可未接受，加 -AcceptAndroidLicenses 重新运行。'
    }
    $androidJar = Join-Path $sdkDir 'platforms\android-36\android.jar'
    $d8 = Join-Path $sdkDir 'build-tools\36.0.0\d8.bat'
    if (-not (Test-Path $androidJar) -or -not (Test-Path $d8)) {
        throw "SDK 组件不完整：需要 $androidJar 与 $d8"
    }
    Write-Host "[3/5] Android SDK OK：$sdkDir" -ForegroundColor Green
}

# --- Python ----------------------------------------------------------------------
$effectivePython = $null
if ($SkipPython) {
    Write-Host '[4/5] 跳过 Python（-SkipPython）：使用系统 Python（需 3.11+）'
    foreach ($candidate in @('python', 'python3')) {
        $command = Get-Command $candidate -ErrorAction SilentlyContinue
        if ($command) {
            $version = ((& $command.Source -c "import sys;print('%d.%d' % sys.version_info[:2])") -join '').Trim()
            if ($version -match '^(\d+)\.(\d+)$' -and ([int]$Matches[1] -gt 3 -or ([int]$Matches[1] -eq 3 -and [int]$Matches[2] -ge 11))) {
                $effectivePython = $command.Source
                break
            }
        }
    }
    if (-not $effectivePython) { throw '系统 Python 不是 3.11+；去掉 -SkipPython 让脚本装一份到统一目录。' }
} else {
    if (-not (Test-Path -LiteralPath (Join-Path $pythonDir 'python.exe'))) {
        $zip = Join-Path $downloads 'python-embed.zip'
        Get-RemoteFile $PythonUrl $zip
        Write-Host '      解压 Python（嵌入式版，仅标准库）…'
        if (Test-Path $pythonDir) { Remove-Item -Recurse -Force $pythonDir }
        Expand-Archive -Path $zip -DestinationPath $pythonDir -Force
    }
    $effectivePython = Join-Path $pythonDir 'python.exe'
    $test = ((& $effectivePython -c "import json,hashlib,subprocess,zipfile,ssl;print('ok')" 2>&1) -join '')
    if ($test -notmatch 'ok') {
        throw "统一目录里的 Python 不可用：$effectivePython`n$test`n去掉 -SkipPython 重新运行，或手动安装 Python 3.11+ 后用 -SkipPython。"
    }
    Write-Host "[4/5] Python OK：$effectivePython" -ForegroundColor Green
}

# --- 环境文件 + 自检 ---------------------------------------------------------------
$envPs1 = Join-Path $devHome 'env.ps1'
$envCmd = Join-Path $devHome 'env.cmd'
$envTemplate = @'
# ADHook 开发环境（由 install-env.ps1 生成）：在 PowerShell 里执行 . .\env.ps1 激活。
$env:ADHOOK_DEV_HOME = '__HOME__'
$env:JAVA_HOME = '__JDK__'
$env:ANDROID_HOME = '__SDK__'
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:PYTHON = '__PYTHON__'
$env:PATH = "$env:JAVA_HOME\bin;$env:ANDROID_HOME\platform-tools;$env:ANDROID_HOME\cmdline-tools\latest\bin;$env:PATH"
'@
$envPs1Content = $envTemplate.Replace('__HOME__', $devHome).Replace('__JDK__', $jdkDir).
    Replace('__SDK__', $sdkDir).Replace('__PYTHON__', $effectivePython)
Set-Content -LiteralPath $envPs1 -Value $envPs1Content -Encoding UTF8

$cmdTemplate = @'
@echo off
set ADHOOK_DEV_HOME=__HOME__
set JAVA_HOME=__JDK__
set ANDROID_HOME=__SDK__
set ANDROID_SDK_ROOT=%ANDROID_HOME%
set PYTHON=__PYTHON__
set PATH=%JAVA_HOME%\bin;%ANDROID_HOME%\platform-tools;%ANDROID_HOME%\cmdline-tools\latest\bin;%PATH%
'@
$cmdContent = $cmdTemplate.Replace('__HOME__', $devHome).Replace('__JDK__', $jdkDir).
    Replace('__SDK__', $sdkDir).Replace('__PYTHON__', $effectivePython)
Set-Content -LiteralPath $envCmd -Value $cmdContent -Encoding ASCII

Write-Host '[5/5] 验证统一目录（运行仓库自检）…' -ForegroundColor Green
$env:ADHOOK_DEV_HOME = $devHome
$env:JAVA_HOME = $jdkDir
$env:ANDROID_HOME = $sdkDir
$env:ANDROID_SDK_ROOT = $sdkDir
$env:PYTHON = $effectivePython
$checkEnv = Join-Path (Split-Path $PSScriptRoot) 'scripts\check-env.py'
if (Test-Path -LiteralPath $checkEnv) {
    & $effectivePython $checkEnv
    if ($LASTEXITCODE -ne 0) { throw '环境自检失败：请查看上面的 FAIL 项。' }
}

Write-Host ''
Write-Host '安装完成。' -ForegroundColor Green
Write-Host "  统一目录：$devHome"
Write-Host '  之后每次使用（新开的终端）：'
Write-Host "    . `"$devHome\env.ps1`"      # PowerShell"
Write-Host "    $devHome\env.cmd             # cmd"
Write-Host '  或直接运行仓库脚本：build / check-env / collect 会自动发现该目录。'
Write-Host "  卸载：删除 $devHome 即可，不影响系统其他部分。"
