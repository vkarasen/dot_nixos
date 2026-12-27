---
name: corporate-pi-wiring
description: >
  Guidance for wiring the corporate home-manager configuration to import the
  private repo's pi facilities. Use this when changing the corporate flake's
  pi setup or when consuming this repo as an input.
user-invocable: true
---

# Corporate pi wiring

Use this skill when working in the corporate environment that consumes this
repository as an input. It explains how to import the private repo's pi
facilities and how to use the exposed wiring in the corporate flake.

Both flakes are under your control. This guide describes the agreed "special
sauce" protocol between them — a deliberately tight coupling that avoids the
boilerplate of a fully generic cross-flake API.

> **Subagents:** this file covers flake wiring only. For the subagent system —
> model tiers (including how to point them at `github-copilot` models),
> capability bundles, and adding agents — read **`SUBAGENTS.md`** alongside
> this file. Do that before touching `my.pi.*`; it documents a merge-semantics
> trap and an isolation rule that both fail in non-obvious ways.

---

## What the private flake exposes

After the refactor these outputs are available on `inputs.private`:

| Output | Type | What it is |
|---|---|---|
| `flake.homeModules.pi-module` | HM module (path) | Declares the `programs.pi-coding-agent.skills` option and wires it into `settings.skills`. Import this to use the structured option API instead of writing to `settings` directly. |
| `flake.pins` | Attrset of flake inputs | The private flake's tack-resolved, closed pin set (`nixpkgs`, `nixpkgs-stable`, `nixvim`, `home-manager`, `ast-bro`, …). Read this instead of reaching through `inputs.private.inputs.*` or declaring a `follows` edge. |
| `flake.lib.pi.mkSkills` | Function `{ pkgs, ast-bro } → attrset` | Returns `{ mkAstBroSkill, mkSourceSkill }` — the same derivation builders used by the private config. |
| `flake.modules.homeManager.*` | Attrset of HM modules | Full dendritic aspect store. Individual aspects can be cherry-picked or the whole set folded in. |
| `flake.modules.generic.*` | Attrset of HM modules | Class-agnostic modules, notably `my-options` which declares `my.is_private`, `my.git.email`, `my.portable.*`, `my.homeConfigurationName`. |
| `flake.overlays.pi-bun` | Overlay | Adds `pkgs.pi-bun` (single-file Bun build). Needed because the private `pi` aspect sets `package = pkgs.pi-bun`. |
| `flake.overlays.stable` | Overlay | Adds `pkgs.stable` (pinned nixpkgs-stable). |
| `flake.overlays.default` | Overlay | `stable` composed with `pi-bun`. |

**Key invariant:** `my.is_private` defaults to `false`. Private-only
behaviour in ssh, bash, and sops is still gated behind
`lib.mkIf config.my.is_private`. The pi aspect is **not** gated — its
settings are unconditional defaults that corporate can override with
`lib.mkForce` or extend via list merging. (This `mkForce` advice applies to
`settings` keys; the subagent options `my.pi.modelTiers` / `capabilityBundles`
/ `agents` use per-field defaults instead, where a plain definition wins — see
`SUBAGENTS.md` §3.)

---

## Step 1 — Add the private flake as an input

In the corporate `flake.nix`:

```nix
inputs = {
  # ... existing inputs ...

  private = {
    url = "github:vkarasen/dot_nixos";   # or path:/path/to/local/clone
  };
};
```

**Pins rule:** the corporate flake declares **no** `follows` edges and no
nixpkgs input of its own. It reads the private flake's closed pins off
`inputs.private.pins.<name>` — never transitively off
`inputs.private.inputs.<name>`, and never via `ast-bro.follows =
"private/ast-bro"` or any equivalent edge. The private flake derives `pins`
from its tack-resolved input set, so every pin name (`nixpkgs`,
`nixpkgs-stable`, `nixvim`, `home-manager`, `ast-bro`, …) is a plain
attribute: one closed set, one version, no lockstep maintenance.

Build the configured pkgs once from the pinned nixpkgs and use it for the
home-manager evaluation:

```nix
pkgs = import inputs.private.pins.nixpkgs {
  inherit system;
  config.allowUnfree = true;
  overlays = [ inputs.private.overlays.default ];
};
```

This must be the same pkgs that evaluates the corporate home-manager config:
the private `pi` aspect sets `programs.pi-coding-agent.package = pkgs.pi-bun`,
so without the overlay that reference fails.

---

## Step 2 — Home configuration assembly

The corporate flake's home-manager assembly (wherever it calls
`inputs.home-manager.lib.homeManagerConfiguration`) needs two additions:

### 2a. extraSpecialArgs

After the stage-2 refactor, **no private aspect requires any custom
`extraSpecialArgs`**. Every aspect that previously needed `std`, `ast-bro`, or
`nixvimOptions` now closes over those values from `inputs.*` at flake-parts
evaluation time — before the HM module function is ever called.

The only thing worth passing is `inputs` itself (as a convenience for any
future corporate aspects you write):

```nix
extraSpecialArgs = { inherit inputs; };
```

### 2b. modules list

```nix
modules =
  # Your own corporate aspects:
  builtins.attrValues config.flake.modules.homeManager

  # The pi option machinery from private (gives you the skills option):
  ++ [ inputs.private.flake.homeModules.pi-module ]

  # The generic option declarations from private (my.is_private etc.):
  ++ builtins.attrValues (inputs.private.flake.modules.generic or {})

  # Corporate identity:
  ++ [{ my.is_private = false; }];   # default, but explicit is cleaner
                                     # (needed for ssh/bash/sops gates; not for pi)
```

**Cherry-picking instead of the full store:**
If you want specific private aspects (e.g. just `tmux`, `git`, `neovim`) without
pulling in everything:

```nix
++ (with inputs.private.flake.modules.homeManager; [ tmux git neovim ])
```

Aspects that have no `inputs.*` or non-standard `extraSpecialArgs` dependencies
are safe to import this way with no further setup. Check the inventory below.

---

## Step 3 — Corporate pi aspect

Create `modules/home/pi.nix` (or `modules/home/pi/default.nix`) in the
corporate flake. This is the aspect that owns your corporate pi settings:

```nix
# Dendritic aspect: pi (home-manager class) — corporate variant.
{ inputs, ... }: {
  flake.modules.homeManager.pi = let
    # Use the same skill builders as the private config, against corporate pkgs.
    # mkSkills returns { mkAstBroSkill, mkSourceSkill }.
    buildSkills = pkgs: inputs.private.lib.pi.mkSkills {
      inherit pkgs;
      ast-bro = inputs.private.pins.ast-bro;   # closed pin from the private flake — same derivation
    };
  in {
    pkgs,
    lib,
    config,
    ...
  }: let
    skills = buildSkills pkgs;
  in {
    # _module.nix is already imported via homeModules.pi-module in the assembly;
    # no need to import it again here.

    config = {
      programs.pi-coding-agent = {
        enable = true;
        extraPackages = [ pkgs.nodejs pkgs.bun ];

        skills = {
          "ast-bro" = skills.mkAstBroSkill;
          # Add corporate-specific skills here, e.g.:
          # "my-corp-skill" = skills.mkSourceSkill "my-corp-skill" ./skills/my-corp-skill;   # dir with SKILL.md
          # "wiring" = skills.mkSourceSkill "corporate-pi-wiring"
          #              (inputs.private + "/skills/corporate-pi-wiring");
        };

        settings = {
          # Match the private theme for consistency, or override:
          theme = "catppuccin-mocha";
          quietStartup = true;

          # Do NOT set defaultProvider / defaultModel / defaultThinkingLevel
          # here. They are derived from the `orchestrator` model tier, because
          # you always drop into an orchestrator and delegate from there.
          # Setting them here would win on priority and silently decouple the
          # session you type into from the tier that routes delegation.
          # Repoint the tier instead — see SUBAGENTS.md §2c in this skill:
          #   my.pi.modelTiers.orchestrator = {
          #     model = "claude-sonnet-5";
          #     provider = "github-copilot";
          #     thinking = "medium";
          #     # Tier-level additive escape hatch for extension-registered
          #     # providers: added to every child, never disables ambient
          #     # extension discovery (unlike a bundle's `extensions`).
          #     subagentOnlyExtensions = [];
          #   };

          packages = [
            # Start with the private baseline and prune / extend:
            "npm:pi-worktrunk"
            "npm:pi-lens"
            "npm:pi-docparser"
            # ... add corporate-specific packages ...
          ];
        };
      };
    };
  };
}
```

**Tip — importing the wiring skill itself into the corporate pi config:**

The skill you are reading right now lives at
`skills/corporate-pi-wiring/SKILL.md` inside the private repo. You can wire
it into the corporate pi agent so it is always available there:

```nix
skills."corporate-pi-wiring" = skills.mkSourceSkill "corporate-pi-wiring"
  (inputs.private + "/skills/corporate-pi-wiring");
```

---

## Step 4 — external.nix: already pre-closed, nothing to do

`external.nix` imports HM modules from private-flake inputs (`catppuccin`,
`nix-index-database`, `nixvim`, `sops-nix`) and installs `ast-bro`. All of
those references live in the **outer** `{inputs, ...}:` flake-parts function
body, not inside the HM module function. By the time the corporate flake
accesses `inputs.private.flake.modules.homeManager.external`, the outer
function has already been applied with the private flake's inputs — the
module is a closed value.

No `follows`, no `extraSpecialArgs`, no action required. The catppuccin
theming, nix-index/comma, nixvim HM module, sops-nix module, and ast-bro
package all just work when you include `external` in the modules list.

No nixpkgs follows is needed — see Step 1: nixpkgs and pi-bun come from inputs.private.pins.nixpkgs + inputs.private.overlays.default.

---

## Aspect dependency inventory

Reference when deciding which private aspects to import:

| Aspect | extraSpecialArgs needed | Notes | is_private guarded |
|---|---|---|---|
| `git` | none | clean | partial (email) |
| `bash` | none | clean | ✓ (ssh-agent eval) |
| `ssh` | none | clean | ✓ (agent, private hosts) |
| `tmux` | none | clean | — |
| `lf` | none | clean | — |
| `worktrunk` | none | `std` closed at definition time | — |
| `television` | none | `nixvimOptions` closed at definition time | — |
| `neovim` | none | clean; needs nixvim HM module → include `external` | — |
| `sops` | none | clean; needs sops-nix HM module → include `external`; for corporate secrets setup see `modules/home/sops/README-corporate.md` in the private repo | ✓ (secrets file, secret decls) |
| `external` | none | all inputs pre-closed at flake-parts level | — |
| `pi` | none | inputs pre-closed; settings are unconditional `mkDefault` — override with `mkForce` or extend lists. Subagent options (`my.pi.*`) use per-field defaults; see SUBAGENTS.md §3 — and `package = pkgs.pi-bun` requires applying `flake.overlays.pi-bun` (or `default`) to the nixpkgs that evaluates the corporate config (see Step 1). | — |

---

## Verification

```bash
git add -A
nix flake check --no-build
nix build .#homeConfigurations.<name>.activationPackage --no-link
```
