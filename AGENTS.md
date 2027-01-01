# UniConfig Config Panel — agent notes

- Product name: **UniConfig Config Panel**. Binary: `uniconfig`. Sibling engine: `uniconfig-core`.
- Default GUI: dlangui `default` (git pin matching DevCentr). Experimental Vello lives on the dlang-supplemental dlangui `vello-windows` config + sibling `vello-d`; enable locally when that tree is next to the app. Do not fail CI on it.
- Fallback vocabulary: `fallback-catalog/` (bundled with app). Apps register their own catalogs via `registerCatalogSource`.
- Each participating profile that has hidden, deprecated, or expired keys must ship a `lifecycle` index (`*.keys.json`) with stage and support window. Schema stays the current vocabulary.
- Machine catalog: `fallback-catalog/discover.kdl` lists PATH-gated tools (npm, pnpm, bun, Git). Specs stay in-repo with `ownership fallback` until upstream ships a catalog. The left tree search filters this catalog, not the open file's fields.
- Binders: link:https://github.com/dev-centr/configui-binders[configui-binders] (`configui-dui` target, `configui-dlangui` default).
- User registry: `%LOCALAPPDATA%\UniConfig\registry.kdl` — never commit it.
- Docs contribute to docs.devcentr.org (`uniconfig` component). No second public Antora site.
- Version stamp: `source/uniconfig/app/versioninfo.d` must match git tags.
