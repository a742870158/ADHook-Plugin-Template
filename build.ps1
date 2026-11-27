# ADHook 一仓多包构建入口：共用 sdk/ 与 tools/，按插件目录独立编译/签名/验签。
#
# 用法：
#   .\build.ps1                     构建并签名全部插件
#   .\build.ps1 -List               列出仓库里的插件
#   .\build.ps1 -Plugin demo        只构建 plugins/demo
#   .\build.ps1 -Plugin demo,demo-two
#   .\build.ps1 -NoSign             只编译不签名（临时密钥生成清单，产物不能发布）
#   .\build.ps1 -FeatureClasspath <jar>   getFeatures() 需要底座实现类时追加运行期 classpath
[CmdletBinding()]
param(
    [string[]]$Plugin = @(),
    [switch]$List,
    [switch]$NoSign,
    [string]$Python = '',
    [string]$FeatureClasspath = ''
)

$ErrorActionPreference = 'Stop'
try {
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
} catch { }

$root = $PSScriptRoot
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
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\Python\Python311\python.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312\python.exe')
    )
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    foreach ($name in @('python', 'python3')) {
        $command = Get-Command $name -ErrorAction SilentlyContinue
        if ($command) { return $command.Source }
    }
    throw '找不到 Python 3.11+。安装后重试，或用 -Python <路径> 指定。'
}

$python = Resolve-Python
$tool = Join-Path $root 'tools\plugin_package.py'
$checker = Join-Path $root 'scripts\check-plugins.py'
foreach ($required in @($tool, $checker)) {
    if (-not (Test-Path -LiteralPath $required)) { throw "缺少文件：$required" }
}

$pluginRoot = Join-Path $root 'plugins'
$allPlugins = @(Get-ChildItem -LiteralPath $pluginRoot -Directory |
    Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'plugin.properties') } |
    Sort-Object Name)
if ($allPlugins.Count -eq 0) { throw 'plugins/ 下没有插件（每个插件目录需要 plugin.properties）' }

function Read-Property([string]$file, [string]$key) {
    $pattern = '^\s*' + [regex]::Escape($key) + '\s*=(.*)$'
    foreach ($line in Get-Content -LiteralPath $file -Encoding UTF8) {
        $match = [regex]::Match($line, $pattern)
        if ($match.Success) { return $match.Groups[1].Value.Trim() }
    }
    return ''
}

if ($List) {
    Write-Host 'plugins/ 下的插件：' -ForegroundColor Cyan
    foreach ($item in $allPlugins) {
        $properties = Join-Path $item.FullName 'plugin.properties'
        $id = Read-Property $properties 'id'
        $version = Read-Property $properties 'version'
        $versionCode = Read-Property $properties 'versionCode'
        $targets = Read-Property $properties 'targets'
        Write-Host ("  {0,-14} id={1}  version={2} ({3})  targets={4}" -f $item.Name, $id, $version, $versionCode, $targets)
    }
    exit 0
}

$selected = @()
if ($Plugin.Count -gt 0) {
    foreach ($name in $Plugin) {
        $directory = Join-Path $pluginRoot $name
        if (-not (Test-Path -LiteralPath (Join-Path $directory 'plugin.properties'))) {
            throw "没有这个插件：plugins/$name（用 -List 查看可用名称）"
        }
        $selected += Get-Item -LiteralPath $directory
    }
} else {
    $selected = $allPlugins
}

# --- 1. SDK 完整性 ---------------------------------------------------------------
$sdkInfo = Get-Content -LiteralPath (Join-Path $root 'sdk\sdk.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$sdkJar = Join-Path $root ('sdk\' + $sdkInfo.artifact)
if (-not (Test-Path -LiteralPath $sdkJar)) { throw "缺少插件 SDK：$sdkJar（见 sdk/README.md）" }
$actualSize = (Get-Item -LiteralPath $sdkJar).Length
$actualHash = (Get-FileHash -LiteralPath $sdkJar -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actualSize -ne [int64]$sdkInfo.size -or $actualHash -ne $sdkInfo.sha256) {
    throw "插件 SDK 校验失败：期望 abi=$($sdkInfo.abi) size=$($sdkInfo.size) sha256=$($sdkInfo.sha256)，实际 size=$actualSize sha256=$actualHash。"
}
Write-Host "[1/4] SDK OK  abi=$($sdkInfo.abi)  $actualHash" -ForegroundColor Green

# --- 2. 清单预检（id/宿主包唯一、入口类存在） --------------------------------------
Write-Host '[2/4] 预检 plugins/*/plugin.properties …'
& $python $checker
if ($LASTEXITCODE -ne 0) { throw '插件清单预检失败：先修上面的错误' }

# --- 3. 签名密钥：一仓一份，所有插件共用 ------------------------------------------
$keysDir = Join-Path $root 'keys'
$privateKey = Join-Path $keysDir 'plugin-private.pem'
$signArguments = @()
if ($NoSign) {
    # build 即使不签名也要 --private-key：清单 publisher 由私钥推导；这里用一次性密钥。
    $unsignedKey = $privateKey
    if (-not (Test-Path -LiteralPath $unsignedKey)) {
        $throwaway = Join-Path $root 'build\unsigned-key'
        New-Item -ItemType Directory -Force -Path $throwaway | Out-Null
        & $python $tool keygen --out-dir $throwaway | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'keygen（一次性密钥）失败' }
        $unsignedKey = Join-Path $throwaway 'plugin-private.pem'
    }
    Write-Host '[3/4] 跳过签名（-NoSign）：仅做编译检查，产物不能发布' -ForegroundColor Yellow
    $signArguments = @('--private-key', $unsignedKey)
} elseif (Test-Path -LiteralPath $privateKey) {
    Write-Host '[3/4] 使用仓库共用发布者密钥 keys/plugin-private.pem'
    $signArguments = @('--private-key', $privateKey, '--sign')
} else {
    New-Item -ItemType Directory -Force -Path $keysDir | Out-Null
    & $python $tool keygen --out-dir $keysDir
    if ($LASTEXITCODE -ne 0) { throw 'keygen 失败' }
    Write-Host '[3/4] 已生成仓库共用发布者密钥；请备份 keys/plugin-private.pem（丢失后无法以同一身份更新本仓所有插件）' -ForegroundColor Yellow
    $signArguments = @('--private-key', $privateKey, '--sign')
}

# --- 4. 逐个构建 + 验签 -----------------------------------------------------------
$featureArguments = @()
$effectiveFeatureClasspath = $FeatureClasspath
if (-not $effectiveFeatureClasspath) {
    $candidate = Join-Path $root 'build\sdk\test-classes.jar'
    if (Test-Path -LiteralPath $candidate) { $effectiveFeatureClasspath = $candidate }
}
if ($effectiveFeatureClasspath) {
    if (-not (Test-Path -LiteralPath $effectiveFeatureClasspath)) {
        throw "FeatureClasspath 不存在：$effectiveFeatureClasspath"
    }
    $featureArguments = @('--feature-classpath', $effectiveFeatureClasspath)
    Write-Host "       getFeatures() 追加 classpath：$effectiveFeatureClasspath"
}

$dist = Join-Path $root 'dist'
$started = Get-Date
Write-Host "[4/4] 构建 $($selected.Count) 个插件（编译 → D8 → 提取 features → 打包 → 签名）…"
foreach ($item in $selected) {
    Write-Host "  -> $($item.Name)"
    & $python $tool build `
        --source (Join-Path $item.FullName 'src') `
        --plugin-properties (Join-Path $item.FullName 'plugin.properties') `
        --out $dist `
        --plugin-api $sdkJar `
        @featureArguments `
        @signArguments
    if ($LASTEXITCODE -ne 0) { throw "插件构建失败：plugins/$($item.Name)" }
}

$produced = @(Get-ChildItem -LiteralPath $dist -Filter '*.zip' -File |
    Where-Object { $_.LastWriteTime -ge $started } |
    Sort-Object Name)
if ($produced.Count -eq 0) { throw "没有产出 zip：$dist" }

if (-not $NoSign) {
    foreach ($zip in $produced) {
        & $python $tool verify --zip $zip.FullName
        if ($LASTEXITCODE -ne 0) { throw "验签失败：$($zip.Name)" }
    }
    Write-Host '      全部产物验签通过' -ForegroundColor Green
}

Write-Host ''
Write-Host '产物（dist/）：' -ForegroundColor Cyan
foreach ($zip in $produced) {
    Write-Host "  $($zip.Name)"
    $metadata = [System.IO.Path]::ChangeExtension($zip.FullName, '.json')
    if (Test-Path -LiteralPath $metadata) { Write-Host "    $([System.IO.Path]::GetFileName($metadata))" }
}
Write-Host ''
Write-Host '下一步：' -ForegroundColor Cyan
Write-Host '  1) 自测：ADHook → 插件 → 开发者模式 → 本地导入 zip → 强退重开目标宿主'
Write-Host '  2) 分发：zip 与同名 json 一起上传到商店（见 market 模板）'
Write-Host '  3) 发新版本时先递增对应插件 plugin.properties 的 version 与 versionCode'
