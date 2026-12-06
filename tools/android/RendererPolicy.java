package com.godot.game;

/** Keep the API decision independent of Android so CI can test it on the JVM. */
public final class RendererPolicy {
    public static final int MIN_SDK = 24;
    // Godot 4.7.2's Android exporter recommends API 29 for Vulkan 1.1.
    public static final int MOBILE_MIN_SDK = 29;
    public static final int VULKAN_1_1 = 0x401000;

    private RendererPolicy() {}

    public static boolean canUseMobile(int sdk, boolean vulkan11) {
        return sdk >= MOBILE_MIN_SDK && vulkan11;
    }

    public static String normalize(String preference) {
        if ("mobile".equals(preference) || "gl_compatibility".equals(preference)) {
            return preference;
        }
        return "auto";
    }

    public static String select(int sdk, boolean vulkan11, String preference) {
        if ("gl_compatibility".equals(normalize(preference)) || !canUseMobile(sdk, vulkan11)) {
            return "gl_compatibility";
        }
        return "mobile";
    }
}
