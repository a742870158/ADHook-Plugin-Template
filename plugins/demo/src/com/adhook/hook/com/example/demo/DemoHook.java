package com.adhook.hook.com.example.demo;

import com.adhook.config.model.FeatureMeta;
import com.adhook.core.FeatureGuard;
import com.adhook.core.IAppHook;
import com.adhook.core.XLog;
import com.adhook.runtime.HostContext;
import com.adhook.sdk.UniversalSdkBlocker;

import java.util.List;

/**
 * 插件入口。改这里开始适配你自己的宿主。
 *
 * <p>生命周期：宿主进程启动 → 底座按包名找到本插件 → new 实例 → getFeatures() → handleLoadPackage()。
 * 若宿主是多进程且只想在部分进程生效，把进程名写进 plugin.properties 的 targets 里。</p>
 *
 * <p>两条硬规则：</p>
 * <ol>
 *   <li>每个 feature 用独立的 {@code guard.run(...)} 注册，不要用一个开关串起所有功能；</li>
 *   <li>注册时用的 feature id 必须是清单里声明过的 id（见 {@link #getFeatures()}），
 *       否则该注册只受总 Hook 开关控制，单个开关关不掉它。</li>
 * </ol>
 */
public class DemoHook implements IAppHook {

    /** 目标宿主包名：与 plugin.properties 的 targets 保持一致。 */
    static final String PKG = "com.example.demo";

    private static final String TAG = "[DemoHook] ";

    @Override
    public boolean canHandle(String packageName) {
        return PKG.equals(packageName);
    }

    @Override
    public String getPackageName() {
        return PKG;
    }

    @Override
    public String getAppName() {
        return "示例应用";
    }

    /**
     * 插件自带的功能目录：控制台的应用详情页按这里生成开关。
     * 构建时会被反射提取进 plugin.json，所以不要在这个方法里做任何有副作用的操作。
     */
    @Override
    public List<FeatureMeta> getFeatures() {
        return List.of(
                new FeatureMeta("demo-ad-block", "示例广告折叠",
                        "折叠资源名包含 demo_ad_container 的广告容器；未知结构放行"),
                new FeatureMeta("demo-disturb-off", "示例打扰收敛",
                        "宿主更新弹窗存在时跳过提示；类不存在时保持原行为")
        );
    }

    @Override
    public void handleLoadPackage(HostContext lpparam) throws Throwable {
        ClassLoader classLoader = lpparam.classLoader;
        XLog.i(TAG + "load " + lpparam.packageName + " process=" + lpparam.processName);
        if (classLoader == null) return;

        // 1) 通用广告联盟拦截（穿山甲/优量汇/快手等）：底座通用能力，按总 Hook 开关生效。
        UniversalSdkBlocker.install(classLoader);

        // 2) 宿主专有功能：一个 feature 一个 guard.run，互不连带。
        FeatureGuard guard = new FeatureGuard(PKG);
        guard.run("demo-ad-block", () -> DemoBlocker.installAd(classLoader));
        guard.run("demo-disturb-off", () -> DemoBlocker.installDisturb(classLoader));

        // 只打印注册状态，不代表命中；真实拦截在 DemoBlocker 里按实际动作计数。
        guard.logSummary();
    }
}
