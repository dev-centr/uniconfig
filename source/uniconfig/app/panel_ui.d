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
    else if (s.view == PanelView.editor && s.doc.merged !is null)
        content = buildEditorScreen(s);
    else
        content = buildHomeScreen(s);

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
    if (s.view == PanelView.editor && s.doc.merged !is null)
    {
        leftKids ~= StyledButton("← Home", ButtonVariant.plain, () @trusted {
            sPtr.view = PanelView.home;
            sPtr.showAbout = false;
            bump(*sPtr);
        });
    }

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

private Widget buildHomeScreen(ref PanelSession s) @trusted
{
    auto sPtr = &s;
    const q = s.homeSearch.value.strip.toLower;

    // Built-in DUI Engine Configurator card (always visible on Home when matching search).
    Widget[] appCards;
    if (matchesFilter("dui engine configurator defaults scroll bounce rendering smoothing", q))
    {
        appCards ~= hintSurface(
            VStack(
                HStack(
                    VectorIcon(lucideCpu(), 22),
                    Label("DUI Engine Configurator", LabelStyle.headline),
                    Badge("Engine", BadgeVariant.accent),
                    Spacer()
                ).spacing(8).alignItems(AlignItems.Center).width(Length.percent(100)),
                Text("Customize shared scroll distance, smooth wheel animation, Apple/Android overscroll bounceback, scrollbar style, and rendering defaults for all DUI apps.")
                    .fontSize(12).wrap(true).width(Length.percent(100)),
                HStack(
                    StyledButton("Configure Engine Defaults", ButtonVariant.accent, () @trusted {
                        openDuiEngineConfigurator(*sPtr);
                    }),
                    Spacer(),
                    Label("defaults-v0.1.kdl", LabelStyle.caption)
                ).spacing(8).alignItems(AlignItems.Center).width(Length.percent(100))
            ).spacing(8).padding(16).width(Length.percent(100)).alignItems(AlignItems.Stretch),
            SurfaceRole.card, true);
    }

    foreach (entry; s.apps)
    {
        const e = entry;
        if (!matchesFilter(e.displayName ~ " " ~ e.description ~ " " ~ e.appId ~ " " ~ e.category, q))
            continue;
        appCards ~= hintSurface(
            VStack(
                HStack(
                    VectorIcon(lucideSettings(), 20),
                    Label(e.displayName, LabelStyle.headline),
                    Badge(e.category.length ? e.category : "App", BadgeVariant.outline),
                    Spacer()
                ).spacing(8).alignItems(AlignItems.Center).width(Length.percent(100)),
                Text(e.description.length ? e.description : e.configPath)
                    .fontSize(12).wrap(true).width(Length.percent(100)),
                HStack(
                    StyledButton("Open Settings", ButtonVariant.bordered, () @trusted {
                        loadDocumentPath(*sPtr, e.configPath, e.schemaPath);
                    }),
                    Spacer(),
                    Label(baseName(e.configPath), LabelStyle.caption)
                ).spacing(8).alignItems(AlignItems.Center).width(Length.percent(100))
            ).spacing(8).padding(16).width(Length.percent(100)).alignItems(AlignItems.Stretch),
            SurfaceRole.card, true);
    }

    Widget[] recentRows;
    foreach (rf; s.registry.files)
    {
        const p = rf.path;
        const lbl = rf.title.length ? format("%s — %s", rf.title, baseName(p)) : baseName(p);
        if (!matchesFilter(lbl ~ " " ~ p, q))
            continue;
        recentRows ~= hintSurface(
            HStack(
                VectorIcon(lucideFileText(), 16),
                VStack(
                    Label(lbl, LabelStyle.body),
                    Label(p, LabelStyle.caption)
                ).spacing(2).flexGrow(1).alignItems(AlignItems.Start),
                StyledButton("Open", ButtonVariant.bordered, () @trusted {
                    loadDocumentPath(*sPtr, p);
                })
            ).spacing(10).paddingXY(12, 8).width(Length.percent(100)).alignItems(AlignItems.Center),
            SurfaceRole.listRow, false, 6);
    }
    if (!recentRows.length)
        recentRows ~= Label(q.length ? "No recent files match your search." : "No recent config files yet. Use Open File… below or pick an app above.", LabelStyle.secondary);

    auto openRow = HStack(
        boundTextField(s.pathInput, "Path to JSON, JSON5, YAML, TOML, KDL, SDLang, INI, or .tfvars…", () @safe {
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
        VStack(
            Label("UniConfig Control Panel", LabelStyle.title1),
            Text("Edit registered app settings, shared DUI engine defaults, and schema-validated config files with atomic lock-safe writes.")
                .fontSize(13).wrap(true).width(Length.percent(100)),
            SearchField(s.homeSearch, "Find apps, engines, or config files…").width(Length.percent(100))
        ).spacing(6).width(Length.percent(100)).alignItems(AlignItems.Stretch),
        Label("Registered Apps & Engines", LabelStyle.title2),
        VStack(appCards).spacing(10).width(Length.percent(100)).alignItems(AlignItems.Stretch),
        Label("Open Config File", LabelStyle.title2),
        openRow,
        Label("Recent Files", LabelStyle.title2),
        VStack(recentRows).spacing(4).width(Length.percent(100)).alignItems(AlignItems.Stretch)
    ).padding(20).spacing(14).width(Length.percent(100)).alignItems(AlignItems.Stretch);

    return ScrollView(content).flexGrow(1).width(Length.percent(100)).clipContent(true).alignItems(AlignItems.Start);
}

private Widget buildEditorScreen(ref PanelSession s) @trusted
{
    auto sPtr = &s;

    // Left sidebar
    Widget[] sideKids = [
        StyledButton("← All Apps (Home)", ButtonVariant.plain, () @trusted {
            sPtr.view = PanelView.home;
            bump(*sPtr);
        }).width(Length.percent(100)),
        Separator(),
        Label("Engines & Apps", LabelStyle.caption),
        hintSurface(
            HStack(
                VectorIcon(lucideCpu(), 14),
                Label("DUI Engine Defaults", LabelStyle.secondary)
            ).spacing(6).paddingXY(8, 6).width(Length.percent(100)).alignItems(AlignItems.Center)
             .focusable().onClick(() @trusted { openDuiEngineConfigurator(*sPtr); }),
            s.editingDuiDefaults ? SurfaceRole.listRowSelected : SurfaceRole.listRow, false, 6),
    ];
    foreach (entry; s.apps)
    {
        const e = entry;
        const selected = !s.editingDuiDefaults && s.doc.path == e.configPath;
        sideKids ~= hintSurface(
            HStack(
                VectorIcon(lucideSettings(), 14),
                Label(e.displayName, LabelStyle.secondary)
            ).spacing(6).paddingXY(8, 6).width(Length.percent(100)).alignItems(AlignItems.Center)
             .focusable().onClick(() @trusted { loadDocumentPath(*sPtr, e.configPath, e.schemaPath); }),
            selected ? SurfaceRole.listRowSelected : SurfaceRole.listRow, false, 6);
    }
    if (s.registry.files.length)
    {
        sideKids ~= Separator();
        sideKids ~= Label("Recent Files", LabelStyle.caption);
        foreach (rf; s.registry.files)
        {
            const p = rf.path;
            const lbl = rf.title.length ? rf.title : baseName(p);
            const selected = !s.editingDuiDefaults && s.doc.path == p;
            sideKids ~= hintSurface(
                HStack(
                    VectorIcon(lucideFileText(), 14),
                    Label(lbl, LabelStyle.secondary)
                ).spacing(6).paddingXY(8, 6).width(Length.percent(100)).alignItems(AlignItems.Center)
                 .focusable().onClick(() @trusted { loadDocumentPath(*sPtr, p); }),
                selected ? SurfaceRole.listRowSelected : SurfaceRole.listRow, false, 6);
        }
    }

    auto sidebar = hintSurface(
        ScrollView(VStack(sideKids).spacing(4).padding(10).width(Length.percent(100)).alignItems(AlignItems.Stretch))
            .width(Length.percent(100)).height(Length.percent(100)).clipContent(true).alignItems(AlignItems.Start),
        SurfaceRole.sidebar
    ).width(240).height(Length.percent(100));

    // Right pane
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

    auto actionsRow = HStack(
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
        Spacer(),
        SearchField(s.editorSearch, "Find settings…").width(260)
    ).spacing(8).width(Length.percent(100)).alignItems(AlignItems.Center);

    auto rightContent = VStack(
        buildDocumentBanner(s.doc),
        actionsRow,
        buildConfigForm(s.doc.merged, onChanged, opts)
    ).padding(16).spacing(12).width(Length.percent(100)).alignItems(AlignItems.Stretch);

    auto rightPane = ScrollView(rightContent).flexGrow(1).height(Length.percent(100))
        .clipContent(true).alignItems(AlignItems.Start);

    return HStack(sidebar, Separator(true), rightPane)
        .flexGrow(1).width(Length.percent(100)).clipContent(true).alignItems(AlignItems.Stretch);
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
