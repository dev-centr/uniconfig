module app;

import std.file : exists;
import uniconfig.app.cli;
import uniconfig.app.document_ops;
import uniconfig.app.dui_host;
import uniconfig.app.session;

int main(string[] args)
{
    int exitCode;
    string openPath;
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
