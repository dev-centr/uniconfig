module uniconfig.app.session;

import app_essentials;
import dui;
import uniconfig.app.cli : makeOpenContext;
import uniconfig.app.discover;
import uniconfig.app.paths : registryFile;
import uniconfig.app.versioninfo;
import uniconfig.core;

enum PanelView : ubyte
{
    home,
    editor,
    settings,
}

struct PanelSession
{
    OpenedDocument doc;
    ConfigRegistry registry;
    AppConfigEntry[] apps;
    DiscoveredConfig[] discovered;
    DiscoveredConfig activeSpec;
    OpenContext ctx;
    PanelView view = PanelView.home;
    State!int tick = State!int(0);
    State!string status = State!string("Ready");
    State!string pathInput = State!string("");
    State!string homeSearch = State!string("");
    State!string editorSearch = State!string("");
    State!bool updAutoCheck = State!bool(true);
    State!bool updVerboseLogs = State!bool(false);
    State!string updFeedback = State!string("");
    bool isDark = true;
    bool showAbout;
    bool instantSave = true;
    bool editingDuiDefaults;
    AppEssentials essentials;
    ConfigFileWatcher watcher;
    void delegate() @trusted requestUiRebuild;
    string delegate(string currentPath, string title) @trusted onBrowseFile;
}

void ensurePanelEssentials(ref PanelSession s) @trusted
{
    if (s.essentials !is null)
        return;
    BuildInfo info;
    info.appId = appName;
    info.appName = appDisplayName;
    info.appVersion = appVersion;
    info.buildId = buildId();
    info.toolkit = "D + dui / dew / tgc (configui-dui)";
    info.repoSlug = "dev-centr/uniconfig";
    info.issuesUrl = "https://github.com/dev-centr/uniconfig/issues";
    s.essentials = new AppEssentials(info, false);
    auto sPtr = &s;
    s.essentials.daemonStatusProvider = () @trusted {
        return sPtr.doc.merged !is null ? ("open: " ~ sPtr.doc.path) : "home";
    };
}

void refreshApps(ref PanelSession s) @trusted
{
    s.apps = loadAppRegistry();
}

void refreshDiscovery(ref PanelSession s) @trusted
{
    s.discovered = discoverMachineConfigs();
}

void initPanelSession(ref PanelSession s, string pendingPath) @trusted
{
    s.ctx = makeOpenContext();
    s.registry = loadRegistry(registryFile());
    refreshApps(s);
    refreshDiscovery(s);
    if (pendingPath.length)
        s.pathInput = pendingPath;
    s.view = PanelView.home;
}

void bump(ref PanelSession s) @safe
{
    s.tick = s.tick.value + 1;
}
