# Web Agent Instructions

## TanStack Router Skills

This package installs `@tanstack/intent` locally. If the installed CLI is unavailable, report the missing dependency instead of downloading a replacement with `npx` or `bunx @latest`.

Before changing TanStack Router integration code, run the skill check from `web/`:

```bash
bunx --no-install --package @tanstack/intent intent list
```

Trigger this workflow for substantial changes to:

- files under `src/routes/`
- `src/main.tsx` router setup
- `src/routeTree.gen.ts` generated route wiring
- typed `Link`, `useNavigate`, `useSearch`, path parameters or route context
- route loaders, pending/error/not-found handling
- route-level code splitting or `autoCodeSplitting`
- the TanStack Router Vite plugin in `vite.config.ts`

When a listed local skill matches the task, load it before editing:

```bash
bunx --no-install --package @tanstack/intent intent load <package>#<skill>
```

Follow the loaded `SKILL.md` together with the repository-level `AGENTS.md` and `web/README.md`. Prefer the most specific matching skill; load additional skills only when the change spans multiple concerns.

Do not run or load these skills for simulator worker/WASM/Lua runtime changes, Canvas rendering, parking QR codecs, DAP packaging, or unrelated styling work unless the change also touches router integration.

`web/package.json` configures `intent.skills` as an allowlist for TanStack packages. Do not broaden that allowlist to unrelated packages without an explicit project need.
