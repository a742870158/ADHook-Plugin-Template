#!/usr/bin/env bash
# ADHook 一仓多包构建入口（macOS / Linux / Git Bash）：
#   ./build.sh                       构建并签名全部插件
#   ./build.sh --list                列出仓库里的插件
#   ./build.sh demo                  只构建 plugins/demo
#   ./build.sh demo demo-two         构建指定插件
#   ./build.sh --no-sign             只编译不签名（临时密钥生成清单，产物不能发布）
#   ./build.sh --feature-classpath=<jar>  getFeatures() 需要底座实现类时追加运行期 classpath
set -euo pipefail
cd "$(dirname "$0")"

# 统一开发环境目录（~/ADHookDev）：存在时自动提供 JAVA_HOME / ANDROID_HOME / PYTHON。
if [ -f scripts/dev-env.sh ]; then . scripts/dev-env.sh; fi

no_sign=0
list_only=0
feature_classpath="${ADHOOK_FEATURE_CLASSPATH:-}"
targets=()
for argument in "$@"; do
  case "$argument" in
    --no-sign) no_sign=1 ;;
    --list) list_only=1 ;;
    --feature-classpath=*) feature_classpath="${argument#*=}" ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    -*) echo "未知参数：$argument" >&2; exit 2 ;;
    *) targets+=("$argument") ;;
  esac
done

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
    # 真正执行一次：跳过 Windows 应用商店的占位 python3 与版本过低的解释器。
    if "$candidate" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1; then
      printf '%s' "$candidate"
      return 0
    fi
  done
  return 1
}

python="$(resolve_python)" || { echo "找不到 Python 3.11+（可用 PYTHON=<路径> 指定）。" >&2; exit 1; }
for required in tools/plugin_package.py scripts/check-plugins.py sdk/sdk.json; do
  [ -f "$required" ] || { echo "缺少文件：$required" >&2; exit 1; }
done

if [ "$list_only" -eq 1 ]; then
  echo "plugins/ 下的插件："
  "$python" - <<'PY'
import pathlib, sys
sys.path.insert(0, "tools")
import plugin_package
for directory in sorted(p for p in pathlib.Path("plugins").iterdir()
                        if p.is_dir() and (p / "plugin.properties").is_file()):
    properties = plugin_package.load_plugin_properties(directory / "plugin.properties")
    targets = [target["packageName"] for target in properties["targets"]]
    print(f"  {directory.name:<14} id={properties['id']}  version={properties['version']} "
          f"({properties['versionCode']})  targets={targets}")
PY
  exit 0
fi

# --- 1. 工具链与 SDK -------------------------------------------------------------
"$python" - <<'PY'
import hashlib, json, pathlib, sys
sys.path.insert(0, "tools")
import plugin_package
try:
    toolchain = plugin_package.detect_toolchain(require_compile=True)
except plugin_package.PluginError as error:
    sys.exit(f"构建工具链不可用：{error}")
info = json.loads(pathlib.Path("sdk/sdk.json").read_text(encoding="utf-8"))
jar = pathlib.Path("sdk") / info["artifact"]
if not jar.is_file():
    sys.exit(f"缺少插件 SDK：{jar}（见 sdk/README.md）")
data = jar.read_bytes()
digest = hashlib.sha256(data).hexdigest()
if len(data) != info["size"] or digest != info["sha256"]:
    sys.exit(f"插件 SDK 校验失败：期望 size={info['size']} sha256={info['sha256']}，"
             f"实际 size={len(data)} sha256={digest}")
print(f"[1/4] 工具链与 SDK OK  java={toolchain.java_home}  abi={info['abi']}  {digest}")
PY
artifact=$("$python" -c 'import json;print(json.load(open("sdk/sdk.json", encoding="utf-8"))["artifact"])')

# --- 2. 清单预检 -----------------------------------------------------------------
echo "[2/4] 预检 plugins/*/plugin.properties …"
"$python" scripts/check-plugins.py

selected=()
if [ "${#targets[@]}" -gt 0 ]; then
  for name in "${targets[@]}"; do
    [ -f "plugins/$name/plugin.properties" ] || { echo "没有这个插件：plugins/$name（用 --list 查看）" >&2; exit 1; }
    selected+=("$name")
  done
else
  while IFS= read -r properties_file; do
    selected+=("$(basename "$(dirname "$properties_file")")")
  done < <(find plugins -mindepth 2 -maxdepth 2 -name plugin.properties | sort)
fi
# 稳定顺序：构建日志与 CI 输出可复现（Bash 3.2 兼容，不用 mapfile）。
if [ "${#selected[@]}" -gt 1 ]; then
  sorted_selected="$(printf '%s\n' "${selected[@]}" | sort)"
  selected=()
  while IFS= read -r plugin_name; do
    [ -n "$plugin_name" ] && selected+=("$plugin_name")
  done <<< "$sorted_selected"
fi
[ "${#selected[@]}" -gt 0 ] || { echo "plugins/ 下没有插件" >&2; exit 1; }

# --- 3. 签名密钥：一仓一份 --------------------------------------------------------
sign_arguments=()
if [ "$no_sign" -eq 1 ]; then
  unsigned_key="keys/plugin-private.pem"
  if [ ! -f "$unsigned_key" ]; then
    mkdir -p build/unsigned-key
    "$python" tools/plugin_package.py keygen --out-dir build/unsigned-key > /dev/null
    unsigned_key="build/unsigned-key/plugin-private.pem"
  fi
  echo "[3/4] 跳过签名（--no-sign）：仅做编译检查，产物不能发布"
  sign_arguments=(--private-key "$unsigned_key")
elif [ -f keys/plugin-private.pem ]; then
  echo "[3/4] 使用仓库共用发布者密钥 keys/plugin-private.pem"
  sign_arguments=(--private-key keys/plugin-private.pem --sign)
else
  mkdir -p keys
  "$python" tools/plugin_package.py keygen --out-dir keys
  echo "[3/4] 已生成仓库共用发布者密钥；请备份 keys/plugin-private.pem"
  sign_arguments=(--private-key keys/plugin-private.pem --sign)
fi

# --- 4. 逐个构建 + 验签 -----------------------------------------------------------
feature_arguments=()
if [ -z "$feature_classpath" ] && [ -f build/sdk/test-classes.jar ]; then
  feature_classpath="build/sdk/test-classes.jar"
fi
if [ -n "$feature_classpath" ]; then
  [ -f "$feature_classpath" ] || { echo "FeatureClasspath 不存在：$feature_classpath" >&2; exit 1; }
  feature_arguments=(--feature-classpath "$feature_classpath")
  echo "       getFeatures() 追加 classpath：$feature_classpath"
fi

mkdir -p dist
marker="dist/.build-start"
touch "$marker"
echo "[4/4] 构建 ${#selected[@]} 个插件（编译 → D8 → 提取 features → 打包 → 签名）…"
for name in "${selected[@]}"; do
  echo "  -> $name"
  "$python" tools/plugin_package.py build \
    --source "plugins/$name/src" \
    --plugin-properties "plugins/$name/plugin.properties" \
    --out dist \
    --plugin-api "sdk/$artifact" \
    "${feature_arguments[@]+"${feature_arguments[@]}"}" \
    "${sign_arguments[@]+"${sign_arguments[@]}"}"
done

produced=()
while IFS= read -r archive; do produced+=("$archive"); done < <(find dist -maxdepth 1 -name '*.zip' -newer "$marker" | sort)
rm -f "$marker"
[ "${#produced[@]}" -gt 0 ] || { echo "没有产出 zip：dist/" >&2; exit 1; }

if [ "$no_sign" -eq 0 ]; then
  for archive in "${produced[@]}"; do
    "$python" tools/plugin_package.py verify --zip "$archive"
  done
  echo "      全部产物验签通过"
fi

echo
echo "产物（dist/）："
for archive in "${produced[@]}"; do
  echo "  $(basename "$archive")"
  [ -f "${archive%.zip}.json" ] && echo "    $(basename "${archive%.zip}.json")"
done
echo
echo "下一步："
echo "  1) 自测：ADHook → 插件 → 开发者模式 → 本地导入 zip → 强退重开目标宿主"
echo "  2) 分发：zip 与同名 json 一起上传到商店（见 market 模板）"
echo "  3) 发新版本时先递增对应插件 plugin.properties 的 version 与 versionCode"
