# ADHook 插件仓库模板（一仓多包）

一个仓库放**多个 ADHook 插件**的模板：共用一套打包工具、一份 SDK、**一份发布者密钥**，
每个插件独立版本、独立构建、独立发布。适合"一个人维护多款应用适配"或"一个团队共用一个商店来源"。

- 只想做一个插件？用一个 `plugins/<名字>/` 就够了，其余目录删掉即可。
- 仓库里的所有插件由同一把私钥签名 → 对用户是同一个发布者（同一 `keyId`）。
- 单独打包某个插件：`.\build.ps1 -Plugin demo`（或 `./build.sh demo`）。

## 开发环境

### 一句话安装（推荐：全部装进一个目录）

Windows（PowerShell，普通用户权限即可）：

```powershell
git clone https://github.com/a742870158/ADHook-Plugin-Template.git
cd ADHook-Plugin-Template
.\scripts\install-env.ps1 -AcceptAndroidLicenses
```

macOS / Linux：

```bash
git clone https://github.com/a742870158/ADHook-Plugin-Template.git
cd ADHook-Plugin-Template
./scripts/install-env.sh
```

只想先看计划、不下载：`.\scripts\install-env.ps1 -DryRun` 或 `./scripts/install-env.sh --dry-run`。

安装器只做三件事：从官方地址下载 JDK 与 Android SDK（Windows 还会装一份便携 Python 3.11）→
全部放进 `~/ADHookDev`（Windows：`%USERPROFILE%\ADHookDev`）→ 生成激活脚本。
**不写系统 PATH、不需要管理员/root、不改注册表**；卸载就是删掉这个目录。

```text
~/ADHookDev/
  jdk/                      Temurin JDK 21
  android-sdk/              platforms/android-36 + build-tools/36.0.0 + platform-tools(adb)
  python/                   Windows 便携版 Python 3.11（macOS/Linux 用系统 Python）
  env.ps1 / env.cmd / env.sh  激活脚本
  downloads/                下载缓存（可删）
```

之后新开终端激活一次（不激活也行：仓库脚本会自动发现该目录）：

```powershell
. "$env:USERPROFILE\ADHookDev\env.ps1"     # PowerShell
%USERPROFILE%\ADHookDev\env.cmd            # cmd
```

```bash
source ~/ADHookDev/env.sh                  # bash / zsh
```

- 换目录：`-DevHome D:\ADHookDev` / `--home /opt/ADHookDev`，并设置 `ADHOOK_DEV_HOME`；
- 复用已有 JDK/SDK：不跑安装器，直接设置 `JAVA_HOME` / `ANDROID_HOME`，仓库脚本优先用它们；
- 想连 Python 也放进该目录（仅 Windows）：默认就会装；不想装用 `-SkipPython`。

### 需要哪些环境

| 组件 | 版本 / 内容 | 安装器是否提供 | 用途 |
| --- | --- | --- | --- |
| JDK | 17+（安装器给 21） | ✅ | `javac`/`jar`，生产字节码 Java 17 |
| Android SDK | `platforms/android-36`、`build-tools/36.0.0`、`platform-tools` | ✅ | `android.jar`、`d8`、`adb` |
| Python | 3.11+，仅标准库 | Windows ✅；macOS/Linux 用系统 Python | 打包 / 签名 / 验签 / 索引 |
| 手机端 | Android 12+，已装 ADHook + LSPosed | ❌ | 真机加载与效果验证 |

**不需要** Gradle、Android Studio、NDK、Docker：构建就是 `javac → D8 → zip`，全部由
`tools/plugin_package.py` 完成。

### 可选（设备取证与验证）

| 组件 | 要求 | 用途 |
| --- | --- | --- |
| adb | platform-tools（较新即可） | `scripts/device/collect.*` 取证、logcat 验证 |
| 手机 | Android 12+，已装 ADHook，LSPosed 已启用模块 | 真机加载与效果验证 |

没有 adb 也能开发和构建，只是无法自动取证与验证；安装本身在手机上完成。

### 一条命令自检

先跑一次自检：未设置环境变量时它会自动使用上面的统一目录。

```powershell
.\scripts\check-env.ps1          # Windows
```

```bash
./scripts/check-env.sh           # macOS / Linux / Git Bash
```

输出示例（本机实测）：

```text
python      3.11.9  (C:\...\Python311\python.exe)
java        D:\Tools\Android\jbr-21\bin\java.exe
javac       D:\Tools\Android\jbr-21\bin\javac.exe
jar         D:\Tools\Android\jbr-21\bin\jar.exe
d8          D:\Tools\Android\Sdk\build-tools\36.0.0\d8.bat
android.jar D:\Tools\Android\Sdk\platforms\android-36\android.jar
sdk         OK  abi=2  sha256=ff3f0fe5...39e8
plugins     2 个：demo, demo-two
build-env   OK：可以开始构建
adb         Android Debug Bridge version 1.0.41
devices     0 台已授权（只影响取证/验证，不影响构建）
```

任一项 `FAIL` 时按提示修：缺 JDK/SDK 装对应版本；SDK 摘要不匹配按 `sdk/README.md` 重新获取。

### 工具位置与环境变量

优先级：显式参数 / 环境变量 > 统一目录 `~/ADHookDev` > 平台兜底路径（Windows 的
`D:\Tools\Android\jbr-21`、`D:\Tools\Android\Sdk`）。可用环境变量覆盖：

| 变量 | 作用 |
| --- | --- |
| `ADHOOK_DEV_HOME` | 统一环境目录（默认 `~/ADHookDev`）；设置后 build/check-env/collect 自动使用 |
| `JAVA_HOME` | JDK 根目录（需要 `bin/javac`、`bin/jar`） |
| `ANDROID_HOME` / `ANDROID_SDK_ROOT` | Android SDK 根目录 |
| `PYTHON` | 指定 Python 解释器 |
| `ADHOOK_PLUGIN_JAVA_HOME` / `ADHOOK_PLUGIN_ANDROID_SDK` | 只覆盖插件打包工具（与构建脚本分开） |
| `ADHOOK_PLUGIN_ANDROID_JAR` / `ADHOOK_PLUGIN_D8` | 直接指定 `android.jar` / `d8` 路径 |
| `ADHOOK_FEATURE_CLASSPATH` | `getFeatures()` 需要底座实现类时的运行期 classpath |

Windows 下脚本会自动兜底 `D:\Tools\Android\jbr-21` 与 `D:\Tools\Android\Sdk`；
macOS/Linux 下请显式设置 `JAVA_HOME` 与 `ANDROID_HOME`（或把 `javac`/`adb` 放进 `PATH`）。

### 手机侧准备（一次性）

1. 安装 ADHook，并在 LSPosed 管理器中启用模块；
2. 手机开启「开发者选项 → USB 调试」，`adb devices` 显示 `<serial>  device`；
3. ADHook → 插件 → 右上「插件设置」：如需导入未签名包，打开「开发者模式」；如需让 AI 对已安装插件直接通过 ADB 同签名推包热更新，同时打开下方的「**允许 ADB 推包安装**」；
4. 目标应用打开到要处理的界面（取证脚本读当前界面）。

## 30 秒上手

```powershell
.\build.ps1 -List        # 看仓库里有哪些插件
.\build.ps1              # 构建全部
.\build.ps1 -Plugin demo # 只构建一个
```

```bash
./build.sh --list
./build.sh
./build.sh demo
```

第一次构建会生成仓库共用的发布者密钥 `keys/plugin-private.pem`（已 gitignore，**绝不提交**）。
产物在 `dist/`：`<插件id>-<版本>.zip` 与同名 `.json`（市场索引用），一对文件一起发布。

## 目录

```text
plugins/<插件目录>/          每个插件一个目录
  plugin.properties          清单输入：id/name/version/versionCode/entry/targets/readme…
  README.md                  插件详情 Markdown（控制台展示，构建入包为 assets/README.md）
  src/                       Java 源码（每个插件独立的 source root）
  src/assets/                可选，经 plugin.properties 的 assets= 声明
sdk/adhook-plugin-api-2.jar  共用插件 SDK（ABI 2，带 sha256）
sdk/sdk.json                 abi/size/sha256，构建前校验
tools/                       共用打包工具链（逐字节同步上游）
scripts/install-env.*        一句话安装：JDK + Android SDK（Windows 还含便携 Python）进统一目录
scripts/dev-env.*            统一目录自动发现（build / check-env / collect 会自动加载）
scripts/check-env.*          开发环境自检
scripts/check-plugins.py     离线预检：id/宿主包唯一、入口类存在
scripts/device/collect.*     只读取证：机型/版本/进程/界面树/截图/日志
docs/AI_WORKFLOW.md          AI 从需求到开关的完整流程
build.ps1 / build.sh         构建全部或指定插件
keys/                        共用发布者私钥（gitignore）
dist/                        产物（gitignore）
```

## 新增一个插件

1. 复制 `plugins/demo` 为 `plugins/<新名字>`；
2. 改 `plugin.properties`：`id`（全局唯一）、`entry`、`targets`（宿主包名）、`version`/`versionCode`，并把 `README.md` 换成该插件自己的详情；
3. 把 `src/` 下的包名改成 `com.adhook.hook.<宿主包>`，入口类实现 `HostHook`；
4. 在 `getFeatures()` 里声明功能，在 `install()` 里一个功能一个 `guard.run`；
5. `.\build.ps1 -Plugin <新名字>`，通过后本机导入自测。

**同一个宿主包只能有一个插件**（安装第二个会 `CONFLICT`），`scripts/check-plugins.py` 会提前拦下。

## 用 AI 开发（对话示例）

准备：工作区指向本仓库根目录；先让 AI 读 [AGENTS.md](AGENTS.md)（硬规则）与
[docs/AI_WORKFLOW.md](docs/AI_WORKFLOW.md)（执行顺序）；手机连好 adb，目标应用打开到要处理的界面。

下面是一次完整对话的示意（日志与路径为示例，实际以你的设备为准）。

**你**：

> 手机连上了，把我现在打开的这个 App 的视频 Tab 去掉，做成一个开关

**AI**：

> 先取现场。运行 `.\scripts\device\collect.ps1 -Package <当前包名>`。
> 你没给包名，我从 `meta.txt` 的 `mCurrentFocus` 取到 `com.example.video`，请确认。

```powershell
.\scripts\device\collect.ps1 -Package com.example.video
# 产物：build/evidence/20261127-1730-com.example.video/{ui.xml,screenshot.png,meta.txt,logcat*.txt}
```

**AI**（读 `ui.xml` 后）：

> 找到底部导航：容器 `bottom_nav`，第 3 项 `resource-id="main_tab_video"`，文案「视频」。
> 开关设计：
> - feature id：`example-video-tab`
> - 名称：隐藏视频 Tab
> - 依据：`main_tab_video`（resource-id），不按坐标
>
> 验收：Tab 消失、其它 Tab 正常切换、关闭开关并强退重开后恢复。开始实现。

AI 复制 `plugins/demo` → `plugins/example`，改清单：

```properties
id=com.adhook.plugin.example
name=示例视频应用深度适配
version=0.1.0
versionCode=1
entry=com.adhook.hook.com.example.video.ExampleHook
targets=com.example.video:示例视频:com.example.video
readme=README.md
```

入口与开关：

```java
@Override
public List<FeatureMeta> getFeatures() {
    return List.of(new FeatureMeta("example-video-tab", "隐藏视频 Tab",
            "隐藏底部导航的视频入口；关闭开关后恢复"));
}

@Override
public void install(HostContext host) throws Throwable {
    FeatureGuard guard = new FeatureGuard(PKG);
    guard.run("example-video-tab", () -> ExampleBlocker.installVideoTab(host.classLoader));
}
```

匹配（resource-id 优先，未知放行）：

```java
if ("main_tab_video".equals(entryName)) {
    FeatureGuard.collapse(PKG, "example-video-tab", view);
}
```

**AI**：

```powershell
.\build.ps1 -Plugin example
# build: OK id=com.adhook.plugin.example ... features=1 signed=yes
# dist/com.adhook.plugin.example-0.1.0.zip (+ .json)
```

> 首次安装已推到手机 `adb push ... /sdcard/Download/`。请你：
> 1) ADHook → 插件 → 右上「导入本地插件」选择该 zip 并点「信任并安装」（若开启了「开发者模式 → 允许 ADB 推包安装」，后续修改代码我可直接通过 ADB 同签名热更新，无需再手动导入）；
> 2) 应用详情页打开「隐藏视频 Tab」开关；
> 3) 强退并重开「示例视频」。

**你**：

> 装好了，重开过了，开关也开了，Tab 没了，其它 Tab 正常。

**AI**：

```powershell
adb logcat -d -t 400 | Select-String 'PluginBootstrap|example-video-tab'
# [PluginBootstrap] loaded plugin com.adhook.plugin.example v1 for com.example.video (com.example.video)
```

> 加载与注册都有记录。再请做一次关闭回归：关掉开关 → 强退重开 → 确认 Tab 回来。

**你**：

> 关掉后重开，Tab 回来了。

**AI**（交付）：

> 改动：新增 `plugins/example/`（`plugin.properties` + 入口/拦截器），feature `example-video-tab`
> 依据：`ui.xml` 的 `main_tab_video`（底部导航第 3 项）
> 验证：编译 ✅ 加载 ✅ 开关生效 ✅ 关闭恢复 ✅
> 未验证：其它宿主版本、深色模式、平板/折叠屏布局
> 产物：`dist/com.adhook.plugin.example-0.1.0.zip` + 同名 `.json`

### 提需求的小技巧

- 说清「在哪里、做什么、关闭后应该怎样」；
- 不知道包名就说「就是我现在打开的这个」，AI 会从当前前台推断并让你确认；
- 要求 AI 先复述验收标准、先取证，再写代码；
- 装完要**强退重开**（插件只在宿主下次进程启动时加载）；
- 没生效时把 logcat 或截图发给 AI，不要只说"没用"。

## 发布

1. 每个插件的 `version` 与 `versionCode` 各自递增；
2. `dist/<id>-<version>.zip` + 同名 `.json` 一起放到商店仓库的 `plugins/`；
3. 商店侧重建 `index.json` 并部署（见 `ADHook-Market-Template`）；
4. 用户装完/更新后要**强退重开**目标宿主，插件只在宿主下次进程启动时加载。

整仓共用一把 key 的代价：key 一旦泄露，本仓库所有插件同时失去可信身份；换 key 等于所有插件
都变成"发布者变更"，用户必须逐个重新信任。密钥请离线备份。

## 常见问题

| 现象 | 原因 |
| --- | --- |
| 两个插件装不上第二个 | 同一个宿主包只能有一个插件 |
| `id 重复` / `宿主包重复` | 预检失败：改 `plugin.properties` |
| 构建报 `getFeatures()` 错误 | 方法里抛异常或返回 null；构建期会真的执行它 |
| 装上了没反应 | 作用域 / 功能规则开关 / 强退重开，三者缺一不可；宿主数据默认授权，无需单独操作 |
| 商店拒绝 | 未签名、json 与 zip 不配对、或 `versionCode` 没递增 |
| 只想发一个插件 | `-Plugin <名字>` 只构建它，其它插件不受影响 |
| `ui.xml` 里找不到目标 | Compose/Flutter/游戏自绘界面；先看截图与 logcat，仍不确定就问人 |
| 新终端里 `java` 找不到 | 跑 `.\scripts\check-env.ps1`：仓库脚本会自动发现 `~/ADHookDev`；仍失败时手动 `. "$env:USERPROFILE\ADHookDev\env.ps1"`（macOS/Linux：`source ~/ADHookDev/env.sh`） |

## 升级 SDK

用新的 `adhook-plugin-api-<abi>.jar` 覆盖 `sdk/` 下的文件，并更新 `sdk/sdk.json` 的
`abi`/`size`/`sha256`/`producedBy`（`check-env` 与构建都会校验，不匹配直接失败）。来源见 `sdk/README.md`。

## 许可证

本模板不预设许可证；在你自己的仓库里补一份 LICENSE 再公开发布。
