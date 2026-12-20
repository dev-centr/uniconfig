module uniconfig.app.paths;

import std.algorithm : splitter;
import std.file : exists, isDir, mkdirRecurse, thisExePath;
import std.path : buildPath, dirName;
import std.string : strip;
import uniconfig.core.registry : defaultConfigDir, defaultRegistryPath;

string bundledFallbackCatalogDir()
{
    auto nextToExe = buildPath(dirName(thisExePath), "fallback-catalog");
    if (exists(nextToExe) && isDir(nextToExe))
        return nextToExe;
    auto cwd = buildPath("fallback-catalog");
    if (exists(cwd) && isDir(cwd))
        return cwd;
    return nextToExe;
}

/// Legacy name — prefer `bundledFallbackCatalogDir`.
alias bundledProfilesDir = bundledFallbackCatalogDir;

string userConfigDir()
{
    auto d = defaultConfigDir();
    mkdirRecurse(d);
    return d;
}

string registryFile()
{
    return defaultRegistryPath();
}

string debugDumpPath()
{
    return buildPath(userConfigDir(), "debug-dump.txt");
}

string catalogIndexFile()
{
    import uniconfig.core : defaultCatalogIndexPath;
    return defaultCatalogIndexPath();
}

/// Locate ConfigUI / uniconfig executable: sibling, known install dirs, or PATH.
string findConfigUiExecutable()
{
    import std.process : environment;

    const exeDir = dirName(thisExePath());
    foreach (name; ["uniconfig.exe", "uniconfig"])
    {
        auto sibling = buildPath(exeDir, name);
        if (exists(sibling))
            return sibling;
    }

    version (Windows)
    {
        auto local = environment.get("LOCALAPPDATA", "");
        if (local.length)
        {
            foreach (sub; ["UniConfig Config Panel", "ConfigUI"])
            {
                auto installed = buildPath(local, "Programs", sub, "uniconfig.exe");
                if (exists(installed))
                    return installed;
            }
        }
    }

    auto pathEnv = environment.get("PATH", "");
    if (pathEnv.length)
    {
        version (Windows)
            enum sep = ";";
        else
            enum sep = ":";
        foreach (part; pathEnv.splitter(sep))
        {
            const p = part.strip;
            if (!p.length)
                continue;
            foreach (name; ["uniconfig.exe", "uniconfig"])
            {
                auto candidate = buildPath(p, name);
                if (exists(candidate))
                    return candidate;
            }
        }
    }
    return "";
}

bool configUiAlreadyInstalled()
{
    return findConfigUiExecutable().length > 0;
}
