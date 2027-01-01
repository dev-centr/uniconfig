module uniconfig.app.versioninfo;

import std.string : strip;

enum string appName = "uniconfig";
enum string appDisplayName = "UniConfig Config Panel";
enum string appVersion = import("VERSION").strip;
enum string appTagline = "Schema-driven Control Panel for config files & engine defaults";
enum string appHomepage = "https://github.com/dev-centr/uniconfig";
enum string appDocs = "https://docs.devcentr.org/tools/uniconfig/";

string buildId()
{
    version (BuildId_CI)
        return "ci";
    else
        return "local";
}

string aboutLine()
{
    import std.string : format;
    return format("%s %s (build %s)", appName, appVersion, buildId());
}
