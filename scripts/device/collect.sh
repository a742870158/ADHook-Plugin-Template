#!/usr/bin/env bash
# 只读取证（macOS / Linux / Git Bash）：收集诊断宿主所需的现场信息。
# 不会点击、不会强退应用、不会修改任何设置。
#
# 用法：
#   ./scripts/device/collect.sh com.example.app
#   ./scripts/device/collect.sh com.example.app --serial <serial> --adb /path/to/adb
set -euo pipefail
cd "$(dirname "$0")/../.."

if [ -f scripts/dev-env.sh ]; then . scripts/dev-env.sh; fi

package=""
serial=""
adb_path="${ADB:-}"
out_root=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --serial) serial="${2:-}"; shift 2 ;;
    --adb) adb_path="${2:-}"; shift 2 ;;
    --out) out_root="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    -*) echo "未知参数：$1" >&2; exit 2 ;;
    *) package="$1"; shift ;;
  esac
done
[ -n "$package" ] || { echo "用法: ./scripts/device/collect.sh <包名> [--serial <serial>] [--adb <path>]" >&2; exit 2; }

if [ -z "$adb_path" ]; then
  if command -v adb >/dev/null 2>&1; then
    adb_path="$(command -v adb)"
  elif [ -x "/d/Tools/adb/adb.exe" ]; then
    adb_path="/d/Tools/adb/adb.exe"
  else
    echo "找不到 adb：用 --adb <路径> 指定，或把 adb 加入 PATH。" >&2
    exit 1
  fi
fi

adb() {
  if [ -n "$serial" ]; then "$adb_path" -s "$serial" "$@"; else "$adb_path" "$@"; fi
}

if ! adb devices | awk 'NR>1 && $2=="device" { found=1 } END { exit found?0:1 }'; then
  echo "没有已授权的设备。先运行 adb devices，确认状态是 device（unauthorized / offline 都不行）。" >&2
  adb devices >&2 || true
  exit 1
fi

stamp="$(date +%Y%m%d-%H%M%S)"
safe_package="$(printf '%s' "$package" | tr -c 'A-Za-z0-9._-' '_')"
if [ -n "$out_root" ]; then
  out="$out_root/$stamp-$safe_package"
else
  out="build/evidence/$stamp-$safe_package"
fi
mkdir -p "$out"

{
  echo "## 设备列表"
  adb devices
  echo
  echo "## 机型与系统"
  adb shell getprop ro.product.model
  adb shell getprop ro.product.manufacturer
  adb shell getprop ro.build.version.release
  adb shell getprop ro.build.version.sdk
  echo
  echo "## 包信息 $package"
  adb shell pm path "$package" || true
  adb shell "dumpsys package $package | grep -E 'versionName|versionCode|codePath'" || true
  adb shell "ps -A | grep $package" || true
  echo
  echo "## 当前前台"
  adb shell "dumpsys window | grep -E 'mCurrentFocus|mFocusedApp'" || true
  adb shell "dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity'" || true
  echo
  echo "## UI dump"
  if adb shell uiautomator dump /sdcard/adhook-ui.xml && adb pull /sdcard/adhook-ui.xml "$out/ui.xml"; then
    adb shell rm -f /sdcard/adhook-ui.xml || true
    echo "ui.xml 已保存"
  else
    echo "uiautomator dump 失败（Compose/自绘界面或权限限制）"
  fi
  echo
  echo "## 截图"
  if adb shell screencap -p /sdcard/adhook-shot.png && adb pull /sdcard/adhook-shot.png "$out/screenshot.png"; then
    adb shell rm -f /sdcard/adhook-shot.png || true
    echo "screenshot.png 已保存"
  else
    echo "截图失败"
  fi
} > "$out/meta.txt" 2>&1

adb logcat -d -t 500 > "$out/logcat.txt" 2>/dev/null || true
grep -E 'PluginBootstrap|FeatureGuard|adhook|PluginRuntimeTable' "$out/logcat.txt" > "$out/logcat-adhook.txt" 2>/dev/null || true

echo
echo "证据目录：$out"
echo "  meta.txt            机型/版本/进程/前台 Activity"
echo "  ui.xml              uiautomator 界面树（搜 text 与 resource-id）"
echo "  screenshot.png      当前界面"
echo "  logcat.txt          最近 500 行日志"
echo "  logcat-adhook.txt   只含 PluginBootstrap / FeatureGuard 等关键行"
echo
echo "下一步：在 ui.xml 里搜目标文案（例如 grep '视频' ui.xml），"
echo "找到节点的 resource-id 与父链后再写匹配逻辑；找不到就停下来问人。"
