#!/usr/bin/env bash
# 一句话安装 macOS / Linux 开发环境：JDK + Android SDK 全部装进同一个目录。
# 不修改系统 PATH、不需要 root；卸载 = 删除该目录。
#
# 用法：
#   ./scripts/install-env.sh                 # 装到 ~/ADHookDev
#   ./scripts/install-env.sh --dry-run       # 只打印计划
#   ./scripts/install-env.sh --home /opt/ADHookDev
#   ./scripts/install-env.sh --skip-sdk      # 只装 JDK
set -euo pipefail
cd "$(dirname "$0")/.."

dev_home="${ADHOOK_DEV_HOME:-$HOME/ADHookDev}"
dry_run=0
force=0
skip_jdk=0
skip_sdk=0
accept_licenses=1

while [ "$#" -gt 0 ]; do
  case "$1" in
    --home) dev_home="${2:-}"; shift 2 ;;
    --dry-run) dry_run=1; shift ;;
    --force) force=1; shift ;;
    --skip-jdk) skip_jdk=1; shift ;;
    --skip-sdk) skip_sdk=1; shift ;;
    --no-accept-licenses) accept_licenses=0; shift ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) echo "未知参数：$1" >&2; exit 2 ;;
  esac
done
[ -n "$dev_home" ] || { echo "dev home 不能为空" >&2; exit 1; }
if [ "$skip_sdk" -eq 0 ] && [ "$accept_licenses" -eq 0 ]; then
  echo "安装 Android SDK 会要求接受许可：去掉 --no-accept-licenses 重新运行（--dry-run 不需要）。" >&2
  exit 1
fi

os="$(uname -s)"
arch="$(uname -m)"
case "$os" in
  Linux) adopt_os=linux; ct_os=linux ;;
  Darwin) adopt_os=mac; ct_os=mac ;;
  *) echo "仅支持 Linux / macOS（当前：$os）；Windows 用 scripts/install-env.ps1。" >&2; exit 1 ;;
esac
case "$arch" in
  x86_64|amd64) adopt_arch=x64 ;;
  arm64|aarch64) adopt_arch=aarch64 ;;
  *) echo "不支持的 CPU 架构：$arch" >&2; exit 1 ;;
esac

jdk_url="https://api.adoptium.net/v3/binary/latest/21/ga/${adopt_os}/${adopt_arch}/jdk/hotspot/normal/eclipse"
ct_url="https://dl.google.com/android/repository/commandlinetools-${ct_os}-11076708_latest.zip"
jdk_dir="$dev_home/jdk"
sdk_dir="$dev_home/android-sdk"
downloads="$dev_home/downloads"

if [ "$dry_run" -eq 1 ]; then
  echo "开发环境安装计划（--dry-run，不会下载或修改任何东西）："
  echo "  统一目录 : $dev_home"
  echo "  JDK      : $jdk_dir"
  echo "  Android  : $sdk_dir"
  echo "  下载缓存 : $downloads"
  echo
  [ "$skip_jdk" -eq 1 ] || echo "  JDK 来源      : $jdk_url"
  [ "$skip_sdk" -eq 1 ] || { echo "  cmdline-tools : $ct_url"; echo "  SDK 组件      : platforms;android-36, build-tools;36.0.0, platform-tools"; }
  echo
  echo "  预计下载约 510 MB（JDK ≈200 MB、cmdline-tools ≈150 MB、SDK 组件 ≈150 MB）；需要联网，并会接受 Android SDK 许可。"
  echo "  Python 3.11+ 需系统已安装（脚本会校验）。卸载 = 删除统一目录。"
  exit 0
fi

mkdir -p "$dev_home" "$downloads"

fetch() {
  local url="$1" destination="$2"
  if [ -s "$destination" ] && [ "$force" -eq 0 ]; then
    echo "      已存在，跳过下载：$(basename "$destination")"
    return 0
  fi
  echo "      下载 $url"
  curl -fL --retry 3 --proto '=https' --tlsv1.2 -o "$destination" "$url"
  [ -s "$destination" ] || { echo "下载失败：$url" >&2; exit 1; }
}

if [ "$skip_jdk" -eq 0 ] && [ ! -x "$jdk_dir/bin/java" ]; then
  fetch "$jdk_url" "$downloads/jdk.tar.gz"
  echo "      解压 JDK…"
  rm -rf "$dev_home/tmp-jdk"; mkdir -p "$dev_home/tmp-jdk"
  tar -xzf "$downloads/jdk.tar.gz" -C "$dev_home/tmp-jdk"
  found="$(find "$dev_home/tmp-jdk" -maxdepth 3 -type f -path '*/bin/java' | head -n 1)"
  [ -n "$found" ] || { echo "JDK 包里没有找到 bin/java" >&2; exit 1; }
  rm -rf "$jdk_dir"
  mv "$(dirname "$(dirname "$found")")" "$jdk_dir"
  rm -rf "$dev_home/tmp-jdk"
fi
if [ "$skip_jdk" -eq 0 ]; then
  if [ ! -x "$jdk_dir/bin/java" ]; then echo "JDK 安装失败：$jdk_dir" >&2; exit 1; fi
  echo "[2/4] JDK OK：$("$jdk_dir/bin/java" -version 2>&1 | head -n 1)  $jdk_dir"
else
  echo "[2/4] 跳过 JDK（--skip-jdk）"
fi

if [ "$skip_sdk" -eq 0 ]; then
  sdkmanager="$sdk_dir/cmdline-tools/latest/bin/sdkmanager"
  if [ ! -f "$sdkmanager" ]; then
    fetch "$ct_url" "$downloads/commandlinetools.zip"
    command -v unzip >/dev/null 2>&1 || { echo "需要 unzip 命令来解压 cmdline-tools。" >&2; exit 1; }
    rm -rf "$dev_home/tmp-cmdline"; mkdir -p "$dev_home/tmp-cmdline"
    unzip -q -o "$downloads/commandlinetools.zip" -d "$dev_home/tmp-cmdline"
    found="$(find "$dev_home/tmp-cmdline" -maxdepth 4 -type f -name sdkmanager | head -n 1)"
    [ -n "$found" ] || { echo "cmdline-tools 包里没有 sdkmanager" >&2; exit 1; }
    mkdir -p "$sdk_dir/cmdline-tools"
    rm -rf "$sdk_dir/cmdline-tools/latest"
    mv "$(dirname "$(dirname "$found")")" "$sdk_dir/cmdline-tools/latest"
    chmod +x "$sdkmanager" 2>/dev/null || true
    rm -rf "$dev_home/tmp-cmdline"
  fi

  export JAVA_HOME="$jdk_dir"
  export PATH="$JAVA_HOME/bin:$PATH"
  if [ "$accept_licenses" -eq 1 ]; then
    echo "      接受 Android SDK 许可…"
    yes | "$sdkmanager" --licenses >/dev/null 2>&1 || true
  fi
  echo "      安装 platforms;android-36 / build-tools;36.0.0 / platform-tools…"
  "$sdkmanager" 'platforms;android-36' 'build-tools;36.0.0' 'platform-tools'
  [ -f "$sdk_dir/platforms/android-36/android.jar" ] || { echo "缺少 android.jar，SDK 安装不完整" >&2; exit 1; }
  [ -f "$sdk_dir/build-tools/36.0.0/d8" ] || { echo "缺少 d8，SDK 安装不完整" >&2; exit 1; }
  echo "[3/4] Android SDK OK：$sdk_dir"
else
  echo "[3/4] 跳过 Android SDK（--skip-sdk）"
fi

resolve_python() {
  local candidates=()
  [ -n "${PYTHON:-}" ] && candidates+=("$PYTHON")
  candidates+=(python3.11 python3.12 python3 python)
  local candidate
  for candidate in "${candidates[@]}"; do
    command -v "$candidate" >/dev/null 2>&1 || continue
    if "$candidate" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1; then
      printf '%s' "$candidate"; return 0
    fi
  done
  return 1
}
python_path="$(resolve_python)" || {
  echo "找不到 Python 3.11+。macOS 可用 brew install python@3.11；Debian/Ubuntu 可用 sudo apt install python3.11。" >&2
  exit 1
}
echo "[4/4] Python OK：$python_path"

env_sh="$dev_home/env.sh"
{
  echo '# ADHook 开发环境（由 install-env.sh 生成）：在终端执行 source ~/ADHookDev/env.sh 激活。'
  echo "export ADHOOK_DEV_HOME=\"$dev_home\""
  echo "export JAVA_HOME=\"$jdk_dir\""
  echo "export ANDROID_HOME=\"$sdk_dir\""
  echo 'export ANDROID_SDK_ROOT="$ANDROID_HOME"'
  echo "export PYTHON=\"$python_path\""
  echo 'export PATH="$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"'
} > "$env_sh"

export ADHOOK_DEV_HOME="$dev_home"
export ANDROID_HOME="$sdk_dir"
export ANDROID_SDK_ROOT="$sdk_dir"
export PYTHON="$python_path"
if [ -f scripts/check-env.py ]; then
  echo "[5/5] 验证统一目录（运行仓库自检）…"
  "$python_path" scripts/check-env.py
fi

echo
echo "安装完成。"
echo "  统一目录：$dev_home"
echo "  激活方式：source \"$dev_home/env.sh\""
echo "  仓库脚本（build / check-env / collect）会自动发现该目录。"
echo "  卸载：删除 $dev_home 即可。"
