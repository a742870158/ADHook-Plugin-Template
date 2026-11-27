#!/usr/bin/env python3
"""检查 ADHook 插件开发环境（构建必需项 + 可选设备项）。

只读：不安装、不修改任何东西。退出码 1 表示构建环境不合格。
用法：python scripts/check-env.py
"""
from __future__ import annotations

import hashlib
import json
import pathlib
import platform
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

WIDTH = 12


def line(label: str, value: str) -> None:
    print(f"{label:<{WIDTH}}{value}")


def main() -> int:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except (AttributeError, ValueError):
            pass
    failures: list[str] = []

    line("python", f"{platform.python_version()}  ({sys.executable})")
    if sys.version_info < (3, 11):
        failures.append("Python 需要 3.11 或更高版本")

    try:
        import plugin_package
    except Exception as error:  # noqa: BLE001 - 明确报告任何导入失败
        line("tools", f"FAIL: 无法导入 tools/plugin_package.py：{error}")
        return 1

    try:
        toolchain = plugin_package.detect_toolchain(require_compile=True)
    except plugin_package.PluginError as error:
        line("toolchain", f"FAIL: {error}")
        return 1

    line("java", str(toolchain.java))
    line("javac", str(toolchain.javac))
    line("jar", str(toolchain.jar))
    line("d8", str(toolchain.d8))
    line("android.jar", str(toolchain.android_jar))

    manifest = ROOT / "sdk" / "sdk.json"
    if not manifest.is_file():
        line("sdk", "FAIL: 缺少 sdk/sdk.json")
        return 1
    info = json.loads(manifest.read_text(encoding="utf-8"))
    jar = ROOT / "sdk" / info["artifact"]
    if not jar.is_file():
        line("sdk", f"FAIL: 缺少 sdk/{info['artifact']}")
        return 1
    data = jar.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    if len(data) != info["size"] or digest != info["sha256"]:
        line("sdk", f"FAIL: 摘要不匹配（期望 {info['sha256']}，实际 {digest}）")
        line("", "     请按 sdk/README.md 重新获取 SDK，或更新 sdk.json")
        return 1
    line("sdk", f"OK  abi={info['abi']}  sha256={digest}")

    plugins = sorted(
        path.name for path in (ROOT / "plugins").iterdir()
        if path.is_dir() and (path / "plugin.properties").is_file()
    ) if (ROOT / "plugins").is_dir() else []
    line("plugins", f"{len(plugins)} 个：{', '.join(plugins)}" if plugins else "0 个（先复制 plugins/demo）")

    if failures:
        for failure in failures:
            line("FAIL", failure)
        return 1
    line("build-env", "OK：可以开始构建（python scripts/check-env.py 可随时复查）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
