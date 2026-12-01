# AI 开发工作流：从一句需求到一个开关

本文是给 AI（以及第一次用 AI 开发插件的人）的**操作手册**。目标输入是一句自然语言，例如：

> 把 com.example.app 的视频 Tab 去掉

输出是一个可安装的插件包，安装后应用详情里出现独立的功能规则开关，关闭开关能恢复原样。

`AGENTS.md` 是硬规则（必须遵守），本文是执行顺序（怎么做）。两者冲突时以 `AGENTS.md` 为准。

---

## 0. 前提：一次配置

- 手机已安装 ADHook，在 LSPosed 中启用模块，并**勾选目标应用的作用域**；
- ADHook「插件 → 右上插件设置」：
  - 导入未签名包时需打开「开发者模式」（本模板默认构建带本地签名，首次手动导入无需开发者模式）；
  - 若希望已安装插件在后续改代码时由 AI 直接通过 ADB 同签名热更新验证，可打开「开发者模式」并开启下方的「**允许 ADB 推包安装**」子开关；
- 电脑：`adb`、JDK 17+、Android SDK 36（`platforms/android-36`、`build-tools/36.0.0`）、Python 3.11；
- 仓库：由模板创建（`plugins/demo` 是起点）。

开始前 AI 必须先自查，缺一不可：

```powershell
.\scripts\check-env.ps1      # Windows；macOS/Linux 用 ./scripts/check-env.sh
```

要求：`build-env OK`（Python / JDK / Android SDK / 插件 SDK 齐备），且 `devices` 至少 1 台已授权。
缺什么按 README 的「开发环境」一节补齐：没配过环境时，直接运行
`.\scripts\install-env.ps1 -AcceptAndroidLicenses`（macOS/Linux：`./scripts/install-env.sh`），
它会把 JDK 与 Android SDK（Windows 还含便携 Python）统一装进 `~/ADHookDev`，仓库脚本会自动发现。
也可以分别确认：

```powershell
adb devices                       # 必须显示 "<serial>  device"（unauthorized/offline 都不行）
adb shell getprop ro.build.version.release
adb shell getprop ro.product.model
```

## 1. 需求 → 验收标准（先复述，再动手）

AI 不要直接写代码。先把需求翻译成下面 5 项，缺信息就**停下来问**：

| 项 | 例子 |
| --- | --- |
| 目标包名 | `com.example.app`（从设备取，不猜） |
| 要处理的对象 | 底部导航第 3 个 Tab，文案「视频」 |
| 定位依据 | `resource-id` / 稳定文案 + 父链 / 类名（优先左） |
| 开关（feature） | id `example-video-tab`，名称「隐藏视频 Tab」 |
| 验收标准 | 该 Tab 消失；其它 Tab 可正常切换；关闭开关并强退重开后恢复 |

不确定的错误示范：猜一个包名、按坐标写死、按「包含 video 的任意 View」乱杀。

## 1.5 人工在环协作（卡点与手动操作）

本节是 AI 与用户协作的固定模式，和 `AGENTS.md` 的「人工在环协作」一节配套；两者冲突时以 `AGENTS.md` 为准。

**默认分工**：能自动化的 AI 自己做（只读取证、构建、`adb push`、`logcat`、截图、状态核对）；必须由人完成或需要人判断的，
AI **直接提出具体操作并等用户完成**，不自己反复试。

### 什么时候必须停下提问

满足任一条件就停，不得继续换方案试：

- 同一现象连续 2 次排查仍无法确认原因，或准备尝试第 3 种方案；
- 需要改设备/系统状态：LSPosed 作用域、KernelSU/App Profile、模块安装或重启、SELinux、root/ADB 授权；
- 需要真机 UI：新插件首次手动导入（及开启新功能开关）、登录、进入特定页面、点按确认；
- 自动化点按/输入连续 2 次点错或结果不确定；
- 误改用户配置且无法确定如何恢复；
- 连续约 10~15 个工具步骤（≈5 分钟）没有向用户报进度。

### 提问模板（一次说清，不要分多轮挤牙膏）

1. **请你做什么**：精确到 App / 页面 / 按钮 / 命令 / 选项；能给多个入口就给多个；
2. **为什么**：为什么必须人工，AI 为什么做不了（比如没有 adb 静默通道、需要点系统 UI、需要人眼判断）；
3. **完成后我应看到什么**：预期界面 / 日志关键字 / 状态，便于 AI 核对；
4. **风险与回退**：会改什么、能否恢复、回退命令或路径；
5. **如果现在不方便**：可暂停、换方案，或让 AI 尝试自动化（需用户同意）。

固定汇报格式（卡点类问题）沿用 `AGENTS.md`：已确认事实 → 已排除 → 最可能原因 → 需要用户做的操作 → 预期结果/风险/回退。

禁止：用连续试错代替提问、反复盲点 UI 碰运气、长时间静默跑构建/日志、把“用户已操作”当成“已验证”。

### 等待与继续

- 用户回复“已完成 / 已导入 / 已重启”后，AI **先核验状态**（`adb`/`logcat`/截图）再继续，不假设成功；
- 用户未回复前不继续改设备、不重复同类方案；
- 用户执行结果与预期不符：按卡点格式继续提问，不甩锅、不带着情绪继续试。

### 常见手动操作清单

| 场景 | 用户操作 | AI 先做 / 后做 |
| --- | --- | --- |
| 首次导入新插件 | ADHook → 插件 → 右上「导入本地插件」→ 选 zip → 确认信任 → 应用详情开启功能规则 → 强退重开宿主 | 先 `adb push` 到 Download；后抓加载日志/截图 |
| 已装插件迭代更新 | 开启「开发者模式 → 允许 ADB 推包安装」并授权后无需点手机（未开启则同上手动导入且须升 `versionCode`） | 同一私钥签名构建 → `content://com.adhook.plugin.dev` 热更新（支持同 `versionCode` 覆盖）→ 强退重开验证 |
| LSPosed 作用域 | LSPosed → 模块 → 勾选/取消目标应用 | 先核对当前 scope；后抓注入日志 |
| 强退重开宿主 | 用户手动，或授权 AI `am force-stop` + 重开 | AI 能执行时自己做 |
| 安装/更新 LSPosed、Zygisk Next、Shamiko 等 | 用户在 KernelSU/Magisk 安装、切换设置、重启 | 先查版本/配置；后验证注入与效果 |
| KernelSU App Profile / 模块 WebUI 设置 | 用户按 AI 给的精确路径操作 | AI 先给路径、选项与预期状态 |
| 登录 / 支付等业务页面验收 | 用户操作到目标页面 | AI 截图 + `logcat` 取证 |
| Root / 权限弹窗 | 用户点「允许」 | AI 说明用途与风险 |

### 设备状态变更记录

每次改设备状态（作用域、模块设置、系统设置、写入手机的文件）都必须记录并在交付报告中写明：

- 改了什么、改前状态、命令或 UI 路径；
- 是否可回退、回退命令/路径；
- 临时探针/调试构建：标注 `TEMP`，交付前回退，并在报告中确认已回退。

### 案例：加固宿主检测注入（人工操作收尾）

- 卡点：宿主 native 层检测注入，注入即自杀，纯代码层无法绕过；
- AI 负责：定位到检测读取的系统观测面（如 `/proc/self/maps`、环境属性、模块路径）；
- 交给用户的操作：在设备上调整系统/模块设置并重启（必须人工操作 + 重启）；
- 结论与限制写入宿主文档 / 交付报告，并注明回退方式。

## 2. 采集证据（只读，不改手机）

在仓库根目录运行取证脚本（需要手机已连接、目标应用在前台）：

```powershell
.\scripts\device\collect.ps1 -Package com.example.app
# macOS/Linux: ./scripts/device/collect.sh com.example.app
```

产物在 `build/evidence/<时间戳>-<包名>/`：

| 文件 | 用途 |
| --- | --- |
| `meta.txt` | 机型/Android 版本、目标版本号、进程、当前 Activity |
| `ui.xml` | `uiautomator` 的完整界面树：text / resource-id / class / bounds |
| `screenshot.png` | 当前界面截图（人工对照） |
| `logcat.txt` / `logcat-adhook.txt` | 最近日志，含 `PluginBootstrap` / `FeatureGuard` 过滤版 |

脚本**只读**：不点击、不强退、不改设置。

读 `ui.xml` 的方法：

- 搜文案：`Select-String ui.xml -Pattern '视频'`（Linux：`grep`）；
- 找到节点后看它的 `resource-id`（最稳定）、`class`、`bounds`（只用来判断“在底部第几个”，不写进代码）；
- 看父节点：底部导航通常还有 `NavigationBar`/`BottomTab` 之类的容器或稳定 id。

如果 `ui.xml` 里根本没有目标（Compose 自绘、Flutter、游戏引擎），不要硬猜：
先用截图 + `logcat` 找宿主类名，仍无法唯一确定就停下来问人。

## 3. 设计开关（一个功能 = 一个开关）

- feature id 规范：`<插件短名>-<功能>`，小写、`-` 分隔，例如 `example-video-tab`；
- 已发布的 id **不要改名**（用户配置按 id 保存）；
- 一个用户可感知的功能对应一个 `FeatureMeta`；内部有多个子行为时，用
  `FeatureGuard.registerAlias(PKG, "example-video-tab", "内部子id1", "内部子id2")` 归并到同一个开关；
- 默认值：插件功能规则统一默认关闭；`defaultEnabled` 仅为清单格式兼容，控制台不会据此自动开启；
- 描述写**用户能看到的效果和已知限制**，不写实现细节。

开关出现在哪：插件安装 → 目标应用出现在控制台（插件目标）→ 用户在应用详情页能看到
`getFeatures()` 的每一项并逐个开启。**安装后插件默认启用、作用域内 Hook 默认执行，但功能规则不会自动开启。**

## 4. 实现最小闭环

```powershell
Copy-Item -Recurse plugins\demo plugins\example
```

1. 改 `plugins/example/plugin.properties`：`id`、`name`、`entry`、`targets`、`version=0.1.0`、`versionCode=1`；
2. `src/` 包名改成 `com.adhook.hook.com.example.app`；
3. `getFeatures()` 返回你的开关（一个或多个）；
4. `install()` 里**一个开关一个 `guard.run`**；
5. 折叠用 `FeatureGuard.collapse(PKG, featureId, view)`：关闭开关时会自动恢复，不要在插件里自己判断开关。

底部 Tab 的典型写法（示意）：

```java
HookHelpers.findAndHookMethod(View.class, "onAttachedToWindow", new HookCallback() {
    @Override
    protected void afterHookedMethod(MethodHookParam param) {
        if (!(param.thisObject instanceof View)) return;
        View view = (View) param.thisObject;
        if (!isVideoTab(view)) return;                 // 依据 resource-id / 稳定文案 + 父链
        FeatureGuard.collapse(PKG, "example-video-tab", view);
    }
});
```

硬要求（与 `AGENTS.md` 一致）：不按坐标、不按短混淆名、未知结构放行、不短路 `onCreate`、
不写宿主静态字段、不持久化用户数据。

## 5. 构建

```powershell
.\build.ps1 -Plugin example
```

产物：`dist/<插件id>-<版本>.zip` 与同名 `.json`。构建会真实执行 `getFeatures()`，
抛异常、返回 null、id 重复都会直接失败。

## 6. 安装与迭代热更新

### 6.1 首次安装新插件（必须人工点一下）

新插件首次安装与发布者指纹确认（TOFU）**不能**走 ADB 自动完成（未安装过的插件调 ADB 更新会直接报 `NOT_INSTALLED`）。按 §1.5 模板一次说清，请用户手动导入：

```powershell
# AI 把签名包推到手机
adb push dist\com.example.plugin.example-0.1.0.zip /sdcard/Download/
```

```text
# 需要人做的（约 30 秒，仅首次安装或新增功能开关时需要）
ADHook → 插件 → 右上「导入本地插件」→ 选择 Download 里的 zip → 点「信任并安装」
→ 目标应用详情页：逐个打开对应功能规则
→ 强退目标应用并重开
```

### 6.2 已安装插件迭代调试（ADB 同签名热更新，免打断）

首次手动安装并信任发布者后，若用户在「ADHook → 插件 → 插件设置 → 开发者模式」下开启了「**允许 ADB 推包安装**」，后续改代码调试无需打断用户点手机，也**无需每次递增 `versionCode`**（ADB 同签名通道允许同 `versionCode` 覆盖，正式发布上架市场前再递增即可）：

```powershell
# 1) 只读检查开关状态（确认 adbInstallEnabled=true）
adb shell content call --uri content://com.adhook.plugin.dev --method status

# 2) 用同一把私钥签名构建（默认即签名，切勿加 -NoSign），获设备操作授权后推送并热更新
.\build.ps1 -Plugin example
adb push dist\com.example.plugin.example-0.1.0.zip /data/local/tmp/adhook-plugin.zip
adb shell "content write --uri content://com.adhook.plugin.dev/staging < /data/local/tmp/adhook-plugin.zip && rm -f /data/local/tmp/adhook-plugin.zip && content call --uri content://com.adhook.plugin.dev --method updatePlugin"
```

- 返回 `ok=true, code=OK`（`published=true` 表示远端 dex 已同步至 LSPosed）后，强退并重开目标宿主即可生效；
- 之前已在应用详情打开过的功能开关保存在 `AppConfig` 中会自动保留；只有**新增了新的 feature id** 时，才需提醒用户去应用详情打开新开关；
- 安全边界：仅接受 `SHELL`/`ROOT` 调用，拒绝未安装插件、未签名包及异构密钥更新。

AI 可以用 deep link 打开详情页做只读核对（这条只导航，不能授权、不能改配置）：

```powershell
adb shell am start -n com.adhook/com.adhook.ui.AppDetailActivity -e package_name com.example.app
```

## 7. 验证（分层，不要把注册当效果）

| 层 | 怎么验 | 结论含义 |
| --- | --- | --- |
| 编译 | `build.ps1` 成功 | 代码能编译、清单合法 |
| 加载 | `logcat` 出现 `[PluginBootstrap] loaded plugin <id>` | 插件在宿主进程里跑起来了 |
| 注册 | `logcat` 里 `FeatureGuard` 的 Registration states 含你的 id | Hook 安装返回成功 |
| 效果 | 截图/录屏对比：Tab 消失且其它 Tab 正常 | 真正生效 |
| 回归 | 关闭开关 → 强退重开 → Tab 回来 | 开关真的可控 |

```powershell
adb logcat -d -t 500 | Select-String -Pattern 'PluginBootstrap|FeatureGuard|example-video-tab'
adb shell screencap -p /sdcard/after.png
adb pull /sdcard/after.png .\build\evidence\after.png
```

如果加载层就没有日志：先查作用域、插件是否安装成功（安装即默认启用）、ABI/底座版本、是否强退重开，不要连续盲试。

## 8. 交付报告（固定格式）

1. **改动**：改了哪些文件、插件 id、feature id、版本号；
2. **依据**：`ui.xml` 里命中的 resource-id/文案与父链（贴关键行）；
3. **结果**：构建输出、`logcat` 关键行、前后截图路径；
4. **验证层级**：编译 / 加载 / 注册 / 效果，分别是已验、未验；
5. **未验证项与风险**：例如只在某版本验证、自绘界面不确定；
6. **设备状态变更**：改了哪些设备/系统状态、改前状态、命令或 UI 路径、是否已回退；临时探针/调试构建是否已移除；
7. 不要写"已完成"代替"未在设备上验证"。

## 9. AI 禁止清单

- 不猜包名、资源名、类名；不先反编译盲搜（先取证）；
- 不点击广告、不替用户做业务操作、不强退用户应用（除用户明确要求的验收步骤）；
- 用户未确认前不改设备状态（作用域、模块、系统设置、重启）；需要人工操作的按 §1.5 提问并等待；
- 不改宿主数据/配置，不写宿主静态字段，不短路 `onCreate`；
- 不在插件之间共享代码（每个 `src/` 独立编译）；不动其它 `plugins/` 目录；
- 不提交 `keys/`、`dist/`、`*.pem`；
- 不把未运行过的验证写成"通过"。

## 10. 一句话流程

```text
读需求 → 复述验收标准 → 取证(collect) → 设计开关 → 复制 demo 写最小实现
→ build -Plugin → 首次安装：adb push + 人工导入并开启功能规则（后续改代码：走 ADB 同签名热更新免手动导入）
→ 强退重开 → logcat/截图验证 → 关闭开关回归 → 按固定格式交付
（遇到卡点或必须人工操作：按 §1.5 停下提问，用户完成后先核验再继续）
```
