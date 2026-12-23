package de.robv.android.xposed.callbacks;

/**
 * Compile-only stub of the LSPosed/Xposed API. NEVER packaged into classes.dex.
 */
public abstract class XC_LoadPackage {

    public static final class LoadPackageParam {
        public String packageName;
        public String processName;
        public ClassLoader classLoader;
    }
}
