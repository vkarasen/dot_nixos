---
name: template-methodology
description: How to build or improve a language template in this dotfiles repo — research-blessed library/pattern choices, the two-layer template, architecture-vs-business-logic split, and the verification loop. Use when asked to create, improve, or evaluate a template (e.g. the rust or python template), or to encode a language's blessed stack.
---

# Template methodology

The procedure for building or improving a language template (a flake that both
nixifies a language AND fills it with blessed code patterns). Derived from the
rust template build; validate/refine against each new language before treating
it as settled.

## 1. A template is two layers — fill whichever is missing
- **Nixification layer**: toolchain, devshell, formatter/linter, checks, cross-builds.
- **Blessed-codebase layer**: the language's canonical libraries + architecture,
  an example domain, and a tour. Most templates only do the first; the value is
  in the second.

## 2. Research, don't trust memory (including yours)
Treat the user's "gold standard" library list as hypotheses to verify against
current primary sources (package registries, docs, upstream repos). Stale calls
are common — e.g. nom→winnow (maintenance mode), serde_yaml→yaml_serde
(abandoned). Record a one-line "why" with a citation for every blessed choice.

## 3. Showcase, don't bolt on
Exercise every blessed library inside one coherent domain loop (parse → validate
→ compute → serialize), not as a toy demo per crate. Climb the abstraction ladder
to its peak (generics, traits, monomorphization) and stop before bespoke
performance ugliness.

## 4. Architecture vs business logic, with a falsifiable test
Split a domain-agnostic layer (engine/source/algorithms) from the domain
(model/grammar). Test: can the architecture layer be lifted into its own
module/crate unchanged? If a domain type leaks into it, the split is broken.

## 5. Illegal states unrepresentable; invariants in the data model
Enums for closed sets, validated newtypes, typestate machines. The type system is
the trust boundary — a deserialized value must be held to the same invariants as
a parsed one (the parser is just one entry point, not the source of truth).

## 6. The standard splits
- errors: typed in the library, presentational in the CLI
- logging: library emits, CLI configures
- runtime/executor: stays out of the library (async traits, never spawn)

## 7. Tests fill the type system's holes
unit (fixtures/cases) + property-based (round-trip / no-panic) + snapshot.

## 8. Verify with mechanical gates AND a blind review
build/test/lint/fmt + the language's package check, then an independent reviewer
that answers real questions from the docs alone and audits file:line citations.
A gate only counts when a fresh agent re-runs it from a clean state (no warmed
`target/`, no un-added files) and reports its own output; the author's
"all green" self-report is not evidence and must be re-derived before merge.

## 9. Version bumps: latest-that-works, report held-backs
Expect routine friction: stale manifest hashes, license allowlist entries, source
filters, doc-link breakage. These are expected, not setbacks.

## 10. Docs travel with the template, and are themselves reviewed
Ship a `project-tour` skill (design rationale) + example inputs + a README
walkthrough INSIDE the template; blind-review them.

## Using a template as a decision guide
When working in a language that has a template and no stronger signal (existing
code, explicit instructions), consult the template's blessed choices first. Each
language template is exposed as a north-star skill (e.g. `rust-template`) that
points at the template's store location.
