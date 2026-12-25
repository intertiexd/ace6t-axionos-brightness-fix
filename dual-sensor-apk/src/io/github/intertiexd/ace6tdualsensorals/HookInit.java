package io.github.intertiexd.ace6tdualsensorals;

import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.os.Handler;
import android.os.SystemClock;

import java.lang.ref.WeakReference;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.List;
import java.util.Map;
import java.util.WeakHashMap;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.callbacks.XC_LoadPackage;

/**
 * Ace 6T Dual-Sensor ALS - v2.0.0 (LSPosed / Vector, zero-Gradle build).
 *
 * <p><b>Problem.</b> The OnePlus Ace 6T / 15R ships two ambient light sensors: the classic
 * front ALS that Android auto-brightness reads, and a rear sensor ({@code stk37600}, vendor
 * type {@code qti.sensor.light_rear} = 33171055) that {@code AutomaticBrightnessController}
 * ignores. In real-world use (phone lying on a desk, held with the rear facing a window or a
 * lamp) the front sensor reads very low while the true ambient is much brighter, so
 * auto-brightness settles far too dim.
 *
 * <p><b>Strategy - entirely non-invasive.</b> Nothing is replaced; {@code XC_MethodReplacement}
 * is never used. Both hooks are {@link XC_MethodHook}s that let the original AxionOS /
 * AOSP {@code AutomaticBrightnessController} run untouched:
 * <ol>
 *   <li>{@code setLightSensorEnabled(boolean)} - {@code afterHookedMethod} only. When the
 *       controller enables its light sensor we mirror that state onto the rear ALS: look the
 *       rear sensor up once, register our own {@link SensorEventListener} on the
 *       <em>exact same</em> {@code mHandler} Looper as the front ALS, and unregister it again
 *       when the controller disables its own sensor.</li>
 *   <li>{@code handleLightSensorEvent(long, float)} - {@code beforeHookedMethod} only, and it
 *       merely rewrites {@code args[1]} (the lux value) when the rear sensor has measured more
 *       light than the front one. The original body then performs the entire brightness
 *       computation with the fused value.</li>
 * </ol>
 * Rear events are fed back into the same {@code handleLightSensorEvent(long, float)} method,
 * so every downstream stage of the stock pipeline (brightness mapping, doze/battery saver
 * scaling, smoothing, display mode, logging) is reused verbatim instead of being duplicated.
 * A re-entrancy flag ({@link ControllerState#inRearInjection}) guarantees the injected event
 * is never fused onto itself.
 *
 * <p><b>Dark-room safety.</b> The rear sensor is only ever allowed to raise the reported lux
 * while the front sensor reads at least {@link #FRONT_FLOOR_LUX} lux, and only while the
 * front reading is itself valid. Below that floor the front sensor is trusted exclusively,
 * which keeps minimum brightness behaviour and bedtime dimming exactly as stock.
 *
 * <p><b>Failure policy.</b> Every reflected method and field is signature-verified before any
 * hook is installed; on any mismatch the module aborts cleanly with a single log line and
 * leaves the system completely untouched. Devices without the rear ALS simply see
 * "Rear ALS not present on this device" and keep stock behaviour. Runtime failures are caught
 * in every hook, listener and injection point, and error logging is rate-limited
 * ({@link #MAX_ERROR_LOGS}) so logcat can never be flooded.
 */
public final class HookInit implements IXposedHookLoadPackage {

    private static final String TAG = "[Ace6TDualSensorALS]";
    private static final String VERSION = "2.1.0";

    /** {@code qti.sensor.light_rear} - the stk37600 rear ambient light sensor type. */
    private static final int REAR_LIGHT_SENSOR_TYPE = 33171055;

    /** 250 ms = 4 Hz. Plenty for ambient light, negligible power cost. */
    private static final int REAR_SAMPLING_PERIOD_US = 250_000;

    /**
     * Dark-room / bedroom safety guard: the rear sensor is ignored while the front ALS reads
     * less than this, so night-time dimming stays purely front-sensor driven.
     */
    private static final float FRONT_FLOOR_LUX = 50.0f;

    /**
     * Rear/front fusion ramp. The rear sensor only starts contributing above
     * {@link #REAR_BLEND_START_LUX} lux and reaches full weight at
     * {@link #REAR_BLEND_FULL_LUX} lux, so indoor readings blend instead of snapping to a
     * hard {@code max()} jump.
     */
    private static final float REAR_BLEND_START_LUX = 1500.0f;
    private static final float REAR_BLEND_FULL_LUX = 5000.0f;

    /** Sanity clamp for bogus rear readings. */
    private static final float MAX_SANE_LUX = 100_000.0f;

    /** Minimum spacing between two injected rear-driven brightness updates. */
    private static final long MIN_REAR_INJECT_INTERVAL_MS = 200L;

    /** Maximum number of runtime error reports that are ever logged. */
    private static final int MAX_ERROR_LOGS = 5;

    /** Maximum number of successful "boost" log lines that are ever logged. */
    private static final int MAX_BOOST_LOGS = 3;

    private static final AtomicInteger ERROR_LOG_COUNT = new AtomicInteger();
    private static final AtomicInteger BOOST_LOG_COUNT = new AtomicInteger();

    /** Guards against a double hook if handleLoadPackage runs more than once. */
    private static final AtomicBoolean HOOK_INSTALLED = new AtomicBoolean(false);

    private static volatile boolean ready;
    private static final long STALE_MS = 10_000L;
    private static final long MAX_FORWARD_SKEW_MS = 1_000L;
    /** All access to {@link #STATES} must hold this monitor. */
    private static final Object STATE_LOCK = new Object();

    /**
     * Per-{@code AutomaticBrightnessController} state. Weak keys: when the controller is
     * garbage collected its state disappears with it.
     */
    private static final Map<Object, ControllerState> STATES = new WeakHashMap<>();

    // ------------------------------------------------------------------
    // Signature-verified reflection targets (populated once, then read-only)
    // ------------------------------------------------------------------
    private static volatile Method sSetLightSensorEnabledMethod;
    private static volatile Method sHandleLightSensorEventMethod;
    private static volatile Field sSensorManagerField;
    private static volatile Field sHandlerField;
    private static volatile Field sLightSensorEnabledField;

    // ------------------------------------------------------------------
    // Per-controller bookkeeping
    // ------------------------------------------------------------------
    private static final class ControllerState {
        boolean active;
        long frontMs = -1;
        long rearNs = -1;

        void expire(long now) {
            if (frontMs >= 0 && now - frontMs >= STALE_MS) hasFront = false;
            if (rearNs >= 0 && now - TimeUnit.NANOSECONDS.toMillis(rearNs) >= STALE_MS) {
                rearWindowCount = rearWindowIdx = 0;
                hasRear = false;
            }
        }

        boolean rearRegistered;
        Sensor rearSensor;
        SensorEventListener rearListener;
        boolean hasFront;
        boolean hasRear;
        float lastFrontLux;
        float lastRearLux;
        long lastPushedTimeMs;
        long lastRearInjectMs;
        boolean inRearInjection;
        boolean rearWasDriving;
        boolean rearLookupDone;

        /** Last three raw rear samples: median-of-3 rejects single-frame lux glitches. */
        final float[] rearWindow = new float[3];
        int rearWindowCount;
        int rearWindowIdx;

        void resetSamples() {
            frontMs = rearNs = -1;
            hasFront = false;
            hasRear = false;
            lastFrontLux = 0f;
            lastRearLux = 0f;
            lastPushedTimeMs = 0L;
            lastRearInjectMs = 0L;
            rearWasDriving = false;
            rearWindowCount = 0;
            rearWindowIdx = 0;
        }
    }

    @Override
    public void handleLoadPackage(XC_LoadPackage.LoadPackageParam lpparam) throws Throwable {
        if (lpparam == null || !"android".equals(lpparam.packageName)) {
            return;
        }
        if (!HOOK_INSTALLED.compareAndSet(false, true)) {
            return;
        }

        // Require the verified display signal. Older modules only publish the legacy flag.
        if (!"1".equals(getSystemProperty("ace6t.brightness_fix.ready", ""))) {
            log("display configuration not ready, skipping hooks");
            return;
        }

        XC_MethodHook.Unhook first = null;
        try {
            Class<?> abcClass = Class.forName(
                    "com.android.server.display.AutomaticBrightnessController",
                    false,
                    lpparam.classLoader);

            if (!resolveTargets(abcClass)) {
                return;
            }

            Method setLightSensorEnabled = sSetLightSensorEnabledMethod;
            Method handleLightSensorEvent = sHandleLightSensorEventMethod;
            if (setLightSensorEnabled == null || handleLightSensorEvent == null) {
                return;
            }

            first = XposedBridge.hookMethod(setLightSensorEnabled, new XC_MethodHook() {
                @Override
                protected void afterHookedMethod(MethodHookParam param) throws Throwable {
                    try {
                        if (ready) onSetLightSensorEnabled(param.thisObject);
                    } catch (Throwable t) {
                        logError("setLightSensorEnabled.after", t);
                    }
                }
            });

            if (first == null) throw new IllegalStateException("missing enable hook");
            XC_MethodHook.Unhook second = XposedBridge.hookMethod(handleLightSensorEvent, new XC_MethodHook() {
                @Override
                protected void beforeHookedMethod(MethodHookParam param) throws Throwable {
                    try {
                        if (ready) onHandleLightSensorEvent(param);
                    } catch (Throwable t) {
                        logError("handleLightSensorEvent.before", t);
                    }
                }
            });

            if (second == null) throw new IllegalStateException("missing event hook");
            ready = true;
            log("v" + VERSION + " hooked AutomaticBrightnessController");
        } catch (Throwable t) {
            if (!ready && first != null) {
                try { first.unhook(); } catch (Throwable cleanup) { logError("unhook", cleanup); }
            }
            logError("handleLoadPackage", t);
        }
    }

    // ------------------------------------------------------------------
    // Reflection resolution + strict signature verification
    // ------------------------------------------------------------------

    /**
     * Resolves and verifies every reflection target. Returns {@code true} only when all five
     * members exist with exactly the expected signatures; otherwise logs one line and returns
     * {@code false} so that no hook is ever installed against an unexpected build.
     */
    private static boolean resolveTargets(Class<?> abcClass) {
        Method setEnabled;
        try {
            setEnabled = abcClass.getDeclaredMethod("setLightSensorEnabled", boolean.class);
        } catch (Throwable t) {
            log("aborting: setLightSensorEnabled(boolean) not found - " + t);
            return false;
        }
        if (setEnabled.getReturnType() != boolean.class) {
            log("aborting: setLightSensorEnabled return type is "
                    + setEnabled.getReturnType().getName() + ", expected boolean");
            return false;
        }

        Method handleEvent;
        try {
            handleEvent = abcClass.getDeclaredMethod(
                    "handleLightSensorEvent", long.class, float.class);
        } catch (Throwable t) {
            log("aborting: handleLightSensorEvent(long, float) not found - " + t);
            return false;
        }
        if (handleEvent.getReturnType() != void.class) {
            log("aborting: handleLightSensorEvent return type is "
                    + handleEvent.getReturnType().getName() + ", expected void");
            return false;
        }
        handleEvent.setAccessible(true);

        Field sensorManagerField;
        try {
            sensorManagerField = abcClass.getDeclaredField("mSensorManager");
        } catch (Throwable t) {
            log("aborting: field mSensorManager not found - " + t);
            return false;
        }
        if (!SensorManager.class.isAssignableFrom(sensorManagerField.getType())) {
            log("aborting: mSensorManager type is "
                    + sensorManagerField.getType().getName() + ", expected SensorManager");
            return false;
        }
        sensorManagerField.setAccessible(true);

        Field handlerField;
        try {
            handlerField = abcClass.getDeclaredField("mHandler");
        } catch (Throwable t) {
            log("aborting: field mHandler not found - " + t);
            return false;
        }
        if (!Handler.class.isAssignableFrom(handlerField.getType())) {
            log("aborting: mHandler type is "
                    + handlerField.getType().getName() + ", expected Handler");
            return false;
        }
        handlerField.setAccessible(true);

        Field lightSensorEnabledField;
        try {
            lightSensorEnabledField = abcClass.getDeclaredField("mLightSensorEnabled");
        } catch (Throwable t) {
            log("aborting: field mLightSensorEnabled not found - " + t);
            return false;
        }
        if (lightSensorEnabledField.getType() != boolean.class) {
            log("aborting: mLightSensorEnabled type is "
                    + lightSensorEnabledField.getType().getName() + ", expected boolean");
            return false;
        }
        lightSensorEnabledField.setAccessible(true);

        sSetLightSensorEnabledMethod = setEnabled;
        sHandleLightSensorEventMethod = handleEvent;
        sSensorManagerField = sensorManagerField;
        sHandlerField = handlerField;
        sLightSensorEnabledField = lightSensorEnabledField;
        return true;
    }

    // ------------------------------------------------------------------
    // Hook 1: setLightSensorEnabled(boolean) -> mirror the rear ALS
    // ------------------------------------------------------------------

    private static void onSetLightSensorEnabled(Object abc) {
        if (abc == null) {
            return;
        }
        Field enabledField = sLightSensorEnabledField;
        if (enabledField == null) {
            return;
        }
        boolean enabled;
        try {
            enabled = enabledField.getBoolean(abc);
        } catch (Throwable t) {
            logError("read mLightSensorEnabled", t);
            return;
        }
        ControllerState state = getOrCreateState(abc);
        if (state == null) {
            return;
        }
        if (enabled) {
            enableRear(abc, state);
        } else {
            disableRear(abc, state);
        }
    }

    private static void enableRear(Object abc, ControllerState state) {
        SensorManager sm = sensorManagerOf(abc);
        if (sm == null) {
            return;
        }

        if (!state.rearLookupDone) {
            state.rearSensor = findRearLightSensor(sm);
            state.rearLookupDone = true;
            if (state.rearSensor != null) {
                log("Rear ALS found: " + state.rearSensor.getName()
                        + " (type=" + state.rearSensor.getType() + ")");
            } else {
                log("Rear ALS not present on this device");
            }
        }

        if (state.rearSensor == null || state.active) return;
        if (state.rearRegistered) {
            disableRear(abc, state);
            if (state.rearRegistered) return;
        }
        state.resetSamples();
        // One listener per session so queued callbacks cannot enter a later session.
        state.rearListener = new RearAlsListener(new WeakReference<>(abc), state, sm);

        Handler handler = handlerOf(abc);
        if (handler == null) {
            // Without mHandler we would land on the wrong Looper thread; do nothing instead.
            log("rear ALS not registered: mHandler is null");
            return;
        }

        boolean registered = sm.registerListener(
                state.rearListener, state.rearSensor, REAR_SAMPLING_PERIOD_US, handler);
        state.active = state.rearRegistered = registered;
        if (!registered) {
            log("WARN registerListener(rear ALS) returned false");
        }
    }

    private static void disableRear(Object abc, ControllerState state) {
        state.active = false;
        state.resetSamples();
        if (!state.rearRegistered) return;
        SensorManager sm = sensorManagerOf(abc);
        if (sm == null) return;
        // Keep the handle for retry if unregister throws.
        sm.unregisterListener(state.rearListener);
        state.rearRegistered = false;
        state.rearListener = null;
    }

    private static void onHandleLightSensorEvent(XC_MethodHook.MethodHookParam param) {
        Object abc = param.thisObject;
        if (abc == null) {
            return;
        }
        ControllerState state = getState(abc);
        if (state == null || !state.active) {
            return;
        }
        if (state.inRearInjection) {
            // We are inside our own rear-driven injection: never fuse onto ourselves.
            return;
        }

        Object[] args = param.args;
        if (args == null || args.length < 2) {
            return;
        }
        if (!(args[0] instanceof Long) || !(args[1] instanceof Float)) {
            return;
        }

        long timeMs = (Long) args[0];
        float frontLux = (Float) args[1];
        if (!Float.isFinite(frontLux) || frontLux < 0f) {
            return;
        }

        long now = SystemClock.elapsedRealtime();
        state.expire(now);
        // AmbientLightRingBuffer requires non-decreasing timestamps; always clamp and
        // advance lastPushedTimeMs even if this sample is rejected for fusion so a later
        // sample can never move backwards behind what already reached the controller.
        long fixedTime = Math.max(timeMs, state.lastPushedTimeMs);
        if (fixedTime != timeMs) {
            args[0] = Long.valueOf(fixedTime);
        }
        state.lastPushedTimeMs = fixedTime;

        if (timeMs < state.frontMs || now - timeMs >= STALE_MS || timeMs > now + MAX_FORWARD_SKEW_MS) {
            return;
        }
        state.frontMs = timeMs;
        state.lastFrontLux = frontLux;
        state.hasFront = true;

        if (state.hasRear && frontLux >= FRONT_FLOOR_LUX) {
            float fusedLux = computeFusedLux(frontLux, state.lastRearLux);
            boolean drivingNow = fusedLux > frontLux;
            if (drivingNow) {
                args[1] = Float.valueOf(fusedLux);
                maybeLogBoost("front-event", frontLux, fusedLux, timeMs);
            }
            state.rearWasDriving = drivingNow;
        } else {
            state.rearWasDriving = false;
        }
    }

    // ------------------------------------------------------------------
    // Lux fusion + rear spike filtering
    // ------------------------------------------------------------------

    /**
     * Blends the rear reading onto the front reading. Below {@link #FRONT_FLOOR_LUX} the
     * front sensor is trusted exclusively (dark-room safety); between
     * {@link #REAR_BLEND_START_LUX} and {@link #REAR_BLEND_FULL_LUX} the rear sensor fades in
     * linearly; above that it takes full weight.
     */
    private static float computeFusedLux(float frontLux, float rearLux) {
        if (frontLux < FRONT_FLOOR_LUX
                || rearLux <= frontLux
                || rearLux <= REAR_BLEND_START_LUX) {
            return frontLux;
        }
        float w = (rearLux - REAR_BLEND_START_LUX)
                / (REAR_BLEND_FULL_LUX - REAR_BLEND_START_LUX);
        if (w > 1.0f) {
            w = 1.0f;
        }
        return frontLux + w * (rearLux - frontLux);
    }

    /**
     * Median-of-3 filter over the raw rear samples, so a single-frame glitch (e.g. a bogus
     * 81,956-lux frame) can never punch through. With only two samples available the lower of
     * the two is used, which keeps a spike on sample #2 from taking effect at all.
     */
    private static float filterRearLux(ControllerState state, float rawRear) {
        float[] window = state.rearWindow;
        window[state.rearWindowIdx] = rawRear;
        state.rearWindowIdx = (state.rearWindowIdx + 1) % window.length;
        if (state.rearWindowCount < window.length) {
            state.rearWindowCount++;
        }
        if (state.rearWindowCount == 1) {
            return rawRear;
        }
        if (state.rearWindowCount == 2) {
            return Math.min(window[0], window[1]);
        }
        float a = window[0];
        float b = window[1];
        float c = window[2];
        return Math.max(Math.min(a, b), Math.min(Math.max(a, b), c));
    }

    // ------------------------------------------------------------------
    // Rear ALS listener (runs on the controller's own mHandler thread)
    // ------------------------------------------------------------------

    private static final class RearAlsListener implements SensorEventListener {

        private final WeakReference<Object> abcRef;
        private final ControllerState state;

        private final SensorManager manager;

        RearAlsListener(WeakReference<Object> abcRef, ControllerState state, SensorManager manager) {
            this.manager = manager;
            this.abcRef = abcRef;
            this.state = state;
        }

        @Override
        public void onSensorChanged(SensorEvent event) {
            try {
                if (state.rearListener != this) return;
                Object abc = abcRef.get();
                if (abc == null) {
                    manager.unregisterListener(this);
                    state.active = state.rearRegistered = false;
                    return;
                }
                if (!state.active || event == null || event.values == null || event.values.length == 0) {
                    return;
                }

                float rearLux = event.values[0];
                if (!Float.isFinite(rearLux) || rearLux < 0f) {
                    return;
                }
                if (rearLux > MAX_SANE_LUX) {
                    rearLux = MAX_SANE_LUX;
                }
                Field enabledField = sLightSensorEnabledField;
                Method handleMethod = sHandleLightSensorEventMethod;
                if (enabledField == null || handleMethod == null || !enabledField.getBoolean(abc)) return;

                long now = SystemClock.elapsedRealtime();
                state.expire(now);
                long eventMs = TimeUnit.NANOSECONDS.toMillis(event.timestamp);
                if (event.timestamp <= state.rearNs || eventMs > now + MAX_FORWARD_SKEW_MS || now - eventMs >= STALE_MS) return;
                state.rearNs = event.timestamp;
                rearLux = filterRearLux(state, rearLux);
                state.lastRearLux = rearLux;
                state.hasRear = state.rearWindowCount >= 2;
                if (!state.hasRear) return;

                if (!state.hasFront) {
                    return;
                }
                if (state.lastFrontLux < FRONT_FLOOR_LUX) {
                    state.rearWasDriving = false;
                    return;
                }
                float frontLux = state.lastFrontLux;
                float fusedLux = computeFusedLux(frontLux, rearLux);
                boolean drivingNow = fusedLux > frontLux;
                if (!drivingNow && !state.rearWasDriving) {
                    return;
                }

                if (drivingNow && eventMs - state.lastRearInjectMs < MIN_REAR_INJECT_INTERVAL_MS) {
                    return;
                }

                long injectTimeMs = Math.max(eventMs, state.lastPushedTimeMs);
                state.inRearInjection = true;
                try {
                    handleMethod.invoke(abc, injectTimeMs, fusedLux);
                    state.lastPushedTimeMs = injectTimeMs;
                    state.lastRearInjectMs = eventMs;
                    state.rearWasDriving = drivingNow;
                } finally {
                    state.inRearInjection = false;
                }
                if (drivingNow) {
                    maybeLogBoost("rear-event", frontLux, fusedLux, eventMs);
                }
            } catch (Throwable t) {
                logError("rearListener.onSensorChanged", t);
            }
        }

        @Override
        public void onAccuracyChanged(Sensor sensor, int accuracy) {
            // Nothing to do: accuracy changes do not affect the rear light reading.
        }
    }

    // ------------------------------------------------------------------
    // Rear sensor lookup
    // ------------------------------------------------------------------

    /**
     * Finds the rear ambient light sensor.
     *
     * <ol>
     *   <li>{@code getSensorList(REAR_LIGHT_SENSOR_TYPE)} - the QTI vendor type
     *       {@code qti.sensor.light_rear}.</li>
     *   <li>Fallback: scan every sensor and match a {@code getStringType()} containing
     *       {@code "light_rear"}.</li>
     *   <li>Otherwise {@code null}: the module then fails silently on devices without a rear
     *       ALS instead of disturbing stock behaviour.</li>
     * </ol>
     */
    private static Sensor findRearLightSensor(SensorManager sm) {
        if (sm == null) {
            return null;
        }

        try {
            List<Sensor> typed = sm.getSensorList(REAR_LIGHT_SENSOR_TYPE);
            if (typed != null) {
                for (Sensor sensor : typed) {
                    if (sensor != null) {
                        return sensor;
                    }
                }
            }
        } catch (Throwable t) {
            logError("findRearLightSensor(type)", t);
        }

        try {
            List<Sensor> all = sm.getSensorList(Sensor.TYPE_ALL);
            if (all != null) {
                for (Sensor sensor : all) {
                    if (sensor == null) {
                        continue;
                    }
                    String stringType = sensor.getStringType();
                    if (stringType == null) {
                        continue;
                    }
                    if (stringType.toLowerCase().contains("light_rear")) {
                        return sensor;
                    }
                }
            }
        } catch (Throwable t) {
            logError("findRearLightSensor(scan)", t);
        }

        return null;
    }

    // ------------------------------------------------------------------
    // State helpers
    // ------------------------------------------------------------------

    private static ControllerState getOrCreateState(Object abc) {
        synchronized (STATE_LOCK) {
            ControllerState state = STATES.get(abc);
            if (state == null) {
                state = new ControllerState();
                STATES.put(abc, state);
            }
            return state;
        }
    }

    private static ControllerState getState(Object abc) {
        synchronized (STATE_LOCK) {
            return STATES.get(abc);
        }
    }

    private static SensorManager sensorManagerOf(Object abc) {
        Field field = sSensorManagerField;
        if (field == null) {
            return null;
        }
        try {
            Object value = field.get(abc);
            return (value instanceof SensorManager) ? (SensorManager) value : null;
        } catch (Throwable t) {
            logError("read mSensorManager", t);
            return null;
        }
    }

    private static Handler handlerOf(Object abc) {
        Field field = sHandlerField;
        if (field == null) {
            return null;
        }
        try {
            Object value = field.get(abc);
            return (value instanceof Handler) ? (Handler) value : null;
        } catch (Throwable t) {
            logError("read mHandler", t);
            return null;
        }
    }

    // ------------------------------------------------------------------
    // System property access (reflective: android.os.SystemProperties is @hide)
    // ------------------------------------------------------------------

    private static final Object PROPERTY_LOCK = new Object();
    private static volatile Method sSystemPropertiesGetMethod;
    private static volatile boolean sSystemPropertiesGetResolved;

    /**
     * Reads an {@code android.os.SystemProperties} value via reflection. The lookup is cached
     * and every failure path returns {@code def}, so a missing or reshaped hidden API can
     * never break the hooks.
     */
    private static String getSystemProperty(String key, String def) {
        try {
            Method get = resolveSystemPropertiesGet();
            if (get == null) {
                return def;
            }
            Object value = get.invoke(null, key, def);
            return (value instanceof String) ? (String) value : def;
        } catch (Throwable t) {
            logError("getSystemProperty(" + key + ")", t);
            return def;
        }
    }

    private static Method resolveSystemPropertiesGet() {
        Method get = sSystemPropertiesGetMethod;
        if (get != null || sSystemPropertiesGetResolved) {
            return get;
        }
        synchronized (PROPERTY_LOCK) {
            get = sSystemPropertiesGetMethod;
            if (get != null || sSystemPropertiesGetResolved) {
                return get;
            }
            sSystemPropertiesGetResolved = true;
            try {
                Class<?> sp = Class.forName("android.os.SystemProperties");
                Method m = sp.getMethod("get", String.class, String.class);
                try {
                    m.setAccessible(true);
                } catch (Throwable ignored) {
                    // Not required for a public static method; safe to ignore.
                }
                sSystemPropertiesGetMethod = m;
                get = m;
            } catch (Throwable t) {
                logError("resolve SystemProperties.get", t);
            }
        }
        return get;
    }

    // ------------------------------------------------------------------
    // Logging
    // ------------------------------------------------------------------

    private static void log(String message) {
        XposedBridge.log(TAG + " " + message);
    }

    /**
     * Rate-limited error reporting: the first {@link #MAX_ERROR_LOGS} failures are reported,
     * everything after that is dropped so logcat can never be flooded.
     */
    private static void logError(String where, Throwable t) {
        int count = ERROR_LOG_COUNT.incrementAndGet();
        if (count <= MAX_ERROR_LOGS) {
            log("ERROR in " + where + ": " + t);
        }
    }

    /**
     * Logs the first {@link #MAX_BOOST_LOGS} successful fusions, then stays silent unless
     * {@code debug.ace6t.als_log=1} is set, in which case every fusion is logged.
     */
    private static void maybeLogBoost(String source, float frontLux, float rearLux, long eventMs) {
        int count = BOOST_LOG_COUNT.incrementAndGet();
        boolean debugLog = "1".equals(getSystemProperty("debug.ace6t.als_log", "0"));
        if (debugLog || count <= MAX_BOOST_LOGS) {
            log("boost #" + count + " [" + source + "] front=" + frontLux
                    + " lux -> fused=" + rearLux + " lux eventMs=" + eventMs);
        }
    }
}
