module uniconfig.app.discover;

import std.algorithm : canFind, splitter;
import std.array : appender, replace;
import std.file : exists, isDir, mkdirRecurse, readText, write;
import std.path : absolutePath, buildPath, dirName;
import std.process : environment;
import std.string : indexOf, splitLines, startsWith, strip, toLower;
import uniconfig.app.paths : bundledFallbackCatalogDir;

struct DiscoverConfigSpec
{
    string id;
    string title;
    string[] pathTemplates;
    string profileId;
    bool createIfMissing;
}

struct DiscoverToolSpec
{
    string id;
    string title;
    string command;
    string surface;
    string category;
    string ownership;
    string repository;
    string claimUrl;
    string description;
    DiscoverConfigSpec[] configs;
}

struct DiscoveredConfig
{
    string toolId;
    string toolTitle;
    string command;
    string surface;
    string category;
    string ownership;
    string repository;
    string claimUrl;
    string description;
    string configId;
    string configTitle;
    string profileId;
    string configPath;
    bool commandFound;
    bool configExists;
    bool createIfMissing;
}

string homeDir()
{
    version (Windows)
        return environment.get("USERPROFILE", environment.get("HOME", ""));
    else
        return environment.get("HOME", "");
}

string expandConfigPath(string templ)
{
    if (!templ.length)
        return "";
    auto s = templ;
    auto home = homeDir();
    if (s.startsWith("$HOME"))
        s = home ~ s["$HOME".length .. $];
    s = s.replace("$HOME", home);

    string expandEnv(string input, char open, char close)
    {
        auto app = appender!string;
        size_t i;
        while (i < input.length)
        {
            if (input[i] == open)
            {
                auto end = input[i + 1 .. $].indexOf(close);
                if (end >= 0)
                {
                    auto name = input[i + 1 .. i + 1 + end];
                    auto val = environment.get(name, "");
                    if (!val.length && name == "XDG_CONFIG_HOME")
                    {
                        version (Windows)
                            val = "";
                        else
                            val = buildPath(home, ".config");
                    }
                    if (!val.length && name == "PNPM_CONFIG_HOME")
                    {
                        version (Windows)
                            val = buildPath(environment.get("LOCALAPPDATA", home), "pnpm", "config");
                        else
                        {
                            auto xdg = environment.get("XDG_CONFIG_HOME", "");
                            val = xdg.length ? buildPath(xdg, "pnpm") : buildPath(home, ".config", "pnpm");
                        }
                    }
                    app.put(val);
                    i += end + 2;
                    continue;
                }
            }
            app.put(input[i]);
            i++;
        }
        return app.data;
    }

    s = expandEnv(s, '%', '%');
    version (Windows)
        s = s.replace("/", "\\");
    return s;
}

bool commandOnPath(string command)
{
    if (!command.length)
        return true;
    string[] names = [command];
    version (Windows)
        names ~= [command ~ ".exe", command ~ ".cmd", command ~ ".bat", command ~ ".ps1"];

    auto pathEnv = environment.get("PATH", "");
    version (Windows)
        enum sep = ";";
    else
        enum sep = ":";
    foreach (part; pathEnv.splitter(sep))
    {
        auto dir = part.strip;
        if (!dir.length)
            continue;
        foreach (name; names)
        {
            auto candidate = buildPath(dir, name);
            if (exists(candidate))
                return true;
        }
    }
    return false;
}

private string unquote(string v)
{
    v = v.strip;
    if (v.length >= 2 && ((v[0] == '"' && v[$ - 1] == '"') || (v[0] == '\'' && v[$ - 1] == '\'')))
        return v[1 .. $ - 1];
    return v;
}

DiscoverToolSpec[] loadDiscoverCatalog(string path = null)
{
    auto file = path.length ? path : buildPath(bundledFallbackCatalogDir(), "discover.kdl");
    if (!exists(file))
        return [];
    return parseDiscoverKdl(readText(file));
}

DiscoverToolSpec[] parseDiscoverKdl(string text)
{
    DiscoverToolSpec[] acc;
    DiscoverToolSpec tool;
    DiscoverConfigSpec cfg;
    bool inTool;
    bool inConfig;

    void flushConfig()
    {
        if (inConfig && cfg.id.length)
            tool.configs ~= cfg;
        cfg = DiscoverConfigSpec.init;
        inConfig = false;
    }

    void flushTool()
    {
        flushConfig();
        if (inTool && tool.id.length)
            acc ~= tool;
        tool = DiscoverToolSpec.init;
        inTool = false;
    }

    foreach (raw; text.splitLines)
    {
        auto line = raw.strip;
        if (!line.length || line.startsWith("//") || line.startsWith("#"))
            continue;
        if (line == "}" || line == "};")
        {
            if (inConfig)
                flushConfig();
            else
                flushTool();
            continue;
        }
        if (!inTool && line.startsWith("tool ") && line[$-1] == '{')
        {
            auto name = unquote(line["tool ".length .. $ - 1].strip);
            tool = DiscoverToolSpec.init;
            tool.id = name;
            inTool = true;
            continue;
        }
        if (inTool && !inConfig && line.startsWith("config ") && line[$-1] == '{')
        {
            auto name = unquote(line["config ".length .. $ - 1].strip);
            cfg = DiscoverConfigSpec.init;
            cfg.id = name;
            inConfig = true;
            continue;
        }
        auto sp = line.indexOf(' ');
        if (sp <= 0)
            continue;
        auto key = line[0 .. sp].strip;
        auto val = unquote(line[sp + 1 .. $]);
        if (inConfig)
        {
            switch (key)
            {
            case "title":
                cfg.title = val;
                break;
            case "path":
                if (val.length)
                    cfg.pathTemplates ~= val;
                break;
            case "profile":
                cfg.profileId = val;
                break;
            case "create":
                cfg.createIfMissing = val.toLower == "true" || val == "1";
                break;
            default:
                break;
            }
        }
        else if (inTool)
        {
            switch (key)
            {
            case "title":
                tool.title = val;
                break;
            case "command":
                tool.command = val;
                break;
            case "surface":
                tool.surface = val;
                break;
            case "category":
                tool.category = val;
                break;
            case "ownership":
                tool.ownership = val;
                break;
            case "repository":
                tool.repository = val;
                break;
            case "claim-url":
                tool.claimUrl = val;
                break;
            case "description":
                tool.description = val;
                break;
            default:
                break;
            }
        }
    }
    flushTool();
    return acc;
}

string resolveConfigPath(const DiscoverConfigSpec cfg, out bool existsNow)
{
    existsNow = false;
    string first;
    foreach (templ; cfg.pathTemplates)
    {
        auto p = expandConfigPath(templ);
        if (!p.length || p.canFind("%") || p.canFind("$"))
            continue;
        try
            p = absolutePath(p);
        catch (Exception)
        {
        }
        if (!first.length)
            first = p;
        if (exists(p))
        {
            existsNow = true;
            return p;
        }
    }
    return first;
}

DiscoveredConfig[] discoverMachineConfigs(DiscoverToolSpec[] specs = null)
{
    if (specs is null)
        specs = loadDiscoverCatalog();
    DiscoveredConfig[] acc;
    bool[string] commandCache;
    foreach (tool; specs)
    {
        bool found;
        if (tool.command in commandCache)
            found = commandCache[tool.command];
        else
        {
            found = commandOnPath(tool.command);
            commandCache[tool.command] = found;
        }
        if (!found)
            continue;
        foreach (cfg; tool.configs)
        {
            bool existsNow;
            auto path = resolveConfigPath(cfg, existsNow);
            if (!path.length && cfg.profileId != "dui-engine-defaults")
                continue;
            if (!existsNow && !cfg.createIfMissing)
                continue;
            DiscoveredConfig row;
            row.toolId = tool.id;
            row.toolTitle = tool.title.length ? tool.title : tool.id;
            row.command = tool.command;
            row.surface = tool.surface;
            row.category = tool.category.length ? tool.category : "cli";
            row.ownership = tool.ownership;
            row.repository = tool.repository;
            row.claimUrl = tool.claimUrl;
            row.description = tool.description;
            row.configId = cfg.id;
            row.configTitle = cfg.title.length ? cfg.title : cfg.id;
            row.profileId = cfg.profileId;
            row.configPath = path;
            row.commandFound = found;
            row.configExists = existsNow;
            row.createIfMissing = cfg.createIfMissing;
            acc ~= row;
        }
    }
    return acc;
}

bool ensureConfigFile(string path)
{
    if (!path.length)
        return false;
    if (exists(path))
        return true;
    auto dir = dirName(path);
    if (dir.length && !exists(dir))
        mkdirRecurse(dir);
    write(path, "");
    return exists(path);
}

const(DiscoveredConfig)* findDiscoveredByPath(const DiscoveredConfig[] rows, string path)
{
    import std.path : filenameCmp;
    foreach (ref row; rows)
        if (row.configPath.length && filenameCmp(row.configPath, path) == 0)
            return &row;
    return null;
}

unittest
{
    auto specs = parseDiscoverKdl(`
tool "npm" {
    title "npm"
    command "npm"
    ownership "fallback"
    config "user" {
        title "User .npmrc"
        path "$HOME/.npmrc"
        profile "npmrc"
        create true
    }
}
`);
    assert(specs.length == 1);
    assert(specs[0].id == "npm");
    assert(specs[0].configs.length == 1);
    assert(specs[0].configs[0].profileId == "npmrc");
    assert(commandOnPath("") == true);
}
