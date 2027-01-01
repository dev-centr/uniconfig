module app;

import std.file : exists;
import uniconfig.app.cli;
import uniconfig.app.document_ops;
import uniconfig.app.dui_host;
import uniconfig.app.session;
import dui.cli_launch : CliLaunchSpec;
import dui.window.cli_launch_window : runCliWithLaunchWindow;
import tgc.gcobj;

int main(string[] args)
{
    int exitCode;
    string openPath;
    bool cliCommand = false;
    if (args.length > 1)
    {
        auto a = args[1];
        cliCommand = a == "--json" || a == "--version" || a == "-V" || a == "--help" || a == "-h"
            || a == "apps" || a == "list" || a == "dump" || a == "validate" || a == "get"
            || a == "set" || a == "register-app" || a == "unregister-app"
            || a == "register-catalog" || a == "unregister-catalog"
            || a == "debug-dump" || a == "discover";
        if (a.length && a[0] == '-')
            cliCommand = true;
    }
    if (cliCommand)
    {
        CliLaunchSpec spec;
        spec.toolName = "UniConfig";
        spec.designatedGuiTitle = "UniConfig Config Panel";
        return runCliWithLaunchWindow(spec, () {
            int code;
            string path;
            if (runCli(args, code, path))
                return code;
            return 0;
        });
    }
    if (runCli(args, exitCode, openPath))
        return exitCode;

    PanelSession session;
    initPanelSession(session, openPath);
    if (openPath.length && exists(openPath))
        loadDocumentPath(session, openPath);

    version (ConfigUIWindowed)
        runWindowedPanel(session);
    else
        runHeadlessPanel(session);
    return 0;
}
