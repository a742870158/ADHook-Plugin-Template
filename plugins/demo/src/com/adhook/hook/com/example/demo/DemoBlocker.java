package com.adhook.hook.com.example.demo;

import android.view.View;

import com.adhook.core.FeatureGuard;
import com.adhook.core.HookRegistration;
import com.adhook.core.AdHookLog;
import com.adhook.runtime.HookCallback;
import com.adhook.runtime.HookHelpers;

/**
 * 具体拦截实现。每个方法只服务一个 feature，失败只影响自己。
 *
 * <p>这里的写法是「资源/视图层」示例：钩住 View 挂载，在首次绘制前折叠广告容器。
 * 真实适配优先顺序是：标准 SDK → 资源/视图 → 协议/数据 → 唯一指纹，不要一上来就盲搜类名。</p>
 */
public final class DemoBlocker {

    private static final String TAG = "DemoBlocker";

    private DemoBlocker() { }

    /** feature: demo-ad-block —— 折叠示例广告容器。 */
    static void installAd(ClassLoader classLoader) {
        FeatureGuard.track(DemoHook.PKG, "demo-ad-block");
        HookHelpers.findAndHookMethod(View.class, "onAttachedToWindow", new HookCallback() {
            @Override
            protected void afterHookedMethod(MethodHookParam param) {
                if (!(param.thisObject instanceof View)) return;
                View view = (View) param.thisObject;
                String name = resourceEntryName(view);
                if (name == null || !name.contains("demo_ad_container")) return;
                // FeatureGuard 自己会查该 feature 的内存开关；关闭时自动恢复，不用插件再判断。
                FeatureGuard.collapse(DemoHook.PKG, "demo-ad-block", view);
            }
        });
    }

    /**
     * feature: demo-disturb-off —— 宿主更新弹窗。
     *
     * <p>正常业务方法用 {@link HookRegistration}（保留参数、优先级、feature 归属与异常语义）；
     * 类不存在时抛异常并被 guard 记为 FAILED，下次进程启动可重试，不要静默吞掉整个安装。</p>
     */
    static void installDisturb(ClassLoader classLoader) {
        FeatureGuard.track(DemoHook.PKG, "demo-disturb-off");
        HookRegistration.findAndHookMethod("com.example.app.update.UpdateDialog", classLoader, "show",
                new HookCallback() {
                    @Override
                    protected void beforeHookedMethod(MethodHookParam param) {
                        // 只跳过已知的「强更」提示；未知弹窗放行，不按文案关键词乱杀。
                        Object dialog = param.thisObject;
                        if (dialog == null) return;
                        param.setResult(null);
                    }
                });
    }

    /** 资源名只用于匹配，不作为跨版本身份；取不到就放行。 */
    private static String resourceEntryName(View view) {
        try {
            if (view.getId() == View.NO_ID || view.getResources() == null) return null;
            return view.getResources().getResourceEntryName(view.getId());
        } catch (Throwable ignored) {
            return null;
        }
    }
}
