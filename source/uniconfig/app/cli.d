module uniconfig.app.cli;

import std.algorithm : canFind;
import std.file : exists, mkdirRecurse, write;
import std.json : JSONType, JSONValue, toJSON;
import std.path : baseName, buildPath;
import std.stdio : stderr, stdout, writeln;
import std.string : startsWith;
import uniconfig.app.document_ops : openDuiEngineConfigurator;
import uniconfig.app.paths;
import uniconfig.app.session;
import uniconfig.app.versioninfo;
import uniconfig.core;

private void attachParentConsoleForCli() @trusted nothrow
{
    version (Windows)
    {
        version (ConfigUIWindowed)
        {
            import core.sys.windows.windows : AttachConsole, ATTACH_PARENT_PROCESS,
                GetStdHandle, INVALID_HANDLE_VALUE, STD_OUTPUT_HANDLE;
            import std.stdio : stderr, stdin, stdout;

            auto outH = GetStdHandle(STD_OUTPUT_HANDLE);
            if (outH !is null && outH != INVALID_HANDLE_VALUE)
                return; // redirected (pipe/file) or already has a console
            if (!AttachConsole(ATTACH_PARENT_PROCESS))
                return;
            try
            {
                stdout.reopen("CONOUT$", "w");
                stderr.reopen("CONOUT$", "w");
                stdin.reopen("CONIN$", "r");
            }
            catch (Exception)
            {
            }
        }
    }
}

/// Returns true if the process should exit without opening a window.
bool runCli(string[] args, out int exitCode, out string openPath)
{
    exitCode = 0;
    openPath = "";
    if (args.length <= 1)
        return false;

    const bool asJson = args.canFind("--json");
    string[] rest;
    foreach (a; args[1 .. $])
        if (a != "--json")
            rest ~= a;
    if (!rest.length)
        return false;

    if (rest[0].startsWith("-") || rest[0] == "apps" || rest[0] == "list"
        || rest[0] == "dump" || rest[0] == "validate" || rest[0] == "get"
        || rest[0] == "set" || rest[0] == "register-app" || rest[0] == "unregister-app"
        || rest[0] == "register-catalog" || rest[0] == "unregister-catalog"
        || rest[0] == "debug-dump" || rest[0] == "discover")
        attachParentConsoleForCli();

    if (rest[0] == "--version" || rest[0] == "-V")
    {
        if (asJson)
            writeln(JSONValue(["app": JSONValue(appName), "version": JSONValue(appVersion)]).toString());
        else
            writeln(aboutLine());
        stdout.flush();
        return true;
    }
    if (rest[0] == "--help" || rest[0] == "-h")
    {
        writeln(helpText());
        stdout.flush();
        return true;
    }
    if (rest[0] == "--self-test")
    {
        exitCode = runSelfTest();
        stdout.flush();
        return true;
    }
    if (rest[0].startsWith("--dump-shots="))
    {
        exitCode = dumpShots(rest[0]["--dump-shots=".length .. $]);
        stdout.flush();
        return true;
    }
    if (rest[0] == "debug-dump" || rest[0] == "--debug-dump")
    {
        auto p = writeDebugDump();
        writeln(p);
        stdout.flush();
        return true;
    }
    if (rest[0] == "apps")
    {
        listApps(asJson);
        stdout.flush();
        return true;
    }
    if (rest[0] == "discover")
    {
        listDiscovered(asJson);
        stdout.flush();
        return true;
    }
    if (rest[0] == "list")
    {
        listRegistry(asJson);
        stdout.flush();
        return true;
    }
    if (rest[0] == "get" && rest.length >= 3)
    {
        exitCode = getKey(rest[1], rest[2], asJson);
        stdout.flush();
        return true;
    }
    if (rest[0] == "set" && rest.length >= 4)
    {
        exitCode = setKey(rest[1], rest[2], rest[3], asJson);
        stdout.flush();
        return true;
    }
    if (rest[0] == "dump" && rest.length >= 2)
    {
        dumpFile(rest[1]);
        stdout.flush();
        return true;
    }
    if (rest[0] == "validate" && rest.length >= 2)
    {
        validateFile(rest[1], asJson);
        stdout.flush();
        return true;
    }
    if (rest[0] == "register-app" && rest.length >= 2)
    {
        exitCode = runRegisterApp(rest[1 .. $], asJson);
        stdout.flush();
        return true;
    }
    if (rest[0] == "unregister-app" && rest.length >= 2)
    {
        const ok = unregisterAppConfig(rest[1]);
        if (asJson)
            writeln(JSONValue(["ok": JSONValue(ok), "appId": JSONValue(rest[1])]).toString());
        else if (ok)
            writeln("unregistered app ", rest[1]);
        else
        {
            stderr.writeln("unknown app id: ", rest[1]);
            exitCode = 1;
        }
        stdout.flush();
        return true;
    }
    if (rest[0] == "register-catalog" && rest.length >= 2)
    {
        exitCode = runRegisterCatalog(rest[1 .. $]);
        stdout.flush();
        return true;
    }
    if (rest[0] == "unregister-catalog" && rest.length >= 2)
    {
        if (unregisterCatalogSource(rest[1]))
            writeln("unregistered ", rest[1]);
        else
        {
            stderr.writeln("unknown catalog id: ", rest[1]);
            exitCode = 1;
        }
        stdout.flush();
        return true;
    }
    if (!rest[0].startsWith("-"))
    {
        openPath = rest[0];
        return false;
    }
    stderr.writeln("unknown option: ", rest[0]);
    stderr.writeln(helpText());
    exitCode = 2;
    return true;
}

string helpText()
{
    return appDisplayName ~ " " ~ appVersion ~ `
` ~ appTagline ~ `

Usage:
  uniconfig [FILE]
  uniconfig apps [--json]
  uniconfig discover [--json]
  uniconfig list [--json]
  uniconfig get FILE DOTTED_KEY [--json]
  uniconfig set FILE DOTTED_KEY VALUE [--json]
  uniconfig dump FILE
  uniconfig validate FILE [--json]
  uniconfig register-app --id ID --name NAME --config PATH [--schema PATH] [--format FMT] [--category CAT] [--description DESC]
  uniconfig unregister-app ID [--json]
  uniconfig register-catalog --id ID --catalog PATH (--repository URL | --closed-source) [--registered-by APP/VER]
  uniconfig unregister-catalog ID
  uniconfig debug-dump
  uniconfig --self-test
  uniconfig --dump-shots=DIR
  uniconfig --version
  uniconfig --help

Docs: ` ~ appDocs;
}

private void listDiscovered(bool asJson)
{
    import uniconfig.app.discover : discoverMachineConfigs;

    auto rows = discoverMachineConfigs();
    if (asJson)
    {
        JSONValue[] items;
        foreach (r; rows)
        {
            items ~= JSONValue([
                "toolId": JSONValue(r.toolId),
                "toolTitle": JSONValue(r.toolTitle),
                "command": JSONValue(r.command),
                "surface": JSONValue(r.surface),
                "ownership": JSONValue(r.ownership),
                "configTitle": JSONValue(r.configTitle),
                "configPath": JSONValue(r.configPath),
                "profileId": JSONValue(r.profileId),
                "configExists": JSONValue(r.configExists),
                "claimUrl": JSONValue(r.claimUrl),
            ]);
        }
        writeln(JSONValue(items).toPrettyString());
        return;
    }
    foreach (r; rows)
        writeln(r.toolTitle, "  ", r.configTitle, "  -> ", r.configPath,
            r.configExists ? "" : "  (create on open)");
}

private void listApps(bool asJson)
{
    auto apps = loadAppRegistry();
    if (asJson)
    {
        JSONValue[] items;
        foreach (a; apps)
        {
            items ~= JSONValue([
                "appId": JSONValue(a.appId),
                "displayName": JSONValue(a.displayName),
                "description": JSONValue(a.description),
                "configPath": JSONValue(a.configPath),
                "schemaPath": JSONValue(a.schemaPath),
                "format": JSONValue(a.format),
                "category": JSONValue(a.category),
            ]);
        }
        writeln(JSONValue(items).toPrettyString());
        return;
    }
    writeln("Built-in: DUI Engine Configurator (defaults-v0.1.kdl)");
    foreach (a; apps)
        writeln(a.appId, "  ", a.displayName, "  -> ", a.configPath);
}

private void listRegistry(bool asJson)
{
    auto reg = loadRegistry(registryFile());
    if (asJson)
    {
        JSONValue[] items;
        foreach (f; reg.files)
        {
            items ~= JSONValue([
                "path": JSONValue(f.path),
                "title": JSONValue(f.title),
                "profileId": JSONValue(f.profileId),
            ]);
        }
        writeln(JSONValue(items).toPrettyString());
        return;
    }
    foreach (f; reg.files)
        writeln(f.title.length ? f.title : baseName(f.path), "  -> ", f.path);
}

private int getKey(string path, string dottedKey, bool asJson)
{
    auto ctx = makeOpenContext();
    auto d = openDocument(path, ctx);
    auto node = d.merged.childAt(dottedKey);
    if (node is null)
    {
        if (asJson)
            writeln(JSONValue(["found": JSONValue(false), "key": JSONValue(dottedKey)]).toString());
        else
            stderr.writeln("key not found: ", dottedKey);
        return 1;
    }
    if (asJson)
        writeln(JSONValue(["found": JSONValue(true), "key": JSONValue(dottedKey), "value": node.value]).toString());
    else
        writeln(displayValue(node));
    return 0;
}

private int setKey(string path, string dottedKey, string val, bool asJson)
{
    try
    {
        auto ctx = makeOpenContext();
        auto d = openDocument(path, ctx);
        auto node = d.merged.childAt(dottedKey);
        if (node is null)
        {
            auto segs = splitDots(dottedKey);
            auto cur = d.merged;
            foreach (i, seg; segs)
            {
                auto next = cur.child(seg);
                if (next is null)
                {
                    next = new ConfigNode;
                    next.key = seg;
                    next.path = joinPath(cur.path, seg);
                    next.fromFile = true;
                    next.included = true;
                    cur.putChild(next);
                }
                cur = next;
                if (i + 1 == segs.length)
                    node = cur;
            }
        }
        node.included = true;
        node.fromFile = true;
        setDisplayValue(node, val);
        saveDocument(d);
        if (asJson)
            writeln(JSONValue(["ok": JSONValue(true), "path": JSONValue(d.path), "key": JSONValue(dottedKey), "value": node.value]).toString());
        else
            writeln("saved ", dottedKey, " = ", displayValue(node), " -> ", d.path);
        return 0;
    }
    catch (Exception e)
    {
        if (asJson)
            writeln(JSONValue(["ok": JSONValue(false), "error": JSONValue(e.msg)]).toString());
        else
            stderr.writeln(e.msg);
        return 1;
    }
}

private bool secretKey(string key)
{
    import std.string : toLower;
    auto k = key.toLower;
    return k.canFind("token") || k.canFind("password") || k.canFind("secret")
        || k.canFind("_auth") || k.canFind("authtoken");
}

private JSONValue redactSecrets(JSONValue j, string key = "")
{
    if (j.type == JSONType.object)
    {
        JSONValue[string] obj;
        foreach (k, v; j.object)
            obj[k] = secretKey(k) ? JSONValue("[redacted]") : redactSecrets(v, k);
        return JSONValue(obj);
    }
    if (j.type == JSONType.array)
    {
        JSONValue[] arr;
        foreach (v; j.array)
            arr ~= redactSecrets(v, key);
        return JSONValue(arr);
    }
    if (secretKey(key))
        return JSONValue("[redacted]");
    return j;
}

void dumpFile(string path)
{
    auto ctx = makeOpenContext();
    auto d = openDocument(path, ctx);
    auto j = redactSecrets(d.merged.toJson());
    writeln(toJSON(j, true));
    auto missing = missingFields(d.merged);
    if (missing.length)
    {
        writeln("# unset schema fields:");
        foreach (f; missing)
        {
            auto n = d.merged.child(f.path);
            if (n is null)
                n = d.merged.childAt(f.path);
            if (n !is null && (n.lifecycleStage == "hidden" || n.lifecycleStage == "deprecated"
                    || n.lifecycleStage == "expired"))
                continue;
            writeln("#   ", f.path, " — ", f.description.length ? f.description : f.type);
        }
    }
    auto findings = lifecycleFindings(d.merged);
    if (findings.length)
    {
        writeln("# key lifecycle:");
        foreach (f; findings)
        {
            stdout.write("#   ", f.path, "  ", f.stage);
            if (f.since.length)
                stdout.write("  since ", f.since);
            if (f.until.length)
                stdout.write("  until ", f.until);
            writeln();
            if (f.successor.length)
                writeln("#     successor: ", f.successor);
            if (f.message.length)
                writeln("#     ", f.message);
        }
    }
}

void validateFile(string path, bool asJson = false)
{
    auto ctx = makeOpenContext();
    auto d = openDocument(path, ctx);
    string[] missingReq;
    foreach (n; d.merged.walkLeaves)
    {
        if (n.required && displayValue(n).length == 0)
            missingReq ~= n.path;
    }
    if (asJson)
    {
        JSONValue[] arr;
        foreach (m; missingReq)
            arr ~= JSONValue(m);
        writeln(JSONValue(["ok": JSONValue(missingReq.length == 0), "missingRequired": JSONValue(arr)]).toString());
        return;
    }
    foreach (m; missingReq)
        writeln("missing required: ", m);
    if (!missingReq.length)
        writeln("ok");
}

private int runSelfTest()
{
    import dew : SoftwareBackend, UiBuilder;
    import dew.inspect : auditLayout, LayoutIssueKind;
    import dui : DuiApp, ThemeMode;
    import uniconfig.app.dui_host : bindSessionStates;
    import uniconfig.app.panel_ui : buildPanelRoot;

    PanelSession s;
    initPanelSession(s, "");
    DuiApp app;
    bindSessionStates(app, s);
    app.theme.reset(ThemeMode.dark);
    app.init((ref UiBuilder ui) @trusted => buildPanelRoot(s, app, null), new SoftwareBackend(1140, 780));
    app.dew.resize(1140, 780);
    app.frame(0);
    writeln("ok Home (", app.dew.ui.store.length, " nodes, discovered=", s.discovered.length, ")");

    openDuiEngineConfigurator(s);
    app.requestRebuild();
    app.frame(0);
    writeln("ok DUI Engine Configurator (", app.dew.ui.store.length, " nodes)");
    writeln("SELF-TEST PASSED");
    return 0;
}

private int dumpShots(string outDir)
{
    import uniconfig.app.dui_host : bindSessionStates, renderOffscreenPanelPng, supportsOffscreenShots;

    static if (supportsOffscreenShots)
    {
        import dew : UiBuilder;
        import dui : DuiApp, ThemeMode;
        import uniconfig.app.panel_ui : buildPanelRoot;

        if (!exists(outDir))
            mkdirRecurse(outDir);

        PanelSession s;
        initPanelSession(s, "");
        DuiApp app;
        bindSessionStates(app, s);
        app.init((ref UiBuilder ui) @trusted => buildPanelRoot(s, app, null));

        void shot(string name, bool dark)
        {
            s.isDark = dark;
            app.theme.reset(dark ? ThemeMode.dark : ThemeMode.light);
            const p = buildPath(outDir, name);
            if (renderOffscreenPanelPng(app, 1140, 780, p))
                writeln("shot: ", p);
        }

        s.view = PanelView.home;
        shot("uniconfig_home_dark.png", true);
        shot("uniconfig_home_light.png", false);

        openDuiEngineConfigurator(s);
        shot("uniconfig_dui_defaults_dark.png", true);
        shot("uniconfig_dui_defaults_light.png", false);
        return 0;
    }
    else
    {
        stderr.writeln("--dump-shots requires a Windows windowed build (dub build --config=windowed)");
        return 1;
    }
}

OpenContext makeOpenContext()
{
    OpenContext ctx;
    auto dir = bundledFallbackCatalogDir();
    ctx.bundledSchemaDir = dir;
    ctx.profileCatalogDir = dir;
    ctx.resolver = makeProfileResolver(dir, true);
    ctx.hasResolver = true;
    ctx.profiles = ctx.resolver.allProfiles();
    return ctx;
}

int runRegisterApp(string[] args, bool asJson)
{
    AppConfigEntry e;
    for (size_t i = 0; i < args.length; i++)
    {
        if (args[i] == "--id" && i + 1 < args.length) e.appId = args[++i];
        else if (args[i] == "--name" && i + 1 < args.length) e.displayName = args[++i];
        else if (args[i] == "--config" && i + 1 < args.length) e.configPath = args[++i];
        else if (args[i] == "--schema" && i + 1 < args.length) e.schemaPath = args[++i];
        else if (args[i] == "--format" && i + 1 < args.length) e.format = args[++i];
        else if (args[i] == "--category" && i + 1 < args.length) e.category = args[++i];
        else if (args[i] == "--description" && i + 1 < args.length) e.description = args[++i];
    }
    if (!e.appId.length || !e.configPath.length)
    {
        stderr.writeln("register-app requires --id and --config");
        return 2;
    }
    registerAppConfig(e);
    if (asJson)
        writeln(JSONValue(["ok": JSONValue(true), "appId": JSONValue(e.appId)]).toString());
    else
        writeln("registered app ", e.appId, " -> ", e.configPath);
    return 0;
}

int runRegisterCatalog(string[] args)
{
    string id, catalog, repo, registeredBy;
    bool closed;
    for (size_t i = 0; i < args.length; i++)
    {
        if (args[i] == "--id" && i + 1 < args.length) id = args[++i];
        else if (args[i] == "--catalog" && i + 1 < args.length) catalog = args[++i];
        else if (args[i] == "--repository" && i + 1 < args.length) repo = args[++i];
        else if (args[i] == "--registered-by" && i + 1 < args.length) registeredBy = args[++i];
        else if (args[i] == "--closed-source") closed = true;
    }
    if (id.length == 0 || catalog.length == 0)
    {
        stderr.writeln("register-catalog requires --id and --catalog");
        return 2;
    }
    try
    {
        registerCatalogSource(id, catalog, CatalogRegistration(registeredBy, repo, closed));
        writeln("registered ", id, " -> ", catalog);
        return 0;
    }
    catch (Exception e)
    {
        stderr.writeln(e.msg);
        return 1;
    }
}

string writeDebugDump()
{
    import std.datetime : Clock;
    auto p = debugDumpPath();
    auto body = appDisplayName ~ " " ~ appVersion ~ " (" ~ buildId() ~ ")\n"
        ~ "time: " ~ Clock.currTime.toISOExtString ~ "\n"
        ~ "catalog: " ~ bundledFallbackCatalogDir() ~ "\n"
        ~ "registry: " ~ registryFile() ~ "\n"
        ~ "apps: " ~ defaultAppRegistryPath() ~ "\n";
    write(p, body);
    return p;
}
