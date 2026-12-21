module uniconfig.app.dui_host;

import dew;
import dui;
import dui.theme : ThemeMode;
import std.stdio;
import uniconfig.app.document_ops : loadDocumentPath, openDuiEngineConfigurator;
import uniconfig.app.dui_callbacks : safeBuilder;
import uniconfig.app.panel_ui;
import uniconfig.app.session;
import uniconfig.app.versioninfo;
import uniconfig.core : ConfigFileWatcher;

void bindSessionStates(ref DuiApp app, ref PanelSession s) @trusted
{
    app.bind(s.tick);
    app.bind(s.status);
    app.bind(s.pathInput);
    app.bind(s.homeSearch);
    app.bind(s.editorSearch);
    app.bind(s.updAutoCheck);
    app.bind(s.updVerboseLogs);
    app.bind(s.updFeedback);
    ensurePanelEssentials(s);
}

/// One SoftwareBackend frame — CI smoke without GUI window.
void runHeadlessPanel(ref PanelSession s) @trusted
{
    DuiApp app;
    app.theme.reset(s.isDark ? ThemeMode.dark : ThemeMode.light);
    bindSessionStates(app, s);
    app.init(safeBuilder((ref UiBuilder ui) { return buildPanelRoot(s, app, null); }), new SoftwareBackend(1120, 760));
    app.dew.resize(1120, 760);
    app.frame();
    writeln("headless OK; apps=", s.apps.length, " registry=", s.registry.files.length);
}

version (ConfigUIWindowed)
{
    version (Windows)
        enum bool supportsOffscreenShots = true;
    else
        enum bool supportsOffscreenShots = false;
}
else
{
    enum bool supportsOffscreenShots = false;
}

/// Render an offscreen PNG screenshot via the native platform host when available.
bool renderOffscreenPanelPng(ref DuiApp app, uint w, uint h, string outPath) @trusted
{
    version (ConfigUIWindowed)
    {
        version (Windows)
        {
            import uniconfig.app.win32_host : renderOffscreenPng;
            return renderOffscreenPng(app, w, h, outPath);
        }
        else
            return false;
    }
    else
        return false;
}

/// Run UniConfig UI: native Win32 DX12 Vello + GDI fallback on Windows; event-driven GLFW on POSIX.
void runWindowedPanel(ref PanelSession s) @trusted
{
    version (ConfigUIWindowed)
    {
        version (Windows)
        {
            import uniconfig.app.win32_host : browseOpenConfigFile, Win32AppHost;

            DuiApp app;
            app.theme.reset(s.isDark ? ThemeMode.dark : ThemeMode.light);
            bindSessionStates(app, s);
            auto host = new Win32AppHost(&app);
            auto sPtr = &s;
            s.onBrowseFile = (string cur, string title) @trusted => browseOpenConfigFile(cur, title);
            s.requestUiRebuild = () @trusted {
                app.requestRebuild();
                host.invalidate();
            };
            auto onToggleTheme = (bool dark) @trusted {
                sPtr.isDark = dark;
                app.theme.setMode(dark ? ThemeMode.dark : ThemeMode.light, 150f);
                host.syncBg(app.theme.current.colors.windowBackground);
                app.requestRebuild();
                host.invalidate();
            };
            app.init((ref UiBuilder ui) @trusted => buildPanelRoot(*sPtr, app, onToggleTheme));
            if (!host.create(appDisplayName, 1140, 780, true))
            {
                stderr.writeln("Failed to create UniConfig window.");
                return;
            }

            // Kernel-event OS file watcher for zero-polling hot reload of engine defaults & open config.
            s.watcher = new ConfigFileWatcher((string changed) @trusted {
                host.post(() @trusted {
                    if (sPtr.doc.path.length && changed == sPtr.doc.path)
                    {
                        if (sPtr.editingDuiDefaults)
                            openDuiEngineConfigurator(*sPtr);
                        else
                            loadDocumentPath(*sPtr, sPtr.doc.path);
                        sPtr.status = "Reloaded external change";
                    }
                    loadAndApplyDuiEngineDefaults(app);
                    app.requestRebuild();
                });
            });
            import dui.engine_defaults : defaultDuiEngineDefaultsPath;
            s.watcher.watchFile(defaultDuiEngineDefaultsPath());
            if (s.doc.path.length)
                s.watcher.watchFile(s.doc.path);
            s.watcher.start();
            scope (exit)
            {
                if (s.watcher !is null)
                    s.watcher.stop();
            }

            host.runMessageLoop();
        }
        else
        {
            import glfw3.api;

            if (!glfwInit())
            {
                stderr.writeln("glfwInit failed");
                return;
            }
            scope (exit) glfwTerminate();

            glfwWindowHint(GLFW_CLIENT_API, GLFW_NO_API);
            enum int winW = 1140;
            enum int winH = 780;
            auto window = glfwCreateWindow(winW, winH, appDisplayName.ptr, null, null);
            if (window is null)
            {
                stderr.writeln("glfwCreateWindow failed");
                return;
            }
            scope (exit) glfwDestroyWindow(window);

            auto gpu = new VelloRenderBackend();
            scope (exit) gpu.shutdown();

            DuiApp app;
            app.theme.reset(s.isDark ? ThemeMode.dark : ThemeMode.light);
            bindSessionStates(app, s);
            loadAndApplyDuiEngineDefaults(app);
            auto sPtr = &s;
            app.init(safeBuilder((ref UiBuilder ui) { return buildPanelRoot(*sPtr, app, null); }), gpu);
            bool mouseWasDown;
            while (!glfwWindowShouldClose(window))
            {
                // Event-driven wait (zero 100% CPU busy-spin).
                glfwWaitEventsTimeout(0.05);
                int fbW, fbH;
                glfwGetFramebufferSize(window, &fbW, &fbH);
                float sx = 1, sy = 1;
                glfwGetWindowContentScale(window, &sx, &sy);
                if (sx <= 0) sx = 1;
                if (sy <= 0) sy = 1;
                app.dew.syncFromFramebuffer(fbW, fbH, ScaleFactor(sx, sy));

                double mx, my;
                glfwGetCursorPos(window, &mx, &my);
                const float lx = cast(float) mx / sx;
                const float ly = cast(float) my / sy;
                const down = glfwGetMouseButton(window, GLFW_MOUSE_BUTTON_LEFT) == GLFW_PRESS;
                if (down != mouseWasDown)
                {
                    app.pointer(down ? mouseDown(lx, ly) : mouseUp(lx, ly));
                    app.requestRebuild();
                }
                else if (down)
                {
                    app.pointer(mouseMove(lx, ly, true));
                }
                mouseWasDown = down;
                app.frame();
            }
        }
    }
    else
    {
        runHeadlessPanel(s);
    }
}
