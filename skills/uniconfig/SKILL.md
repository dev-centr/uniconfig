---
name: uniconfig
description: >-
  Use when inspecting, editing, validating, or registering application config
  files or shared DUI Engine Defaults with UniConfig (`uniconfig` FreeCLI CLI,
  `--json`, atomic locked writes, and schema-driven UI).
---

# UniConfig Agent Guide (FreeCLI + Skill)

Drive **UniConfig** directly with its one-shot `--json` CLI instead of a local MCP daemon.

## Common Commands

```powershell
uniconfig apps --json
uniconfig list --json
uniconfig get <file> <dotted.key> --json
uniconfig set <file> <dotted.key> <value> --json
uniconfig validate <file> --json
uniconfig dump <file>
uniconfig register-app --id org.example.app --name "Example" --config <path> --schema <schema.json> --format json
uniconfig unregister-app org.example.app --json
```

All writes use OS advisory locks + write-to-temp + atomic replace (`uniconfig.core.atomic_io`), preventing clobbering while apps are running. Open apps using `ConfigFileWatcher` reload changes automatically with 0% idle CPU.

## DUI Engine Defaults

Shared DUI defaults live at `%LOCALAPPDATA%\DevCentr\dui\defaults-v0.1.kdl` (POSIX: `~/.config/devcentr/dui/defaults-v0.1.kdl`). Edit them visually inside UniConfig's **DUI Engine Configurator** card or via `uniconfig set`.
