package com.adhook.hook.com.example.two;

import com.adhook.config.model.FeatureMeta;
import com.adhook.core.FeatureGuard;
import com.adhook.core.HostHook;
import com.adhook.core.AdHookLog;
import com.adhook.runtime.HostContext;
import com.adhook.sdk.UniversalSdkBlocker;

import java.util.List;

/**
 * 第二个示例插件：演示一仓多包时，每个插件都是独立入口、独立功能目录、独立版本号。
 *
 * <p>它只接入底座通用 SDK 拦截，并给一个占位 feature；把这个文件当作新插件的起点。
 * 仓库里的所有插件共用同一份 tools/、sdk/ 与发布者密钥，但编译与打包互不影响。</p>
 */
public class SecondHook implements HostHook {

    static final String PKG = "com.example.two";

    @Override
    public boolean supports(String packageName) {
        return PKG.equals(packageName);
    }

    @Override
    public String getPackageName() {
        return PKG;
    }

    @Override
    public String getAppName() {
        return "第二个示例应用";
    }

    @Override
    public List<FeatureMeta> getFeatures() {
        return List.of(
                new FeatureMeta("demo-two-base", "通用广告联盟拦截",
                        "只接入底座通用 SDK 拦截；宿主专有功能从这里继续加")
        );
    }

    @Override
    public void install(HostContext host) throws Throwable {
        AdHookLog.i("[SecondHook] load " + host.packageName + " process=" + host.processName);
        ClassLoader classLoader = host.classLoader;
        if (classLoader == null) return;

        UniversalSdkBlocker.install(classLoader);

        FeatureGuard guard = new FeatureGuard(PKG);
        // 占位：真正写功能时替换成你的 Blocker。feature id 必须与 getFeatures() 声明的一致。
        guard.run("demo-two-base", () -> AdHookLog.i("[SecondHook] demo-two-base registered"));
        guard.logSummary();
    }
}
