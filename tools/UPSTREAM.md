# 工具链来源与同步

本目录的 `plugin_package.py` 与 `plugin-tools/*.java` 是 **ADHook-Plugins 仓库同路径文件的逐字节副本**
（上游：`ADHook-Plugins/tools/plugin_package.py`、`ADHook-Plugins/tools/plugin-tools/`）。

复制来源 commit：`8a51de6`（ADHook-Plugins `main`）。

不要在这里单独改工具逻辑：

- 需要新能力时，先在上游仓库改工具与文档，再整体覆盖本目录；
- 上游的质量门禁会校验两份文件逐字节一致，本地不要“顺手优化”；
- 升级后重新跑一次 `./build.ps1`（或 `./build.sh`）确认还能构建。

工具要求：Python 3.11（仅标准库）、JDK 17+、Android SDK `platforms/android-36` + `build-tools/36.0.0`。
