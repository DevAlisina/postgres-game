package com.godot.game;

public final class RendererPolicyTest {
    private static void expect(int sdk, boolean vulkan, String preference, String expected) {
        String actual = RendererPolicy.select(sdk, vulkan, preference);
        if (!expected.equals(actual)) throw new AssertionError(sdk + ": " + actual);
    }
    public static void main(String[] args) {
        for (int sdk = 24; sdk < 29; sdk++) {
            expect(sdk, true, "auto", "gl_compatibility");
            expect(sdk, true, "mobile", "gl_compatibility");
        }
        expect(29, false, "auto", "gl_compatibility");
        expect(36, false, "mobile", "gl_compatibility");
        expect(29, true, "auto", "mobile");
        expect(36, true, "mobile", "mobile");
        expect(36, true, "gl_compatibility", "gl_compatibility");
        expect(36, true, "unknown", "mobile");
        System.out.println("PASS: Android renderer selection policy");
    }
}
