#!/usr/bin/env bash
# 开发环境自检：构建必需项（Python / JDK / Android SDK / 插件 SDK）+ 可选设备项（adb）。
# 只读，不安装、不修改任何东西。退出码 0 表示可以开始构建。
#
# 用法：./scripts/check-env.sh
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -f scripts/dev-env.sh ]; then . scripts/dev-env.sh; fi

resolve_python() {
  local candidates=()
  [ -n "${PYTHON:-}" ] && candidates+=("$PYTHON")
  if [ -n "${LOCALAPPDATA:-}" ]; then
    candidates+=("$LOCALAPPDATA/Programs/Python/Python311/python.exe"
                 "$LOCALAPPDATA/Programs/Python/Python312/python.exe")
  fi
  candidates+=(python3.11 python3.12 python3 python)
  local candidate
  for candidate in "${candidates[@]}"; do
    if ! command -v "$candidate" >/dev/null 2>&1 && [ ! -x "$candidate" ]; then
      continue
    fi
    if "$candidate" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1; then
      printf '%s' "$candidate"
      return 0
    fi
  done
  return 1
}

python="$(resolve_python)" || { echo "找不到 Python 3.11+（可用 PYTHON=<路径> 指定）。" >&2; exit 1; }
export PYTHONIOENCODING=utf-8
if ! "$python" scripts/check-env.py; then
  exit 1
fi

if command -v adb >/dev/null 2>&1; then
  adb_version="$(adb version | head -n 1)"
  echo "adb         $adb_version"
  ready="$(adb devices | awk 'NR>1 && $2=="device"' | wc -l | tr -d ' ')"
  if [ "$ready" -gt 0 ]; then
    echo "devices     $ready 台已授权：可以取证与验证"
  else
    echo "devices     0 台已授权（只影响取证/验证，不影响构建）"
    echo "            连接手机并开启 USB 调试后运行 adb devices 确认状态为 device"
  fi
else
  echo "adb         未找到（只影响设备取证与验证，不影响构建）"
fi
