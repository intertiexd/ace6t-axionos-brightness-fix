package de.robv.android.xposed;

import java.lang.reflect.Member;

/**
 * Compile-only stub of the LSPosed/Xposed API. NEVER packaged into classes.dex.
 */
public final class XposedBridge {

    private XposedBridge() {
    }

    public static void log(String text) {
    }

    public static void log(Throwable t) {
    }

    /**
     * Hooks an already resolved method or constructor.
     *
     * @param hookMethod the method/constructor to hook
     * @param callback   the callback invoked before/after the original method
     * @return an {@link XC_MethodHook.Unhook} handle that can be used to remove the hook
     */
    public static XC_MethodHook.Unhook hookMethod(Member hookMethod, XC_MethodHook callback) {
        return null;
    }
}
