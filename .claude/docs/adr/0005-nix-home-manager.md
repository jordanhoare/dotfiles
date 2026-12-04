# ADR 0005 - Package management and dotfile linking

## Context

Dotfiles and tools must be reproducible across macOS, Linux, and WSL with pinned versions, a single activation command, and no per-machine debugging.

## Decision

**Nix + Home Manager + Flakes** manage all packages and dotfile symlinks.

- All CLI tools declared in nixpkgs. `flake.lock` committed, pinning every version across all machines.
- `home.file` links config files from the repo to their target paths. Files stay as raw files in `home/`, `config/`, `bin/` - not generated from Nix expressions. Edit in repo, change is immediately live.
- Three named configurations in `nix/flake.nix`: `jordan@macos`, `jordan@linux`, `jordan@wsl`.
- **nix-darwin** manages macOS system-level config. Homebrew installs the macOS GUI apps that nixpkgs cannot build for darwin, through `homebrew.casks` in `nix/modules/macos.nix`. `cleanup = "zap"` makes that list authoritative. Every other GUI app is in nixpkgs.
- **winget** with `win/winget.json` covers Windows-native apps. winutil handles one-time Windows tweaks.

## Consequences

- `flake.lock` moves only through renovate pull requests, which ci builds before merge; `mise run upgrade` pulls the merged bump and applies it
- Never run `brew install` directly - declare casks in `nix/modules/macos.nix`
- A cask links its cli into `/opt/homebrew/bin`, as the `zed` cask does. `environment.systemPath` in `nix/modules/macos.nix` appends that directory to `PATH`, last, so a Homebrew binary never shadows a Nix or system one
- Adding a tool means editing the appropriate module and running `mise run apply`
