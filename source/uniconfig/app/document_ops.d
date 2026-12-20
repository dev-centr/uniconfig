module uniconfig.app.document_ops;

import configui.dui.form : resetConfigFormStates;
import dui.engine_defaults : defaultDuiEngineDefaultsPath, duiEngineDefaultsSchemaJson,
    DuiEngineDefaults, saveDuiEngineDefaults;
import std.exception : enforce;
import std.file : exists, mkdirRecurse;
import std.format : format;
import std.path : baseName, dirName;
import uniconfig.app.paths : registryFile;
import uniconfig.app.session;
import uniconfig.core;

bool loadDocumentPath(ref PanelSession s, string path, string schemaOverridePath = null) @trusted
{
    if (!exists(path))
    {
        s.status = "Missing " ~ path;
        bump(s);
        return false;
    }
    try
    {
        s.doc = openDocument(path, s.ctx);
        if (schemaOverridePath.length && exists(schemaOverridePath))
        {
            s.doc.schema = loadSchemaFile(schemaOverridePath);
            s.doc.merged = mergeSchema(s.doc.instance, s.doc.schema);
        }
        registerOpened(s.registry, s.doc);
        saveRegistry(s.registry, registryFile());
        resetConfigFormStates();
        s.editingDuiDefaults = false;
        s.view = PanelView.editor;
        s.showAbout = false;
        s.editorSearch = "";
        auto miss = missingFields(s.doc.merged);
        s.status = format("%s  ·  %s  ·  %s unset field(s)",
            baseName(s.doc.path), formatName(s.doc.format), miss.length);
        bump(s);
        return true;
    }
    catch (Exception e)
    {
        s.status = "Failed: " ~ e.msg;
        bump(s);
        return false;
    }
}

/// Open (creating if absent) the shared DUI Engine Defaults KDL config with its embedded schema.
bool openDuiEngineConfigurator(ref PanelSession s) @trusted
{
    const p = defaultDuiEngineDefaultsPath();
    if (!exists(p))
    {
        DuiEngineDefaults d;
        const dir = dirName(p);
        if (dir.length && !exists(dir))
            mkdirRecurse(dir);
        saveDuiEngineDefaults(d, p);
    }
    try
    {
        auto doc = openDocument(p, s.ctx);
        doc.format = ConfigFormat.kdl;
        doc.schema = schemaFromJsonText(duiEngineDefaultsSchemaJson, "builtin:dui-engine-defaults");
        doc.merged = mergeSchema(doc.instance, doc.schema);
        doc.profile.title = "DUI Engine Defaults (v0.1)";
        doc.profile.id = "dui-engine-defaults";
        doc.profile.description = "Shared defaults for all DUI apps that retain engine defaults.";
        s.doc = doc;
        resetConfigFormStates();
        s.editingDuiDefaults = true;
        s.view = PanelView.editor;
        s.showAbout = false;
        s.editorSearch = "";
        s.status = "Editing DUI Engine Defaults (instant atomic save)";
        bump(s);
        return true;
    }
    catch (Exception e)
    {
        s.status = "Failed opening DUI defaults: " ~ e.msg;
        bump(s);
        return false;
    }
}

bool saveDocumentCurrent(ref PanelSession s) @trusted
{
    enforce(s.doc.path.length > 0, "No path — enter a save path first");
    try
    {
        saveDocument(s.doc);
        s.doc.dirty = false;
        s.status = "Saved " ~ baseName(s.doc.path);
        bump(s);
        return true;
    }
    catch (Exception e)
    {
        s.status = "Save failed: " ~ e.msg;
        bump(s);
        return false;
    }
}
