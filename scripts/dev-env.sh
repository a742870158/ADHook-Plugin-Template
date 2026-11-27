#!/usr/bin/env bash
# 统一开发环境目录的自动发现（被 build.sh / check-env.sh / collect.sh source）。
#
# 规则：所有工具默认装在同一个目录，不往系统 PATH 里塞东西。
#   1. 显式 $ADHOOK_DEV_HOME
#   2. ~/ADHookDev
#
# 只在变量缺失时填充，不覆盖用户已有的 JAVA_HOME / ANDROID_HOME。

adhook_dev_home="${ADHOOK_DEV_HOME:-$HOME/ADHookDev}"

if [ -d "$adhook_dev_home" ]; then
  if [ -z "${JAVA_HOME:-}" ] && [ -x "$adhook_dev_home/jdk/bin/java" ]; then
    export JAVA_HOME="$adhook_dev_home/jdk"
  fi
  if [ -z "${ANDROID_HOME:-}" ] && [ -d "$adhook_dev_home/android-sdk" ]; then
    export ANDROID_HOME="$adhook_dev_home/android-sdk"
  fi
  if [ -z "${ANDROID_SDK_ROOT:-}" ] && [ -n "${ANDROID_HOME:-}" ]; then
    export ANDROID_SDK_ROOT="$ANDROID_HOME"
  fi
  if [ -z "${PYTHON:-}" ] && [ -x "$adhook_dev_home/python/bin/python3" ]; then
    export PYTHON="$adhook_dev_home/python/bin/python3"
  fi
  if [ -d "$ANDROID_HOME/platform-tools" ] && [[ ":$PATH:" != *":$ANDROID_HOME/platform-tools:"* ]]; then
    export PATH="$ANDROID_HOME/platform-tools:$PATH"
  fi
  if [ -n "${JAVA_HOME:-}" ] && [[ ":$PATH:" != *":$JAVA_HOME/bin:"* ]]; then
    export PATH="$JAVA_HOME/bin:$PATH"
  fi
fi
