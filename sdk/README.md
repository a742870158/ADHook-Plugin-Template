# 插件 SDK（ABI 1）

`adhook-plugin-api-1.jar` 是底座 ADHook 发布的**插件 API 签名面**：插件编译期只能链接这里的类，
运行时这些类由宿主进程里的底座提供。它不是完整底座，不要把它当实现库读。

## 里面有什么

- `com/adhook/core/IAppHook.class`、`FeatureGuard`、`HookRegistration`、`XLog` 等入口
- `com/adhook/runtime/HookBridge`、`HookHelpers`、`HookCallback`、`HostContext` 等 Hook 原语
- `com/adhook/sdk/UniversalSdkBlocker` 等通用拦截器
- `com/adhook/config/model/FeatureMeta` 等清单模型

用 `jar tf sdk/adhook-plugin-api-1.jar` 可以看全部（ABI 1 共 54 个平台类）。

## 校验

`sdk/sdk.json` 记录了 ABI、大小与 sha256；`build.ps1` / `build.sh` 与 CI 都会校验，
不匹配直接失败。手工核对：

```powershell
(Get-FileHash .\sdk\adhook-plugin-api-1.jar -Algorithm SHA256).Hash.ToLower()
Get-Content .\sdk\sdk.json
```

## 如何更新到新版本

1. 从底座仓库 `module/build/plugin-sdk/adhook-plugin-api-<abi>.jar` 取得新 jar；
2. 覆盖 `sdk/adhook-plugin-api-1.jar`（ABI 提升时文件名与 `plugin.properties` 的 abi 一起改）；
3. 用 `Get-FileHash` / `sha256sum` 算出新 sha256，更新 `sdk/sdk.json` 的 `abi`、`size`、`sha256`、`producedBy`；
4. 重新 `./build.ps1`，确认能编译通过。

不要用自己编译的底座 jar 冒充官方 SDK：ABI 不匹配时插件在设备上会被拒绝加载（fail-open，功能不生效）。
