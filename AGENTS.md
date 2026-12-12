# AGENTS.md

NixOS / home-manager configuration using the **dendritic pattern**. Read this
before editing anything under `modules/`.

> **Operational entry point:** for the decision tree to *find / change / add*
> anything in this config — and the host- and class-specific facts (impermanence,
> Secure Boot, sleep/power semantics, disk layout) — load the **`config-change`
> skill** (`.pi/skills/config-change/SKILL.md`). This file is the reference
> spec; the skill is the funnel on top of it.

## What this repo is

A flake-parts flake where **every `.nix` file under `modules/` is a flake-parts
module**, auto-imported by [`import-tree`](https://github.com/vic/import-tree).
`flake.nix` is a thin entry point and should stay that way:

```nix
outputs = { self, ... }@args:
  let
    tack = (import ./.tack) { overrides = args.tackOverrides or { }; };
    inputs = tack // { self = self'; };
    self' = self // { inherit inputs; };
  in
    tack.flake-parts.lib.mkFlake { inherit inputs; self = self'; } (tack.import-tree ./modules);
```

Inputs are declared in `.tack/pins.toml`, with locked revs in
`.tack/pins.lock.json`, and are managed with `tack add` / `rm` / `update` /
`freeze` rather than `nix flake lock --update-input`. A `core` group
co-updates `nixpkgs`, `nixpkgs-stable`, `home-manager` and `nixvim` in one
step, so the toolchain never drifts apart. `nixvim` deliberately has no
`follows` — it keeps its own nixpkgs.

Functionality is grouped into **aspects**: each file declares modules into the
flake-parts module store under `flake.modules.<class>.<name>`, where `<class>`
is `homeManager`, `nixos`, `darwin`, or `generic` (class-agnostic, reusable
anywhere). `import-tree` auto-**registers** every aspect; **selection** is
explicit: a host (`modules/hosts/<name>.nix`) lists the `nixos.*` aspects it
wants in `modules` and the `homeManager.*` aspects in `homeModules`, while the
standalone portable config opts into the universal `homeManager.core` bundle.

## Layout

```
flake.nix                         # thin: tack import + mkFlake (import-tree ./modules)
modules/
  flake/                          # flake-level wiring (NOT aspects)
    parts.nix                     # opt into flake.modules.<class>; systems; allowUnfree pkgs + flake.overlays (stable, pi-bun) + flake.pins (tack pin set); formatter
    home-configurations.nix       # portable config = homeManager.core + generic.* (TUI-only)
    nixos-configurations.nix      # per host: modules (nixos.*) + homeModules (homeManager.*) + generic.*
    home-modules.nix              # flake.homeModules.* — standalone HM modules for cross-flake import
    lib.nix                       # flake.lib.pi — skill derivation builders exposed as a library
    packages.nix                  # perSystem packages.nvim (built from modules/_nixvim)
    templates.nix                 # flake.templates
  options.nix                     # custom my.* options, class `generic` (reusable by home/nixos/darwin)
  nixos/                          # one aspect per file: flake.modules.nixos.<name>
    laptop.nix                    # system-side suspend/hibernate: lid, HibernateDelaySec, battery thresholds
    desktop.nix lock.nix ...      # compositor / lock greeter / boot / disks / etc.
  hosts/
    troy.nix                      # host manifest: `modules` (nixos.*) + `homeModules` (homeManager.*) — UEFI laptop
    sarasti.nix                   # same shape — legacy-BIOS desktop (dual-boots Windows; see docs/boot-modes.md)
  home/                           # one aspect per file/dir: flake.modules.homeManager.<name>
    core.nix                      # universal baseline: imports every always-on aspect below
    desktop.nix                   # GUI (laptop or not): apps, waybar, hyprlock — sets my.gui.enable
    laptop.nix                    # laptop idle/suspend: hypridle listeners — sets my.laptop.enable
    base.nix                      # identity, stateVersion, xdg, catppuccin
    external.nix                  # external input modules (nix-index, catppuccin, nixvim, sops) + ast-bro + registry
    git.nix bash.nix ssh.nix ...
    pi/ sops/ lf/ ...             # multi-file aspects (dir with default.nix)
  home/pi/
    default.nix                   # pi aspect (public skills, packages, templates)
    policies.nix                  # public AGENTS.md sections
    private.nix                   # private skills + policies (sops-backed, gated by my.is_private)
    skills-private/               # sops-encrypted .md files for private skills/policies
    _module.nix _skills.nix       # helpers (ignored by import-tree)
  home/neovim/
    default.nix                   # nixvim aspect (.pi-lens.json is a committed file at the repo root)
    _lsp-settings.nix             # single source of truth for LSP initializationOptions (vim + pi-lens)
  _nixvim/                        # shared nixvim module tree (NOT a flake-parts module — see pitfalls)
skills/
  corporate-pi-wiring/            # agent-ingestible wiring guide for the corporate flake (NOT under .pi/ — intentional)
```

Only `inputs` is threaded to home modules via `extraSpecialArgs` in
`modules/flake/home-configurations.nix`. Aspects that need a specific input
value (e.g. `nix-std.lib`, `ast-bro`) close over it at flake-parts evaluation
time in the outer `{inputs, ...}:` function — not as HM module function args.
This keeps every aspect self-contained and importable by other flakes without
extra wiring.

## Persistent storage for new aspects

Before reaching for gdrive, apply this preference order:

1. **Home-manager derivation** — if the data can be expressed as immutable
   Nix config, do that. It is reproducible, version-controlled, and always
   available at activation time.
2. **SOPS** — for secrets or credentials that must be injected at runtime.
3. **gdrive** — only for genuinely mutable post-bootstrap data that cannot
   be expressed as either of the above: user-generated content, app vaults,
   runtime caches, downloaded artifacts.

When gdrive is the right choice, point the aspect at
`config.my.rclone.mounts.gdrive.path` rather than inventing a new path under
`$HOME`.

Conventions:

- one top-level directory per app or domain
- keep unrelated apps in separate subtrees
- separate hand-managed content from generated/runtime content
- prefer `app-name/data/`, `app-name/cache/`, `app-name/vault/` as
  sub-layouts — not `settings/`, which should live in Nix config

This mount is **private** (gated by `my.is_private`), **post-bootstrap**
only — Home Manager must be able to evaluate and activate without it
being available — and **externally mutable**: treat writes as potentially
visible outside this machine and hard to undo.

See `modules/home/rclone.nix` for how the mount is wired and
`modules/options.nix` for the canonical `my.rclone.mounts` option.

## Looking up options & packages (do this FIRST)

Before you add or change **any** home-manager / NixOS / nix-darwin / nixvim
option or package in this repo, look it up to confirm the attribute path, type,
default, and that it exists in the pinned nixpkgs — do not guess option names.

Use the **`nix-search` skill** for this: it wraps `nix-search-tv`, which is
installed and configured in this repo (`modules/home/television/default.nix`).
Load that skill whenever a task involves finding or verifying a NixOS / Home
Manager / nixvim option or a nixpkgs package. Available indexes:

| Index | Use it to look up |
|-------|-------------------|
| `nixpkgs` | packages (for `home.packages`, `extraPackages`, etc.) |
| `home-manager` | `programs.*` / `services.*` home-manager options |
| `nixos` | NixOS module options (future native host) |
| `darwin` | nix-darwin options (future macOS host) |
| `nixvim` | nixvim plugin/option lookups (custom index wired in this repo) |

Quick check without the skill loaded:

```bash
nix-search-tv print --indexes home-manager | grep -i '<option>'
nix-search-tv preview --indexes home-manager --json '<option.path>'
```

## How to add things

### A home-manager aspect

First confirm the option names with the **`nix-search` skill** (index
`home-manager`; see [Looking up options & packages](#looking-up-options--packages-do-this-first)).
Then create `modules/home/<name>.nix`:

```nix
# Dendritic aspect: <name> (home-manager class).
{...}: {
  flake.modules.homeManager.<name> = {pkgs, config, lib, ...}: {
    # normal home-manager config here
  };
}
```

Then **select** it: add it to `modules/home/core.nix` (always-on tooling) or to
a host's `homeModules` list in `modules/hosts/<name>.nix` (machine-specific
capability). A home aspect that is selected nowhere is evaluated nowhere.
Need a value from a flake input (e.g. `nix-std.lib`, `ast-bro`)? Close over
it at flake-parts level — change the outer function from `{...}:` to
`{ inputs, ... }:` and bind the value in a `let` before the HM module
function:

```nix
{ inputs, ... }: {
  flake.modules.homeManager.<name> = let
    myLib = inputs.some-input.lib;
  in {pkgs, config, lib, ...}: {
    # use myLib here
  };
}
```

Do **not** add new values to `extraSpecialArgs` in `home-configurations.nix`
— that breaks cross-flake portability. The closure approach keeps every
aspect self-contained.

### Same concern across classes (the point of aspects)

Declare the variants **in the same file**, grouped together:

```nix
{...}: {
  flake.modules.homeManager.foo = { ... };
  flake.modules.nixos.foo       = { ... };   # when you add a NixOS host
  flake.modules.generic.foo     = { ... };   # class-agnostic (e.g. shared options)
}
```

In practice the repo splits a nixos+home concern into two files —
`modules/nixos/<name>.nix` + `modules/home/<name>.nix` (see `desktop` and
`laptop`) — because a host selects the two classes independently in its
`modules` / `homeModules` lists.

### A custom option

Add to `modules/options.nix` under `flake.modules.generic.my-options` so it is
reusable by future nixos/darwin configs, not just home.

### LSP settings (vim + pi-lens)

The canonical place for all LSP `initializationOptions` is
`modules/home/neovim/_lsp-settings.nix`. It has a recipe comment at the top
explaining the three files to touch when adding a server or changing options.
Do **not** add inline settings to `modules/_nixvim/lsp.nix` — that file now
imports from `_lsp-settings.nix`.

### pi packages / skills / prompt templates

See the **`pi-config` skill** (`.pi/skills/pi-config/SKILL.md`) — it is the
authoritative guide for everything under `modules/home/pi/`.

### Global always-on agent instructions

Pi loads `~/.pi/agent/AGENTS.md` at startup as **global standing instructions**
— always injected, not opt-in like a skill. This file is generated by
home-manager from **two** options (both declared in `modules/options.nix`,
generic class), rendered in this order:

1. `my.pi.agentInvariants` — one `# Invariants` block at the top. Prohibitions
   only, and only ones no guardrail can enforce for us. This is the block that
   also gets injected into delegated subagent prompts, which never see the rest
   of the file, so admission is strict: a **procedure** ("how to do X well")
   belongs in a policy section, a capability bundle, or a skill, where it loads
   only when X is happening; and anything a permission gate or a withheld tool
   can enforce should be enforced there and deleted from prose. String values
   only — a sops path decrypted at activation time is not available to a child.
2. `my.pi.globalAgentPolicies` — the policy sections. For the interactive
   session; may be long and may exercise judgment.

Both merge additively across modules, so the corporate flake can extend either.
See `docs/pi-subagents-rollout.md` for why the split exists.

In each attrset, every key becomes a named section; keys are sorted
alphabetically before concatenation, so use numeric prefixes to control order:

```
"00-nix-workspace"  — Nix exploration policy (defined in modules/home/pi/policies.nix)
"10-scripting"      — scripting runtime preference (defined in modules/home/pi/policies.nix)
"90-corporate"      — add in the corporate flake for site-specific rules
```

A value can be either:

- A **string**: public inline policy (merged additively when multiple modules
  set the same key). Appears plaintext in the git repo.
- A **path**: points to a sops-encrypted markdown file. Decrypted at activation
  time and appended to AGENTS.md. Only active when `my.is_private` is true.

```nix
# Public (string):
my.pi.globalAgentPolicies."00-nix-workspace" = ''
  # Nix workspace exploration policy
  ...
'';

# Private (path to sops-encrypted file):
my.pi.globalAgentPolicies."90-corp-workflows" = ./skills-private/corp-workflows.md;
```

The corporate flake can add keys freely (additive) or use `lib.mkForce` to
replace a base section. See the **`pi-config` skill** for full details.

### Private skills and policies

Content that should not appear in plaintext in the public repo — confidential
workflows, deployment procedures, internal system details — lives in
`modules/home/pi/skills-private/` as sops-encrypted files. At activation time
(only when `my.is_private` is true), the `pi-private` aspect decrypts them
and materializes them into `~/.pi/agent/skills-private/`.

To add a private skill or policy, use the **`edit-private-skill`** skill which
teaches the sops encrypt/edit/commit workflow. Briefly:

```bash
sops modules/home/pi/skills-private/<name>.md   # create + edit
# Then declare it in modules/home/pi/private.nix
```

See `modules/home/pi/private.nix` for the full implementation.

### A future NixOS or nix-darwin host

`modules/hosts/troy.nix` is the template: a host declares `modules` (the
`nixos.*` aspects it wants) and `homeModules` (the `homeManager.*` aspects it
wants); `modules/flake/nixos-configurations.nix` folds them into a NixOS system
with the home aspects nested under `users.vkarasen`. Keep shared logic in
`generic` aspects to avoid repetition across classes.

A new host must also set its own boot/storage facts in its
`flake.modules.nixos.<name>`: `my.boot.mode` (`"uefi"` | `"legacy"`),
`my.disks.mainDevice` (the whole system disk — use a stable
`/dev/disk/by-id/...` path; there is no default on purpose), and
`my.boot.resumeOffset` (`null` until the hibernation swapfile offset is
computed). `modules/nixos/boot.nix` and `modules/nixos/disks.nix` branch on
these; see `docs/boot-modes.md`.

## Pitfalls (these will bite you)

1. **Nix ignores untracked files.** This is a git flake; the fetcher only sees
   git-tracked files. After creating a new file you MUST `git add` it before
   `nix build`/`nix flake check` — otherwise it silently does not exist and you
   will chase a ghost. Symptom: a new output/aspect "isn't taking effect".

2. **`import-tree` ignores any path containing `/_`.** That is why
   `modules/_nixvim/` and `modules/home/pi/_module.nix` / `_skills.nix` are
   underscore-prefixed: they are consumed *by reference* (`import ../_nixvim`,
   `imports = [./_module.nix]`), not as standalone flake-parts modules. Helper
   files, libraries, and nixvim/neovim-class modules that are NOT flake-parts
   modules must live behind a `/_` path or they will be imported as top-level
   modules and break evaluation.

3. **`modules/flake/` files are flake-parts modules, `modules/home/` files are
   aspects.** Don't put `perSystem` / `flake.homeConfigurations` /
   `systems` inside a `home/` aspect, and don't put home-manager config directly
   in a `flake/` file (wrap it in `flake.modules.homeManager.<name>`).

4. **`nvim` is single-source.** `modules/_nixvim/` is imported by BOTH the
   standalone `packages.nvim` and the `neovim` home aspect. Edit nixvim config
   there once; both update.

5. **`unknown flake output 'modules'` from `nix flake check` is harmless** — it
   is the dendritic aspect store surfaced as a freeform flake output, not an
   error.

6. **Aspects consumed by a standalone wrapped package must not DEFINE `my.*`.**
   `modules/flake/wrapped-packages.nix` builds `packages.pi` from
   `flake.modules.homeManager.pi` *in isolation* — without
   `flake.modules.generic.my-options`. So a `my.foo = ...` definition inside
   `modules/home/pi/default.nix` fails with ``The option `my' does not exist``
   and breaks `nix flake check`, while `nix build
   .#homeConfigurations.vkarasen.activationPackage` stays green — the two
   commands do not test the same thing, which is why this hides.

   *Reads* guarded with `or` (`config.my.copilot.enable or false`) are fine;
   only definitions break. Put the definitions in a sibling aspect that the
   wrapper does not consume — `modules/home/pi/policies.nix` (policies) and
   `modules/home/pi/agents.nix` (subagent roster) both exist for exactly this
   reason. The same applies to any future aspect added to `homeModules` in
   `wrapped-packages.nix`.

   **Always run `nix flake check`, not just `nix build`, before calling a
   change done.**

7. **Home config belongs in home aspects, never on the NixOS side.** Per-user
   config goes in `modules/home/*.nix` (or `flake.modules.homeManager.*`), not
   `home-manager.users.vkarasen.*` in a `nixos/` aspect. The nested config in
   `nixosConfigurations` would still see it, but the generic
   `homeConfigurations.<user>@<host>` wiring in
   `modules/flake/nixos-configurations.nix` only sees `host.homeModules` —
   anything set on the `home-manager.users.*` path is silently missing from
   `nh home switch`. Same reason home config must live in a home aspect
   reachable from `host.homeModules` — either listed there directly or pulled
   in transitively by a bundle that is (e.g. `desktop` imports `stylix`).

## Google Drive bootstrap boundary

This repo is the only place where the private Google Drive mount is wired
up. Keep that mount strictly post-bootstrap:

- Home Manager must be able to evaluate, activate, and load secrets without
  the mount being available
- anything needed to bring the config online must live in the repo, the Nix
  store, or SOPS
- use gdrive only for data that is read or written after Home Manager is
  already online
- do not make activation or secret loading depend on the mount

## Git workflow for this repo

This is a **personal, solo config repo** — no collaborators, no review process.

Load the **`version-control` skill** for the full workflow (worktree tool
usage, Worktrunk config, hooks, merge/PR conventions). Repo-specific rules:

- Worktree by default for any non-trivial change; worktree lifecycle
  (`switch`/`merge`/`remove`) runs through the `worktrunk` tool, never `wt`
  through `bash`.
- **No GitHub PRs** — merge locally with the `worktrunk` tool and push to
  `main`. Commit, merge, and push each wait for explicit go-ahead.
- **Never force-push to `main`.** Multiple checkouts advance `origin/main`
  independently, so a rejected push is routine: fetch, rebase onto
  `origin/main`, resolve, push again.
- Skip the worktree only for genuinely trivial fixes (typos, one-liner config
  tweaks) where a plain `git commit` + `git push` on `main` is fine.

## Testing

```bash
git add -NA                                                 # pitfall #1: make new files visible to Nix without staging content
nix flake check                                             # full eval + templates
nix build .#nvim --no-link                                  # standalone neovim
nix build .#homeConfigurations.vkarasen.activationPackage --no-link
```

Format before committing: `nix run nixpkgs#alejandra -- modules flake.nix`
