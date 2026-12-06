    // Renderer selection must happen before Godot creates its rendering device.
    private static final String RENDERER_PREFS = "postgres_renderer";
    private static final String RENDERER_KEY = "method";

    public String getRendererPreference() {
        return RendererPolicy.normalize(getSharedPreferences(RENDERER_PREFS, MODE_PRIVATE)
                .getString(RENDERER_KEY, "auto"));
    }

    public boolean canUseMobileRenderer() {
        return RendererPolicy.canUseMobile(android.os.Build.VERSION.SDK_INT,
                getPackageManager().hasSystemFeature(
                    android.content.pm.PackageManager.FEATURE_VULKAN_HARDWARE_VERSION,
                    RendererPolicy.VULKAN_1_1));
    }

    public boolean setRendererPreference(String preference) {
        String normalized = RendererPolicy.normalize(preference);
        if ("mobile".equals(normalized) && !canUseMobileRenderer()) return false;
        return getSharedPreferences(RENDERER_PREFS, MODE_PRIVATE).edit()
                .putString(RENDERER_KEY, normalized).commit();
    }

    @Override
    public java.util.List<String> getCommandLine() {
        java.util.List<String> args = new java.util.ArrayList<>(super.getCommandLine());
        // Honor explicit engine arguments from development launches.
        if (!args.contains("--rendering-method") && !args.contains("--rendering-driver")) {
            String method = RendererPolicy.select(android.os.Build.VERSION.SDK_INT,
                    canUseMobileRenderer(), getRendererPreference());
            args.add("--rendering-method");
            args.add(method);
            Log.i("PostgresRenderer", "Selected " + method + " (SDK "
                    + android.os.Build.VERSION.SDK_INT + ")");
        }
        return args;
    }
