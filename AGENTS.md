# AGENTS.md

## Tooling

- Toolchain versions are pinned in `kugi.toml` + `kugi.lock` (`kizu`, `zig`, `go`, `hyperfine`, `just`). System `clang` and host `rustc` / `cargo` are used alongside `kugi`.
- Run `kugi sync` once, then run all recipes through `just` (which wraps commands in `kugi exec`).
- Do not add Nix flakes, Homebrew scripts, or GitHub Actions workflows.

## Repository Policy & Single-Track Benchmarking

- `kizu-lang/bench` is public and maintained solely by the author (`CONTRIBUTING.md`, `.github/ISSUE_TEMPLATE/config.yml`). Pull request and issue creation is restricted to collaborators natively on GitHub (`COLLABORATORS_ONLY`), and external feedback belongs in GitHub Discussions.
- There are zero GitHub Actions workflows. All canonical published benchmarks come from a single deterministic track: Google Colab Linux x86_64 via `scripts/record-colab-snapshot.sh`, producing self-contained JSON snapshots in `results/colab/<YYYY-MM-DD>-<label>.json` (`valgrind --tool=callgrind` executed instructions `Ir`, exact build cache bytes, `.text` bytes, and static register spills).
- Verify downloaded release artifacts (such as `kugi`) against SHA-256 before extraction.
- Keep `scripts/colab-loop.sh` and `scripts/deterministic.py` (`collect` / `compare`) backwards-compatible for A/B optimization loops.

## Code Style

- Zero code comments (`//`, `/* */`, HTML `<!-- -->`, or `#` except line-1 shebang) in all new or edited source files (`.py`, `.sh`, `.rs`, `.kizu`, `.js`, `.css`, `.html`).
- Keep documentation minimal: `README.md`, `CONTRIBUTING.md`, `AGENTS.md` only.
- Never commit local absolute paths, machine usernames, or secrets.

## Verification

Before committing:

1. `just check` (builds runtime binaries, verifies identical outputs across all languages, runs `comment-lint`, validates `docs/data.json` and `docs/app.js`).
2. `gitleaks detect --no-banner` (must report 0 leaks).
