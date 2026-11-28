# ADHook 插件开发规则（给 AI / 给人看）

本文件是本仓库的开发约束。改代码前先读它；与 `README.md` 冲突时以本文件为准。

## 接到需求时的执行顺序

一句话需求（例如"把 xxx 的视频 Tab 去掉"）按 [docs/AI_WORKFLOW.md](docs/AI_WORKFLOW.md) 执行：
复述验收标准 → 设备取证（`scripts/device/collect.*`）→ 设计 feature 开关 → 最小实现 → 单包构建
→ 人工导入 + 强退重开 → 分层验证 → 固定格式交付。

不要跳过取证直接写匹配；不要把"注册成功"当"已生效"；安装步骤需要用户点一下（没有 adb 静默安装通道）。

## 仓库形态：一仓多包

- 每个插件是 `plugins/<目录>/` 下的一个独立项目，**有自己的 `plugin.properties`、`README.md` 和 `src/`**。README 会在控制台插件详情展示，构建时入包为 `assets/README.md`；一仓多包时不要共用仓库根 README。
- 全仓共用 `tools/`（打包工具链）、`sdk/`（插件 API）、`keys/`（**一份发布者密钥**）。
- **插件之间不能互相 import**：每个插件的 `src/` 是独立编译根。公共逻辑要么复制，要么把它变成底座 ABI 能力。
- 每个插件独立版本号；改哪个插件就只递增哪个插件的 `version`/`versionCode`。
- 构建全部：`./build.ps1` / `./build.sh`；构建单个：`./build.ps1 -Plugin <目录名>` / `./build.sh <目录名>`。
- `scripts/check-plugins.py` 会校验插件 id 与宿主包全仓唯一——同一个宿主包只能由一个插件接管。

## 平台事实

- 目标：Android 12（API 31）及以上，LSPosed API 101，插件字节码 Java 17。
- 底座 ADHook 只提供通用能力（广告联盟 SDK 拦截、声明式折叠、拾取器）和插件运行时；**所有宿主深度适配都在插件里**。
- 插件运行时只把 `classes.dex` 和路由快照发布给宿主进程：`assets/**` 会随插件保存，但**不会出现在宿主进程里**，入口不能读 assets。
- 插件在宿主进程内运行，拥有该进程的完整反射能力；`plugin-api` 白名单只是链接契约，不是安全沙箱。用了白名单之外的底座内部类，升级底座就可能崩。
- 一个宿主包同时只能由一个插件占用；安装插件不等于勾选 LSPosed 作用域。作用域内通用 Hook 默认执行，宿主数据默认按调用者自有包授权；插件安装后默认启用，但插件功能规则默认关闭，需在应用详情逐个手动开启。
- 改动（安装/更新/卸载）只在宿主**下次进程启动**时生效，必须提示强退重开。

## 硬约束（违反会 review 不通过）

1. **不做静默安装期动作**：加载阶段不写宿主静态业务字段、不持久化用户数据、不改宿主配置。
2. **不短路生命周期**：不得在 `onCreate` 前跳过 `super.onCreate()`；必须退出时在正常生命周期后确认安全去向，未知任务根/异常/路由失败一律放行。
3. **一个 feature 一个 `guard.run`**：共享注册不能锁在某个子开关上；注册用的 feature id 必须是 `getFeatures()` 声明过的 id，否则单个开关关不掉它。
4. **不靠混淆名**：禁止临时短类名、无语义单字母/随机成员、字段位置、编译期资源整数、first-match 猜测身份。优先标准 SDK → 资源/文本（`getIdentifier` 后复验）→ 协议/数据 → 唯一指纹。
5. **未知结构放行**：多候选、反射不完整、预算耗尽时放行原方法，不清空任意列表、不按关键词乱杀。
6. **失败可重试、成功才去重**：缺类/安装失败允许下次重试；只在 Method/Constructor 真正安装成功后才登记去重。
7. **注册成功 ≠ 拦截成功**：`run/track/OK` 只表示注册返回；统计命中只记真正完成的动作（折叠、改写、短路）。
8. **View 归属**：折叠按 owner 释放，不能弱引用缓存反过来强留 View/Activity/广告实例。
9. **主线程不做重活**：不在主线程做同步 IPC、完整配置解析或同步读盘。
10. **不提交私钥**：`keys/`、`*.pem`、`dist/` 都不入库。

## 代码约定

- Java 17，包名镜像宿主：`com.adhook.hook.<宿主包>`；入口类实现 `com.adhook.core.HostHook`。
- 编译期只允许 `plugin-api` 与 `android.jar`：`com.adhook.config.*`、`com.adhook.core.*`、`com.adhook.runtime.*`、`com.adhook.sdk.*`、`com.adhook.hook.support.*`。
- 入口 `getFeatures()` **只返回目录**，不要在里面注册 Hook 或做 IO——构建期会被真实执行一次。若必须调用 `FeatureGuard` 等底座实现类注册别名，构建时要额外传 `--feature-classpath`（本仓库示例不需要）。
- 业务方法用 `HookRegistration`（保留参数、优先级、feature 归属、异常语义）；解壳/生命周期/回收等观察用 raw 的 `HookHelpers`/`HookBridge`。
- 每个功能一个类或一个方法，失败只影响自己；日志走 `AdHookLog`，不要 `System.out`。
- 命名表达业务含义；中文注释说明「为什么」，不写「做了什么」的废话。

## 构建与验证

首次使用（本机没有 JDK/SDK）先跑一次环境安装：`.\scripts\install-env.ps1 -AcceptAndroidLicenses`
（macOS/Linux：`./scripts/install-env.sh`）。它把 JDK 与 Android SDK（Windows 还含便携 Python）
装进 `~/ADHookDev` 一个目录，之后仓库脚本会自动发现，不写系统 PATH。

```powershell
.\scripts\check-env.ps1     # 环境自检：Python/JDK/Android SDK/插件 SDK，+ adb 设备（可选）
.\build.ps1                 # 全部插件：校验 SDK → 预检清单 → 密钥（首次）→ 构建 → 验签
.\build.ps1 -Plugin demo    # 只构建一个
.\build.ps1 -List           # 列出插件
.\build.ps1 -NoSign         # 只编译不签名（一次性密钥生成清单），产物不能发布
```

- 构建即使不签名也要求 `--private-key`：清单的 `publisher.keyId/publicKey` 由私钥推导，`-NoSign` 只是不写 `META-INF/plugin.sig`。
- 构建会真实执行 `getFeatures()`；抛异常、返回 null、id 重复或非法都会失败。
- `dist/<id>-<version>.zip` 与同名 `.json` 必须成对存在，商店索引靠 json 校验清单与哈希。
- 验证分层，不要混为一谈：编译通过 < 注册成功 < 真机加载 < 实际拦截效果。交付时分别说明。

## 发布

1. 只递增被修改插件的 `version` 与 `versionCode`；同版本重发不同字节会被商店拒绝。
2. zip 与 json 一起上传；本仓所有插件共用一个发布者身份，**不要**给单个插件单独换 key。
3. 不覆盖已发布的版本/资产；失败时保留旧版本，不上传旧包冒充新版本。

## 拿到新宿主时的工作顺序

1. 先取证：装到设备，`adb logcat` / 运行界面确认包名、进程、资源名、文案、类名，不要先反编译盲搜。
2. 复制 `plugins/demo`，改 properties 与包名，写最小可运行版本：一个 feature + 一个 `guard.run` + 一个匹配点。
3. 真机强退重开验证加载与开关是否生效。
4. 再逐步加功能，每加一个都独立开关、独立验证。
5. 最后更新 `plugin.properties` 的描述与 `changelog`，升级该插件的版本号。
