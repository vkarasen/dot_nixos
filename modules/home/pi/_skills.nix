{
  pkgs,
  ast-bro,
}: rec {
  mkAstBroSkill =
    pkgs.runCommand "ast-bro-skill" {
      buildInputs = [ast-bro.packages."x86_64-linux".default];
    } ''
            mkdir -p $out
            {
              cat << 'EOF'
      ---
      name: ast-bro
      description: Fast, AST-based code navigation and structural analysis. Explore codebases via signatures, call graphs, and import analysis. Use for understanding unfamiliar code, finding callers/callees, and token-budgeted context.
      user-invocable: true
      ---

      EOF
              ${ast-bro.packages."x86_64-linux".default}/bin/ast-bro prompt
            } > $out/SKILL.md
    '';

  # Wrap a skill source directory (one that already contains SKILL.md) into a
  # skill derivation. `src` can be external (e.g. from a flake input, so the
  # source of truth stays the pinned input and updates on `tack update <pin>`)
  # or repo-local (e.g. `./skills/version-control`). Wrapping is required
  # either way: passing a raw source path straight into settings.json yields a
  # store path that the GC can delete, silently hiding the skill from the
  # catalog.
  mkSourceSkill = name: src:
    pkgs.runCommandLocal "${name}-skill" {} ''
      mkdir -p "$out"
      cp -r ${src}/. "$out/"
    '';

  # Materialize this repo's blessed Rust template (templates/rust, git-tracked)
  # into an immutable store path. The skill below points at it, so the path
  # baked into SKILL.md is a real, readable directory — not a flake source path
  # that only exists while a flake is being evaluated.
  mkRustTemplate = src:
    pkgs.runCommandLocal "rust-template" {} ''
      mkdir -p "$out"
      cp -r ${src}/. "$out/"
      chmod -R u+w "$out"
    '';

  # North-star skill for Rust work: points at the materialized template. The
  # store path below is interpolated at build time, so the rendered SKILL.md
  # contains the literal resolved path.
  mkRustTemplateSkill = src: let
    template = mkRustTemplate src;
  in
    pkgs.writeTextFile {
      name = "rust-template-skill";
      destination = "/SKILL.md";
      text = ''
        ---
        name: rust-template
        description: North-star reference for Rust work. When working in a Rust codebase and a decision is not already constrained by existing code or explicit instructions, consult the blessed Rust template for the canonical crates, architecture, and patterns. Use when starting new Rust code, choosing a dependency, or wondering how this user structures a Rust project.
        ---

        # Rust template (north star)

        When you are in a Rust codebase and need to make a decision that the existing
        code or instructions do NOT already constrain — choosing a crate, structuring
        modules, error handling, logging, testing, async — do not invent from memory.
        Consult the blessed Rust template and extract the relevant knowledge.

        The template is at: ${template}

        It contains:
        - `.pi/skills/project-tour/SKILL.md` — the design rationale: why each crate was
          chosen, the architecture/business-logic split, the zero-cost techniques.
        - `examples/` plus a README walkthrough showing each feature in action.
        - full source: a `tally-core` library + `tally` CLI workspace demonstrating the
          blessed stack (serde/winnow/bon/nutype/rayon/tokio/clap/tracing/thiserror+
          miette/petgraph/ndarray; rstest/proptest/insta for tests).

        How to use it:
        1. Read the `project-tour` skill in the template for the rationale.
        2. For a concrete decision, find the matching section and apply the same choice
           unless the current repo already overrides it.
        3. Extract the pattern/crate and adapt it to the current codebase's conventions —
           do not copy code wholesale.
      '';
    };
}
