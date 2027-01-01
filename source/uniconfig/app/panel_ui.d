module uniconfig.app.panel_ui;

import configui.dui.banner;
import configui.dui.form;
import configui.dui.updates_diagnostics;
import dew;
import dui;
import dui.controls.button : StyledButton;
import dui.controls.text : SearchField;
import dui.display.badge : Badge, BadgeVariant;
import dui.display.text : Label;
import dui.layout.stack : Card, Separator;
import dui.icons_lucide;
import dui.theme : ButtonVariant, LabelStyle, ThemeMode;
import dui.theme_paint : hintSurface, SurfaceRole;
import std.algorithm : canFind;
import std.format : format;
import std.path : baseName;
import std.process : browse;
import std.string : strip, toLower;
import uniconfig.app.cli : writeDebugDump;
import uniconfig.app.discover : DiscoveredConfig;
import uniconfig.app.document_ops;
import uniconfig.app.dui_callbacks : safeClick;
import uniconfig.app.session;
import uniconfig.app.versioninfo;
import uniconfig.core;

/// Build the root UniConfig widget tree (`home`, `editor`, or `settings`).
Widget buildPanelRoot(ref PanelSession s, ref DuiApp app, void delegate(bool dark) @trusted onToggleTheme = null) @trusted
{
    auto titleBar = buildTitleBar(s, onToggleTheme);
    Widget content;
    if (s.showAbout || s.view == PanelView.settings)
        content = buildAboutScreen(s);
    else
        content = buildWorkspace(s);

    auto statusBar = hintSurface(
        HStack(
            Label(s.status.value, LabelStyle.caption),
            Spacer(),
            Label(s.instantSave ? "Atomic instant-save ON" : "Manual save", LabelStyle.caption)
        ).paddingXY(14, 5).height(26).alignItems(AlignItems.Center).width(Length.percent(100)),
        SurfaceRole.toolbar);

    return VStack(titleBar, Separator(), content, Separator(), statusBar)
        .width(Length.percent(100)).height(Length.percent(100)).alignItems(AlignItems.Stretch);
}

/// Backward-compatible 1-arg wrapper for headless tests / legacy callers.
Widget buildPanelRoot(ref PanelSession s) @trusted
{
    DuiApp dummy;
    return buildPanelRoot(s, dummy, null);
}

private Widget buildTitleBar(ref PanelSession s, void delegate(bool dark) @trusted onToggleTheme) @trusted
{
    auto sPtr = &s;
    Widget[] leftKids = [
        VectorIcon(lucideSlidersHorizontal(), 16),
        Label("UniConfig", LabelStyle.title3),
        Badge("v" ~ appVersion, BadgeVariant.outline),
    ];

    Widget[] rightKids = [
        StyledButton("Docs", ButtonVariant.plain, () @trusted { browse(appDocs); }),
        StyledButton("Settings", ButtonVariant.plain, () @trusted {
            sPtr.showAbout = !sPtr.showAbout;
            sPtr.view = sPtr.showAbout ? PanelView.settings : (sPtr.doc.merged !is null ? PanelView.editor : PanelView.home);
            bump(*sPtr);
        }),
        StyledButton(s.isDark ? "Light" : "Dark", ButtonVariant.secondary, () @trusted {
            sPtr.isDark = !sPtr.isDark;
            if (onToggleTheme !is null)
                onToggleTheme(sPtr.isDark);
            bump(*sPtr);
        }),
    ];

    return hintSurface(
        HStack(
            HStack(leftKids).spacing(8).alignItems(AlignItems.Center),
            Spacer(),
            HStack(rightKids).spacing(6).alignItems(AlignItems.Center)
        ).paddingXY(14, 6).height(44).width(Length.percent(100)).alignItems(AlignItems.Center),
        SurfaceRole.titleBar);
}

private bool matchesFilter(string hay, string lowerQ) @safe pure nothrow
{
    if (!lowerQ.length)
        return true;
    try
        return hay.toLower.canFind(lowerQ);
    catch (Exception)
        return false;
}

private void delegate() @trusted makeOpenDiscovered(PanelSession* s, DiscoveredConfig row)
{
    return () @trusted { openDiscoveredConfig(*s, row); };
}

private void delegate() @trusted makeOpenPath(PanelSession* s, string path)
{
    return () @trusted { loadDocumentPath(*s, path); };
}

private void delegate() @trusted makeOpenApp(PanelSession* s, string path, string schema)
{
    return () @trusted { loadDocumentPath(*s, path, schema); };
}

private Widget treeRow(string label, string caption, bool selected, void delegate() @trusted onClick, const(IconGlyph)* icon) @trusted
{
    Widget[] kids = [
        VectorIcon(icon, 14),
        VStack(
            Label(label, LabelStyle.secondary),
            caption.length ? Label(caption, LabelStyle.caption) : Label("", LabelStyle.caption)
        ).spacing(1).flexGrow(1).alignItems(AlignItems.Start)
    ];
    return hintSurface(
        HStack(kids).spacing(6).paddingXY(8, 6).width(Length.percent(100)).alignItems(AlignItems.Center)
            .focusable().cursor(CursorShape.Pointer).onClick(onClick),
        selected ? SurfaceRole.listRowSelected : SurfaceRole.listRow, false, 6);
}

private Widget buildCatalogTree(ref PanelSession s) @trusted
{
    auto sPtr = &s;
    const q = s.homeSearch.value.strip.toLower;

    Widget[] sideKids = [
        Label("Catalog", LabelStyle.caption),
        SearchField(s.homeSearch, "Find configs on this device…").width(Length.percent(100)),
    ];

    bool anyCli;
    string lastTool;
    foreach (row; s.discovered)
    {
        const r = row;
        const hay = r.toolTitle ~ " " ~ r.configTitle ~ " " ~ r.configPath ~ " " ~ r.description ~ " " ~ r.command ~ " " ~ r.surface;
        if (!matchesFilter(hay, q))
            continue;
        if (r.category == "engine")
            continue;
        if (!anyCli)
        {
            sideKids ~= Label("Command-line tools", LabelStyle.caption);
            anyCli = true;
        }
        if (r.toolId != lastTool)
        {
            lastTool = r.toolId;
            sideKids ~= Label(r.toolTitle, LabelStyle.caption);
        }
        const selected = s.view == PanelView.editor && !s.editingDuiDefaults && s.doc.path == r.configPath;
        const caption = r.configExists ? baseName(r.configPath) : "Create on open";
        auto icon = r.surface == "gui" ? lucideSettings() : lucideTerminal();
        sideKids ~= treeRow(r.configTitle, caption, selected, makeOpenDiscovered(sPtr, r), icon);
    }

    bool anyEngine;
    foreach (row; s.discovered)
    {
        const r = row;
        if (r.category != "engine")
            continue;
        const hay = r.toolTitle ~ " " ~ r.configTitle ~ " " ~ r.description;
        if (!matchesFilter(hay, q))
            continue;
        if (!anyEngine)
        {
            sideKids ~= Separator();
            sideKids ~= Label("Engines", LabelStyle.caption);
            anyEngine = true;
        }
        const selected = s.editingDuiDefaults;
        sideKids ~= treeRow(r.configTitle, r.toolTitle, selected, makeOpenDiscovered(sPtr, r), lucideCpu());
    }
    if (!anyEngine && matchesFilter("dui engine configurator defaults", q))
    {
        sideKids ~= Separator();
        sideKids ~= Label("Engines", LabelStyle.caption);
        sideKids ~= treeRow("DUI Engine Defaults", "defaults-v0.1.kdl", s.editingDuiDefaults, () @trusted {
            openDuiEngineConfigurator(*sPtr);
        }, lucideCpu());
    }

    bool anyApp;
    foreach (entry; s.apps)
    {
        const e = entry;
        if (!matchesFilter(e.displayName ~ " " ~ e.description ~ " " ~ e.appId ~ " " ~ e.category ~ " " ~ e.configPath, q))
            continue;
        if (!anyApp)
        {
            sideKids ~= Separator();
            sideKids ~= Label("Applications", LabelStyle.caption);
            anyApp = true;
        }
        const selected = !s.editingDuiDefaults && s.doc.path == e.configPath;
        sideKids ~= treeRow(e.displayName, e.category.length ? e.category : "App", selected,
            makeOpenApp(sPtr, e.configPath, e.schemaPath), lucideSettings());
    }

    bool anyRecent;
    foreach (rf; s.registry.files)
    {
        const p = rf.path;
        const lbl = rf.title.length ? rf.title : baseName(p);
        if (!matchesFilter(lbl ~ " " ~ p, q))
            continue;
        if (!anyRecent)
        {
            sideKids ~= Separator();
            sideKids ~= Label("Recent files", LabelStyle.caption);
            anyRecent = true;
        }
        const selected = !s.editingDuiDefaults && s.doc.path == p;
        sideKids ~= treeRow(lbl, p, selected, makeOpenPath(sPtr, p), lucideFileText());
    }

    if (sideKids.length <= 2)
        sideKids ~= Label(q.length ? "No catalog entries match your search." : "No participating configs yet.", LabelStyle.secondary);

    return hintSurface(
        ScrollView(VStack(sideKids).spacing(4).padding(10).width(Length.percent(100)).alignItems(AlignItems.Stretch))
            .width(Length.percent(100)).height(Length.percent(100)).clipContent(true).alignItems(AlignItems.Start),
        SurfaceRole.sidebar
    ).width(280).height(Length.percent(100));
}

private Widget buildWorkspace(ref PanelSession s) @trusted
{
    Widget right;
    if (s.view == PanelView.editor && s.doc.merged !is null)
        right = buildEditorPane(s);
    else
        right = buildHomePane(s);
    return HStack(buildCatalogTree(s), Separator(true), right)
        .flexGrow(1).width(Length.percent(100)).clipContent(true).alignItems(AlignItems.Stretch);
}

private Widget buildHomePane(ref PanelSession s) @trusted
{
    auto sPtr = &s;
    auto openRow = HStack(
        boundTextField(s.pathInput, "Path to JSON, JSON5, YAML, TOML, KDL, SDLang, INI, .npmrc, or .tfvars…", () @safe {
            () @trusted {
                if (sPtr.pathInput.value.length)
                    loadDocumentPath(*sPtr, sPtr.pathInput.value);
            }();
        }).width(Length.init).flexGrow(1),
        StyledButton("Open", ButtonVariant.accent, () @trusted {
            if (sPtr.pathInput.value.length)
                loadDocumentPath(*sPtr, sPtr.pathInput.value);
        }),
        StyledButton("Browse…", ButtonVariant.secondary, () @trusted {
            if (sPtr.onBrowseFile !is null)
            {
                const picked = sPtr.onBrowseFile("", "Open Configuration File");
                if (picked.length)
                {
                    sPtr.pathInput = picked;
                    loadDocumentPath(*sPtr, picked);
                }
            }
        })
    ).spacing(8).width(Length.percent(100)).alignItems(AlignItems.Center);

    auto content = VStack(
        Label("This device", LabelStyle.title1),
        Text("The tree on the left lists configs UniConfig can edit on this machine. Command-line tools appear when their executable is on PATH. Apps that ship their own catalog appear under Applications.")
            .fontSize(13).wrap(true).width(Length.percent(100)),
        Label("Open a file", LabelStyle.title2),
        openRow,
        Text("Pick a row in the catalog to open that tool's settings. Fallback specs are maintained in this repository until the upstream project takes ownership.")
            .fontSize(12).wrap(true).width(Length.percent(100))
    ).padding(20).spacing(14).width(Length.percent(100)).alignItems(AlignItems.Stretch);

    return ScrollView(content).flexGrow(1).height(Length.percent(100)).clipContent(true).alignItems(AlignItems.Start);
}

private Widget buildEditorPane(ref PanelSession s) @trusted
{
    auto sPtr = &s;
    ConfigFormOptions opts;
    opts.filterQuery = s.editorSearch.value;
    opts.onBrowsePath = s.onBrowseFile;
    opts.embedInScrollView = false;

    auto onChanged = () @trusted {
        sPtr.doc.dirty = true;
        if (sPtr.instantSave)
            saveDocumentCurrent(*sPtr);
        else
        {
            sPtr.status = "Modified (unsaved)";
            bump(*sPtr);
        }
    };

    Widget[] actionKids = [
        StyledButton("Save Now", ButtonVariant.accent, () @trusted { saveDocumentCurrent(*sPtr); }),
        StyledButton("Reload", ButtonVariant.bordered, () @trusted {
            if (sPtr.editingDuiDefaults)
                openDuiEngineConfigurator(*sPtr);
            else if (sPtr.doc.path.length)
                loadDocumentPath(*sPtr, sPtr.doc.path);
        }),
        StyledButton("Debug Dump", ButtonVariant.plain, () @trusted {
            sPtr.status = "Wrote " ~ writeDebugDump();
            bump(*sPtr);
        }),
    ];
    if (s.activeSpec.ownership == "fallback" && s.activeSpec.claimUrl.length)
    {
        const claim = s.activeSpec.claimUrl;
        actionKids ~= StyledButton("Ask maintainers to own this spec", ButtonVariant.secondary, () @trusted {
            browse(claim);
        });
    }
    else if (s.activeSpec.repository.length)
    {
        const repo = s.activeSpec.repository;
        actionKids ~= StyledButton("Open upstream repo", ButtonVariant.plain, () @trusted {
            browse(repo);
        });
    }

    auto actionsRow = HStack(
        HStack(actionKids).spacing(8).alignItems(AlignItems.Center),
        Spacer(),
        SearchField(s.editorSearch, "Find settings…").width(260)
    ).spacing(8).width(Length.percent(100)).alignItems(AlignItems.Center);

    Widget[] headerKids = [buildDocumentBanner(s.doc)];
    if (s.activeSpec.ownership == "fallback")
    {
        headerKids ~= Text("This is an in-house UniConfig spec stored in the UniConfig repository. Upstream developers can take ownership by shipping their own catalog.")
            .fontSize(12).wrap(true).width(Length.percent(100));
    }

    auto rightContent = VStack(
        headerKids ~ [
            actionsRow,
            buildConfigForm(s.doc.merged, onChanged, opts)
        ]
    ).padding(16).spacing(12).width(Length.percent(100)).alignItems(AlignItems.Stretch);

    return ScrollView(rightContent).flexGrow(1).height(Length.percent(100))
        .clipContent(true).alignItems(AlignItems.Start);
}

private Widget buildAboutScreen(ref PanelSession s) @trusted
{
    auto sPtr = &s;
    ensurePanelEssentials(s);
    auto section = buildAppEssentialsSection(s.essentials, s.updAutoCheck, s.updVerboseLogs, s.updFeedback);
    auto body = VStack(
        HStack(
            Label("Settings — Updates & Diagnostics", LabelStyle.title1),
            Spacer(),
            StyledButton("← Back", ButtonVariant.secondary, () @trusted {
                sPtr.showAbout = false;
                sPtr.view = sPtr.doc.merged !is null ? PanelView.editor : PanelView.home;
                bump(*sPtr);
            })
        ).width(Length.percent(100)).alignItems(AlignItems.Center),
        section
    ).padding(20).spacing(12).width(Length.percent(100)).alignItems(AlignItems.Stretch);
    return ScrollView(body).flexGrow(1).width(Length.percent(100)).clipContent(true).alignItems(AlignItems.Start);
}
