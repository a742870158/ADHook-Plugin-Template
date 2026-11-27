# 统一开发环境目录的自动发现（被 build / check-env / collect 脚本 dot-source）。
#
# 规则：所有工具默认装在同一个目录，不往系统 PATH 里塞东西。
#   1. 显式 $env:ADHOOK_DEV_HOME
#   2. 用户目录下的 ADHookDev（Windows: %USERPROFILE%\ADHookDev，macOS/Linux: ~/ADHookDev）
#
# 只在变量缺失时填充，不覆盖用户已有的 JAVA_HOME / ANDROID_HOME。

$adhookDevHome = if ($env:ADHOOK_DEV_HOME) {
    $env:ADHOOK_DEV_HOME
} elseif ($env:USERPROFILE) {
    Join-Path $env:USERPROFILE 'ADHookDev'
} else {
    ''
}

if ($adhookDevHome -and (Test-Path -LiteralPath $adhookDevHome)) {
    $devJdk = Join-Path $adhookDevHome 'jdk'
    if (-not $env:JAVA_HOME -and (Test-Path -LiteralPath (Join-Path $devJdk 'bin\java.exe'))) {
        $env:JAVA_HOME = $devJdk
    }
    $devSdk = Join-Path $adhookDevHome 'android-sdk'
    if (-not $env:ANDROID_HOME -and (Test-Path -LiteralPath $devSdk)) {
        $env:ANDROID_HOME = $devSdk
    }
    if (-not $env:ANDROID_SDK_ROOT -and $env:ANDROID_HOME) {
        $env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
    }
    if (-not $env:PYTHON) {
        $devPython = Join-Path $adhookDevHome 'python\python.exe'
        if (Test-Path -LiteralPath $devPython) { $env:PYTHON = $devPython }
    }
    $platformTools = Join-Path $devSdk 'platform-tools'
    if ((Test-Path -LiteralPath $platformTools) -and ($env:PATH -notlike "*$platformTools*")) {
        $env:PATH = "$platformTools;$env:PATH"
    }
    $devJdkBin = Join-Path $devJdk 'bin'
    if ($env:JAVA_HOME -eq $devJdk -and ($env:PATH -notlike "*$devJdkBin*")) {
        $env:PATH = "$devJdkBin;$env:PATH"
    }
}
