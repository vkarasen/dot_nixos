# Class-agnostic custom options (my.*). Declared under the `generic` class so
# the same option set is reusable by future nixos/darwin configs, not just home.
{
  flake.modules.generic.my-options = {lib, ...}: {
    options.my.is_private = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
    options.my.is_nixos = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether this configuration is evaluated inside a NixOS system, as
        opposed to a standalone home-manager configuration on an unknown or
        foreign host (nix-portable). Set true by the NixOS assembly
        (modules/flake/nixos-configurations.nix); the standalone
        homeConfigurations.vkarasen leaves it false. Gates NixOS-only context
        (systemd units, nixos-rebuild, /etc/NIXOS, disko/impermanence).
      '';
    };
    options.my.gui.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Derived capability flag: whether this configuration has a graphical
        desktop. Set true by the desktop aspect (modules/home/desktop.nix)
        when it is imported — importing the aspect IS the GUI statement, so no
        host hand-sets this. Read by consumers that react to display presence
        (e.g. the pi GUI-vs-TUI global-context split). A headless host simply
        does not import the desktop aspect.

        Home-manager namespace only: the setter is a home aspect, so the NixOS
        module system's copy stays false (nothing on the NixOS side reads it).
      '';
    };
    options.my.laptop.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Derived capability flag: whether this configuration is a laptop
        (battery + lid + suspend/resume power management). Set true by the
        laptop aspect (modules/home/laptop.nix) when it is imported. Read by
        aspects that need fine-grained laptop conditionals (e.g. the waybar
        battery module in modules/home/desktop.nix).

        Home-manager namespace only: the setter is a home aspect, so the NixOS
        module system's copy stays false.
      '';
    };
    options.my.privateWorkspace = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Whether the private (hidden) workspace is hidden from the UI: the
          waybar workspaces module, the SUPER+o fuzzy window picker, and the
          hyprshell alt-tab switcher. The workspace itself is a NAMED workspace
          and is always excluded from numbered-workspace cycling
          (cycle_skip_private in desktop.nix), because Hyprland does not number
          named workspaces.
        '';
      };
      name = lib.mkOption {
        type = lib.types.str;
        default = "hidden";
        description = ''
          Hyprland workspace NAME of the private workspace (arbitrary string;
          non-numeric names are fully supported). Referenced as a bare string —
          no "name:" prefix — by hl.dsp.focus / hl.dsp.window.move and the
          workspace rule.
        '';
      };
      key = lib.mkOption {
        type = lib.types.str;
        default = "9";
        description = ''
          Key bound under SUPER to focus the private workspace (SUPER+<key>,
          SUPER+SHIFT+<key> to send a window there). Independent of the
          workspace name.
        '';
      };
    };
    options.my.host = lib.mkOption {
      type = lib.types.str;
      default = "unknown";
      description = ''
        Machine identity for this configuration. Set from the host name by the
        NixOS assembly; "unknown" for the standalone home configuration.
        Gates machine-specific global context (e.g. laptop model).
      '';
    };
    options.my.configCheckoutPath = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "/home/vkarasen/nix/dot_nixos";
      description = "Canonical local checkout of this flake (the live git worktree). Set to null to let consumers autodetect.";
    };
    options.my.git.email = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "vkarasen@gmail.com";
    };
    options.my.portable = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
      };
      path = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = "~/nix/nix-portable";
      };
    };
    options.my.scratchArea = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "/tmp/scratch";
      description = ''
        Canonical scratch area for agents and scripts — temporary checkouts,
        clones, scratch files, and build artifacts that should not clutter the
        repo or the user's home. Exported as the SCRATCH_AREA env var by
        modules/home/scratch.nix. Defaults to /tmp/scratch; on machines with a
        small /tmp or /home, point this at a larger partition (e.g. a corporate
        data volume). A leading ~/ is expanded to the home directory at export
        time.
      '';
    };
    options.my.rclone = {
      mounts = lib.mkOption {
        type = lib.types.attrsOf (lib.types.submodule ({name, ...}: {
          options = {
            enable = lib.mkEnableOption "rclone target ${name}";
            type = lib.mkOption {
              type = lib.types.enum ["mount" "sync" "bisync"];
              default = "mount";
              description = "mount = cached FUSE mount; sync = one-way remote→local; bisync = two-way sync with conflict handling.";
            };
            remote = lib.mkOption {
              type = lib.types.nonEmptyStr;
              description = "rclone remote path, e.g. `gdrive:` or `nextcloud:Music`.";
            };
            path = lib.mkOption {
              type = lib.types.nonEmptyStr;
              description = "Local path. mount: the mountpoint; sync/bisync: the local mirror directory. A leading ~/ is expanded.";
            };
            cacheDir = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Override the VFS cache dir (mount type only). Default ~/.cache/rclone.";
            };
            interval = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "systemd OnCalendar for sync/bisync (e.g. \"*:0/15\", \"hourly\"). OnCalendar takes a calendar event, not a bare time span — \"15min\" is invalid. null = run once at session start, no timer.";
            };
            extraArgs = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [];
              description = "Extra rclone flags passed verbatim.";
            };
          };
        }));
        default = {};
        description = "Declarative rclone targets. Each entry becomes a systemd user service (mount) or service+timer (sync/bisync).";
      };
    };
    options.my.worktrunk = {
      worktreeRoot = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = "~/code";
        description = ''
          Centralized root under which Worktrunk checks out every worktree,
          via the worktree-path template in modules/home/worktrunk.nix
          ("''${worktreeRoot}/.worktrees/{{ repo }}/{{ branch | sanitize }}").
          Keeping worktrees out of each repo's own directory tree avoids
          dirwalks/searches picking them up. Herdr's own worktree root
          (programs.herdr.settings.worktrees.directory, modules/home/herdr)
          is a deliberate SIBLING of this path, not the same directory, so
          the two creation mechanisms can never collide.

          A single repo can opt out of centralization by adding a
          [projects."host/owner/repo"] table with its own worktree-path key
          to the user's own ~/.config/worktrunk/config.toml (worktree-path is
          user-config only; it cannot be set from a repo's committed project
          config). An opted-out repo's worktrees are invisible to the
          autoPrune scan below, which only walks this root.
        '';
      };
      autoPrune = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Run a periodic backstop that discovers every repo with worktrees
            under worktreeRoot (and under herdr's sibling worktree root) and
            prunes the ones Worktrunk considers safe: identical to or already
            merged into the repo's default branch. It is structurally unable
            to remove a worktree with uncommitted changes (wt step prune has
            no --force), and it skips any worktree herdr currently shows as
            open in a workspace — and any worktree a live herdr pane or
            agent has its cwd equal to or inside. This is a backstop, not
            the primary cleanup path — the primary path is the herdr plugin
            that prunes on workspace close (see modules/home/herdr).
          '';
        };
        minAge = lib.mkOption {
          type = lib.types.str;
          default = "7d";
          description = ''
            Passed to `wt step prune --min-age`. A worktree younger than this
            is never a candidate, regardless of merge status — guards against
            a worktree that merely hasn't diverged yet, and against pulling a
            worktree out from under a paused-but-live session that hasn't
            committed. This is unrelated to the herdr plugin's on-close
            check, which has no age guard because closing the workspace is
            itself the deliberate "I'm done" signal.
          '';
        };
        schedule = lib.mkOption {
          type = lib.types.str;
          default = "daily";
          description = "systemd OnCalendar expression for the autoPrune timer.";
        };
      };
    };
    options.my.obsidian = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Enable Obsidian tooling and configure a singular environment-global
          vault for the current user/profile. The global vault is private to
          the current privilege domain; project-local vaults are discovered from
          repository-local instructions instead of enumerated here.
        '';
      };
      globalVault = {
        name = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = "vkarasen-vault";
          description = "Name of the environment-global Obsidian vault.";
        };
        dir = lib.mkOption {
          type = lib.types.nullOr lib.types.nonEmptyStr;
          default = null;
          description = ''
            Canonical LOCAL filesystem path to the environment-global Obsidian
            vault. When null, the home-manager aspect resolves this to
            "''${config.home.homeDirectory}/''${globalVault.name}". The
            remote storage location (gdrive/nextcloud) is NOT configured here
            — modules/home/rclone.nix owns the remote↔local sync mapping (see
            the `vault` target there and the rclone-mounts skill).
          '';
        };
        dailyDir = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = "daily";
          description = "Vault-relative directory for daily scratchpad notes.";
        };
        templatesDir = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = "templates";
          description = "Vault-relative directory for Obsidian templates.";
        };
        attachmentsDir = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = "attachments";
          description = "Vault-relative directory for screenshots and attachments.";
        };
      };
    };
    options.my.copilot.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable GitHub Copilot integration (neovim, CLI, pi provider).";
    };
    options.my.pi.agentInvariants = lib.mkOption {
      type = lib.types.attrsOf lib.types.lines;
      default = {};
      description = ''
        Non-negotiable rules that apply in every context and at every stage,
        rendered as a single "# Invariants" block at the top of
        ~/.pi/agent/AGENTS.md.

        This is deliberately separate from globalAgentPolicies. Delegated
        subagents do not inherit the operator's global context file
        (pi-subagents defaults inheritGlobalContext to false), so anything a
        child must never get wrong has to be injected into the child's own
        prompt. Keeping invariants in their own option makes that block
        reusable instead of requiring the whole policy file to be re-read.

        Admission is strict, because everything here competes for attention in
        every session:

        - It must be a PROHIBITION, not a procedure. "How to do X well" is
          stage-specific and belongs in globalAgentPolicies, a capability
          bundle, or a skill, where it is loaded only when X is happening.
        - It must not be enforceable structurally. A rule a guardrail can
          enforce (a permission gate, a withheld tool) should be enforced
          there and deleted from prose entirely.
        - It must be terse. Full sections belong in globalAgentPolicies.

        Values are string-only: unlike globalAgentPolicies these are also
        destined for subagent prompts, where a sops path decrypted at
        activation time is not available. Keys are sorted alphabetically;
        use numeric prefixes.
      '';
      example = lib.literalExpression ''
        {
          "00-nix-store" = "**Never brute-force the Nix store.** ...";
        }
      '';
    };

    options.my.pi.globalAgentPolicies = lib.mkOption {
      type = lib.types.attrsOf (lib.types.either lib.types.lines lib.types.path);
      default = {};
      description = ''
        Named policy sections merged into ~/.pi/agent/AGENTS.md, which pi
        loads as global always-on instructions at startup (not opt-in like
        a skill).

        These sections are for the interactive/orchestrating session. They may
        be long and may exercise judgment. Rules that must reach a delegated
        subagent as well belong in my.pi.agentInvariants instead, which is
        rendered ahead of these and is separately reusable.

        Keys are sorted alphabetically before concatenation, so
        use numeric prefixes to control order:
          "00-nix-workspace"       – base Nix exploration policy (defined here)
          "10-scripting"           – scripting runtime preference (defined here)
          "15-collaboration"       – collaboration / scope-control policy (defined here)
          "18-documentation-drift" – quick documentation-adoption reminder (defined here)
          "90-corporate"           – add in the corporate flake for site-specific rules

        Each value can be either:
        - A string (lib.types.lines): public inline policy section, merged
          additively when multiple modules set the same key.
        - A path: points to a sops-encrypted markdown file whose decrypted
          content becomes the section body at activation time. Path values
          are ignored when my.is_private is false.
      '';
    };

    options.my.pi.privateSkills = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      default = {};
      description = ''
        Private pi skills whose content must not appear in plaintext in the
        public git repository. Each key is the skill name (lowercase, hyphens
        only); each value is a path to a sops-encrypted file containing the
        full SKILL.md content.

        At activation time (only when my.is_private is true), the encrypted
        content is decrypted and materialized into
        ~/.pi/agent/skills-private/<name>/SKILL.md.
      '';
    };

    options.my.pi.mcpServers = lib.mkOption {
      type = lib.types.attrsOf (lib.types.attrsOf lib.types.raw);
      default = {};
      description = ''
        MCP servers exposed to pi via ~/.pi/agent/mcp.json (pi's built-in MCP
        configuration). Each key is a server name; each value is a server
        definition in the standard mcpServers shape (command/args/env for
        stdio, or url/headers for HTTP; optional timeout, description,
        exposure, toolExposure). Multiple modules merge additively by server
        name; a single aggregation aspect folds the result into mcp.json.
      '';
    };
    options.my.pi.mcpProxyServers = lib.mkOption {
      type = lib.types.attrsOf (lib.types.attrsOf lib.types.raw);
      default = {};
      description = ''
        Stdio MCP server definitions (command/args/env) for the shared
        mcp-proxy singleton. Each key is a server name; each value is a server
        definition in the standard mcpServers shape (command/args/env). Unlike
        my.pi.mcpServers, these are written to the mcp-proxy config file
        (~/.config/pi-mcp/mcp-servers.json), not to ~/.pi/agent/mcp.json, and
        are spawned once by the pi-mcp-proxy systemd user service. pi connects
        to them over streamable HTTP via my.pi.mcpServers URL entries. Multiple
        modules merge additively by server name.

        No secrets here — this value is rendered into
        ~/.config/pi-mcp/mcp-servers.json and the world-readable Nix store.
        Credentials belong in sops + the server's own credentials file, never in
        env.
      '';
    };
    options.my.pi.mcpProxy.requireAuth = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Require bearer-token authentication on the shared mcp-proxy singleton
        (modules/home/pi/mcp-proxy.nix).

        When enabled, the proxy is patched with `--auth-bearer-token` and started
        with the value of the sops secret `mcp_proxy_auth_token`, and every URL
        entry in my.pi.mcpServers that points at the proxy gets a matching
        `Authorization: Bearer ...` header. The secret must exist in
        modules/home/sops/secrets/secrets.yaml before the switch that enables
        this — sops-nix fails activation on a declared-but-missing key.

        Disabled by default: no secret is declared, the proxy keeps serving
        unauthenticated on loopback, and mcp.json is unchanged.
      '';
    };
    options.my.pi.mcpProxy.environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      description = ''
        Extra environment variables for the pi-mcp-proxy systemd user service,
        inherited by every child MCP server it spawns. No secrets here — use
        sops for credentials, never this option.
      '';
    };
    options.my.pi.modelTiers = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          model = lib.mkOption {
            type = lib.types.nonEmptyStr;
            description = "Model id for this tier (bare, or provider-qualified).";
          };
          provider = lib.mkOption {
            type = lib.types.nullOr lib.types.nonEmptyStr;
            default = null;
            description = "Provider id. When set, mkAgent emits provider/model.";
          };
          thinking = lib.mkOption {
            type = lib.types.nullOr (lib.types.enum ["off" "minimal" "low" "medium" "high" "xhigh" "max"]);
            default = null;
            description = "Thinking level for agents on this tier (null = omit).";
          };
          subagentOnlyExtensions = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [];
            description = ''
              Extension paths/specs pi-subagents loads into every child of
              this tier in addition to any bundle `extensions:`. Unlike
              `extensions:`, this is additive — it never disables ambient
              extension discovery — and it survives a non-empty
              `extensions:` list. Use it for extension-registered providers
              and other ambient-only packages the tier's children require,
              so the tier's provider/model pair and the extension that
              serves it cannot drift.
            '';
          };
        };
      });
      default = {};
      description = ''
        Model tiers referenced by my.pi.agents.*.tier. Each tier bundles a
        model, optional provider, and optional thinking level so an agent
        selects a whole capability/price band at once instead of a raw model.

        The `orchestrator` tier additionally drives the interactive session's
        defaultModel / defaultProvider / defaultThinkingLevel, because you
        always drop into an orchestrator and delegate from there. Repointing
        that one tier moves both the session and the delegation routing.

        Defaults live in modules/home/pi/agents.nix and are the private
        deepseek ladder (§3 of docs/pi-subagents-rollout.md). They are NOT
        auto-derived from the hasCopilot/hasDeepseek/hasAnthropic ladder in
        default.nix — that ladder is only the fallback for when no tier is
        available. A consumer flake repoints tiers explicitly.

        Defaults are applied per FIELD, so a consumer flake can override one
        field, replace a whole tier, or add new tiers with a plain definition
        and inherit everything it did not mention. Do not wrap an override in
        mkForce; it is not needed. List-valued fields are replaced, not
        appended — restate the full list to extend one (this includes
        `subagentOnlyExtensions`).
      '';
    };

    options.my.pi.capabilityBundles = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          skills = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [];
            description = "Skill names (logical keys, resolved via skillPath).";
          };
          extensions = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [];
            description = "Extension/package names to load for the child.";
          };
          tools = lib.mkOption {
            type = lib.types.nullOr (lib.types.listOf lib.types.str);
            default = null;
            description = "Tool allowlist; null = omit (inherit ambient tools).";
          };
          mcpTools = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [];
            description = "MCP tools to select, rendered as mcp:-prefixed tools.";
          };
          policy = lib.mkOption {
            type = lib.types.lines;
            default = "";
            description = "Bundle policy prose injected into the agent prompt.";
          };
        };
      });
      default = {};
      description = ''
        Capability bundles: repo-independent units that declare skills,
        extensions, tools, and MCP selections together with the policy prose
        that goes with them. Agents compose bundles via my.pi.agents.*.bundles.

        Each axis maps onto a pi-subagents frontmatter field; mkAgent in
        modules/home/pi/_agents.nix renders them. See
        docs/pi-subagents-rollout.md §7 for the skill-naming caveat that makes
        the skillPath tree necessary.

        Defaults are applied per FIELD (see agents.nix), so a consumer flake
        overrides one field or adds a bundle with a plain definition and
        inherits the rest. List fields are replaced, not appended. Referencing
        a bundle key that does not exist is a hard error from mkAgent, which
        is the intended fast failure.
      '';
    };

    options.my.pi.agents = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          description = lib.mkOption {
            type = lib.types.nonEmptyStr;
            description = "One-line agent description (frontmatter description).";
          };
          tier = lib.mkOption {
            type = lib.types.str;
            description = "Key into my.pi.modelTiers for model/thinking.";
          };
          bundles = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [];
            description = "Keys into my.pi.capabilityBundles to compose.";
          };
          tools = lib.mkOption {
            type = lib.types.nullOr (lib.types.listOf lib.types.str);
            default = null;
            description = ''
              Baseline tool allowlist for this agent. null = omit the field and
              inherit ambient tools (NOT read-only). A list is a strict
              allowlist over built-in AND extension tools — name extension
              tools explicitly (their provider must also be in a bundle's
              extensions). Bundle `tools` are unioned into this list.
            '';
          };
          toolBudget = lib.mkOption {
            type = lib.types.nullOr (lib.types.submodule {
              options = {
                hard = lib.mkOption {
                  type = lib.types.int;
                  description = "Hard tool-call cap; after this, tools are blocked.";
                };
                soft = lib.mkOption {
                  type = lib.types.nullOr lib.types.int;
                  default = null;
                  description = "Optional soft cap that nudges before hard.";
                };
              };
            });
            default = null;
            description = ''
              Per-agent tool-call budget (read-only agents only — hard caps can
              strand half-applied edits). null = no budget.
            '';
          };
          permission = lib.mkOption {
            type = lib.types.attrsOf (lib.types.enum ["allow" "ask" "deny"]);
            default = {};
            description = ''
              Per-agent tool permission overrides. These override the global
              write/edit deny (subagentConfig.permissions.rules), which is how
              the investigator/executor re-allow write/edit inside their
              boundary. Bash is never gated (pi-subagents passes it through).
            '';
          };
          timeoutMs = lib.mkOption {
            type = lib.types.nullOr lib.types.int;
            default = null;
            description = ''
              Runtime deadline for this agent in milliseconds. Writers are
              bounded by this, not toolBudget (§5). This is also the hard
              wall-clock kill, so it caps how long a child can wait on a
              contact_supervisor ask: the effective wait is min(ask timeout,
              this). Keep >= the supervisor ask timeout for agents that may
              need to block on a decision.
            '';
          };
          toolTimeoutMs = lib.mkOption {
            type = lib.types.nullOr lib.types.int;
            default = null;
            description = ''
              Hard per-tool-call deadline, distinct from timeoutMs so a
              single hung tool (e.g. a bash call waiting on input) can be cut
              short without shrinking the whole-run window for a supervisor
              decision. contact_supervisor / intercom / bg_wait are exempt
              from this; they are NOT exempt from timeoutMs.
            '';
          };
          memory = lib.mkOption {
            type = lib.types.nullOr (lib.types.submodule {
              options = {
                scope = lib.mkOption {
                  type = lib.types.enum ["project" "user"];
                  description = ''
                    Memory namespace. project resolves under
                    <repo>/.pi/agent-memory/<path> and travels with the repo;
                    user resolves under ~/.pi/agent/agent-memory/<path> and is
                    shared across projects.
                  '';
                };
                path = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    Optional sub-path within the scope's agent-memory dir;
                    null = the scope root.
                  '';
                };
              };
            });
            default = null;
            description = ''
              Opt-in role-specific persistent memory (pi-subagents `memory`
              frontmatter). When set, the first 200 lines of the resolved
              MEMORY.md are injected into the child prompt each run, and a
              write-capable agent may append dated entries. null = none. The
              twin agent is the intended first user once its design settles.
            '';
          };
          prompt = lib.mkOption {
            type = lib.types.lines;
            default = "";
            description = "Role prompt body, after frontmatter and invariants.";
          };
          inheritProjectContext = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Keep inherited repo AGENTS.md/CLAUDE.md.";
          };
          inheritGlobalContext = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Also keep the operator's global AGENTS.md.";
          };
          inheritSkills = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Let the child see pi's full discovered skills catalog.";
          };
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "When false, the agent file is not emitted.";
          };
        };
      });
      default = {};
      description = ''
        Subagents to generate into ~/.pi/agent/agents/<name>.md. Each is a
        tier × bundle composition plus a role prompt. mkAgent injects
        my.pi.agentInvariants verbatim and sets inherit* explicitly.

        Built by phases 4/5 of docs/pi-subagents-rollout.md; this option is
        declared here so a consumer flake can add agents additively.

        Additive really means additive, but only because agents.nix applies
        its defaults per FIELD. A whole-attrset mkDefault would make a
        consumer's single new agent discard the entire base roster, and
        because a missing agent throws no error — it just stops being written
        to ~/.pi/agent/agents/ — that failure would be silent. If you ever
        touch how these defaults are declared, re-check that adding one agent
        downstream still leaves the base roster rendered.
      '';
    };
    options.my.homeConfigurationName = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = let
        user = builtins.getEnv "USER";
      in
        if user != ""
        then user
        else "vkarasen";
      description = "Name of the home configuration to use for LSP settings";
    };

    # Boot-mode + storage target for the shared boot/disks aspects. A host
    # chooses legacy (BIOS/CSM + GRUB) or uefi (lanzaboote + systemd-boot);
    # the boot and disks aspects branch on this. Migration path: docs/boot-modes.md.
    options.my.boot = {
      mode = lib.mkOption {
        type = lib.types.enum ["uefi" "legacy"];
        default = "uefi";
        description = ''
          Firmware boot mode this host installs for. "uefi" = lanzaboote +
          systemd-boot + a disko ESP; "legacy" = GRUB in BIOS/CSM mode + a
          disko bios_grub partition and an unencrypted /boot. troy is uefi;
          sarasti starts legacy and flips to uefi when Windows is retired.
        '';
      };
      resumeOffset = lib.mkOption {
        type = lib.types.nullOr lib.types.int;
        default = null;
        description = ''
          Physical offset of the btrfs swapfile for hibernation
          (boot.kernelParams resume_offset=). Per-host: compute after install
          with `btrfs inspect-internal map-swapfile -r /swap/swapfile`.
          null = hibernation not wired for this host yet.
        '';
      };
    };
    options.my.disks.mainDevice = lib.mkOption {
      type = lib.types.str;
      description = ''
        Whole system disk for this host, as a stable by-id path
        (/dev/disk/by-id/...), targeted by disko and (in legacy mode) by
        boot.loader.grub.device. No default on purpose: every host that
        imports the disks aspect must name its disk explicitly, so a default
        can never silently wipe the wrong device. Verify at install time with
        `ls -l /dev/disk/by-id/`.
      '';
    };
    options.my.disks.persistDevice = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Whole disk for a separate persistent LUKS device holding /persist and
        /home, so reinstalling mainDevice leaves them intact. Also a stable
        by-id path (/dev/disk/by-id/...); verify at install time with
        `ls -l /dev/disk/by-id/`. null = keep /persist and /home as btrfs
        subvolumes of the main cryptroot (single-disk hosts, e.g. troy).
      '';
    };
    options.my.disks.swapSize = lib.mkOption {
      type = lib.types.str;
      default = "32G";
      description = ''
        Size of the btrfs hibernation swapfile at /swap/swapfile (disko's
        swap.swapfile.size). Changing this does NOT recreate the swapfile on
        its own — disko only creates it when it does not already exist — so a
        size change is a manual live step: `swapoff /swap/swapfile`, delete the
        file, recreate it at the new size (`btrfs filesystem mkswapfile --size
        <size> /swap/swapfile`), `swapon`, then RE-COMPUTE `my.boot.resumeOffset`
        with `btrfs inspect-internal map-swapfile -r /swap/swapfile` and update
        the host file. Hibernation resume is broken between recreating the
        swapfile and updating resumeOffset (see docs/hibernation.md).
      '';
    };
    options.my.disks.skipPersist = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Keep the persistDevice OUT of disko while still declaring its LUKS
        device and the /persist + /home mountpoints. Use this for a reinstall
        of the system disk that must not touch the persistent disk (e.g. the
        legacy → uefi flip on sarasti, see docs/boot-modes.md): disko's create
        phase formats every disk the config declares, so the only safe way to
        leave cryptpersist alone is to stop declaring it.

        Set it *temporarily* — flip to true for the reinstall, back to false
        afterwards, so a normal install/repair keeps full disko ownership of
        the persist disk. false (the default) = disko owns and formats it.
      '';
    };
  };
}
