#!/usr/bin/env python3
"""离线检查 plugins/ 下的所有插件，不编译、不联网。

检查项：
- 每个 plugins/<目录>/plugin.properties 能被打包工具解析；
- 入口类文件（entry 对应的 .java）存在于该插件自己的 src/ 下；
- 插件 id 全仓库唯一；
- 目标宿主包全仓库唯一（同一个宿主包只能装一个插件）；
- versionCode 为正整数。

用法：python scripts/check-plugins.py
"""
from __future__ import annotations

import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import plugin_package  # noqa: E402


def main() -> int:
    errors: list[str] = []
    plugins_root = ROOT / "plugins"
    if not plugins_root.is_dir():
        print("FAILED plugins/ 目录不存在", file=sys.stderr)
        return 1
    directories = sorted(
        entry for entry in plugins_root.iterdir()
        if entry.is_dir() and (entry / "plugin.properties").is_file()
    )
    if not directories:
        print("FAILED plugins/ 下没有任何插件（每个插件目录需要 plugin.properties）", file=sys.stderr)
        return 1

    ids: dict[str, str] = {}
    targets: dict[str, str] = {}
    for directory in directories:
        relative = directory.relative_to(ROOT).as_posix()
        try:
            properties = plugin_package.load_plugin_properties(directory / "plugin.properties")
        except plugin_package.PluginError as error:
            errors.append(f"{relative}: plugin.properties 无效：{error}")
            continue

        plugin_id = properties["id"]
        if plugin_id in ids:
            errors.append(f"插件 id 重复：{plugin_id}（{ids[plugin_id]} 与 {relative}）")
        else:
            ids[plugin_id] = relative

        entry_file = directory / "src" / pathlib.Path(*properties["entry"].split(".")).with_suffix(".java")
        if not entry_file.is_file():
            errors.append(f"{relative}: 入口类文件不存在：{entry_file.relative_to(ROOT).as_posix()}")

        packages = [target["packageName"] for target in properties["targets"]]
        for package in packages:
            if package in targets and targets[package] != relative:
                errors.append(f"宿主包重复：{package} 同时被 {targets[package]} 与 {relative} 声明（安装时会 CONFLICT）")
            else:
                targets[package] = relative

        if properties["versionCode"] < 1:
            errors.append(f"{relative}: versionCode 必须为正整数")

        print(f"OK  {relative}  id={plugin_id}  version={properties['version']}  "
              f"versionCode={properties['versionCode']}  targets={packages}")

    if errors:
        for error in errors:
            print("FAILED " + error, file=sys.stderr)
        return 1
    print(f"检查通过：{len(directories)} 个插件，{len(ids)} 个唯一 id，{len(targets)} 个目标宿主包")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
