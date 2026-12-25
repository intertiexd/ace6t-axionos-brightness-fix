package de.robv.android.xposed;

import java.lang.reflect.Member;

/**
 * Compile-only stub of the LSPosed/Xposed API. NEVER packaged into classes.dex.
 */
public abstract class XC_MethodHook {

    public static final class MethodHookParam {
        public Member method;
        public Object thisObject;
        public Object[] args;

        private Object result;
        private Throwable throwable;

        public Object getResult() {
            return result;
        }

        public void setResult(Object result) {
            this.result = result;
        }

        public Throwable getThrowable() {
            return throwable;
        }

        public void setThrowable(Throwable throwable) {
            this.throwable = throwable;
        }
    }

    /**
     * Called before the hooked method runs. Call {@link MethodHookParam#setResult(Object)} to
     * skip the original method body entirely.
     */
    protected void beforeHookedMethod(MethodHookParam param) throws Throwable {
    }

    /**
     * Called after the hooked method ran. Only invoked when the original method was not skipped
     * via {@link MethodHookParam#setResult(Object)} in {@link #beforeHookedMethod}.
     */
    protected void afterHookedMethod(MethodHookParam param) throws Throwable {
    }

    /** Handle returned by hooking calls; needed so callers compile cleanly. */
    public static class Unhook {
        public void unhook() {}

        private Unhook() {
        }
    }
}
