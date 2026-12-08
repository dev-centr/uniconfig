module uniconfig.app.session;

import app_essentials;
import dui;
import uniconfig.core;
import uniconfig.app.cli : makeOpenContext;
import uniconfig.app.paths : registryFile;
import uniconfig.app.versioninfo;

struct PanelSession
{
    OpenedDocument doc;
    ConfigRegistry registry;
    OpenContext ctx;
    State!int tick = State!int(0);
    State!string status = State!string("Ready");
    State!string pathInput = State!string("");
    State!bool updAutoCheck = State!bool(true);
    State!bool updVerboseLogs = State!bool(false);
    State!string updFeedback = State!string("");
    bool showAbout;
    AppEssentials essentials;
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
    info.toolkit = "D + dui / dew (configui-dui)";
    info.repoSlug = "dev-centr/uniconfig";
    info.issuesUrl = "https://github.com/dev-centr/uniconfig/issues";
    s.essentials = new AppEssentials(info, false);
    auto sPtr = &s;
    s.essentials.daemonStatusProvider = () @trusted {
        return sPtr.doc.merged !is null ? ("open: " ~ sPtr.doc.path) : "idle";
    };
}

void initPanelSession(ref PanelSession s, string pendingPath)
{
    s.ctx = makeOpenContext();
    s.registry = loadRegistry(registryFile());
    if (pendingPath.length)
        s.pathInput = pendingPath;
}

void bump(ref PanelSession s)
{
    s.tick = s.tick.value + 1;
}
