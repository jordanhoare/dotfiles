# Dotfiles - Claude Code Context

## What this repo is

Personal dotfiles for Jordan Hoare. Managed via Nix and Home Manager across three platforms: WSL (primary), native Linux (VMs), macOS.

## Repository structure

### Dotfile packages

| Package | Target | Contents |
|---|---|---|
| `home/` | `~` | `.zshrc`, `.zprofile`, `.zshenv`, `.zsh/`, `.ssh/config`, `.claude/`, `.codex/` |
| `config/` | `~/.config` | `git/`, `gh/`, `ghostty/`, `mise/`, `uv/`, `sheldon/`, etc. |
| `bin/` | `~/bin` | Personal executable scripts |
| `etc/` | `/etc` | `timezone`, `locale.conf` - Linux/WSL only, applied manually |

Only files declared in `nix/modules/base.nix` (or a platform module) are linked. Everything else in `~/.config/` is untouched.

### Claude skills

`home/.claude/skills/` is bucketed by lifecycle for navigation:

| Bucket | Holds |
|---|---|
| `plan/` | grill, grilling, prd, issue, wayfinder, prototype, research |
| `build/` | implement, implement-spec, tdd, deep-modules, review, pr, debug, merge-conflicts |
| `health/` | architecture, triage, setup, retro |
| `learn/` | teach, garden |
| `lang/` | uv, ruff, ty, dotnet, nix, mkdocs |
| `meta/` | ask, commits, domain, technical-writing, wait-what, wizard, writing-for-agents |

Claude Code only globs `skills/*/SKILL.md`, one level deep, so `base.nix` reads the
bucket tree and links every skill **flat** into `~/.claude/skills`. The buckets never
reach the harness. Adding a skill, or a whole new bucket, needs no Nix change.

### Nix modules

| File | Purpose |
|---|---|
| `nix/flake.nix` | Entry point - defines `darwinConfigurations.macos`, `homeConfigurations.linux`, `homeConfigurations.wsl` |
| `nix/flake.lock` | Committed - pins all package versions |
| `nix/modules/base.nix` | Imports the shared modules below, plus the packages and links every platform gets |
| `nix/modules/shell.nix`, `git.nix`, `dev.nix`, `cloud.nix`, `zed.nix`, `firefox.nix` | Shared modules, one per concern |
| `nix/modules/linux.nix` | Native Linux: GUI apps (Obsidian, Bitwarden, Hyprland) |
| `nix/modules/wsl.nix` | WSL: no GUI apps; those come from Windows via winget |
| `nix/modules/macos.nix` | macOS nix-darwin system config + nested home-manager user config |

### Windows

| File | Purpose |
|---|---|
| `win/winget.json` | Declarative Windows app list |
| `win/apply.ps1` | Windows body of `mise run apply`: winget import plus config links (ADR 0011, 0014) |
| `win/profile.ps1` | PowerShell profile (`dot`, `zed`, the `gh` identity wrapper), linked for PowerShell 7 and Windows PowerShell |
| `win/bashrc` | Git Bash `~/.bashrc`: the `gh` identity wrapper, which Claude Code shells also load |
| `win/mise.toml` | Windows global mise config, mirrors `config/mise/config.toml` minus the winget-owned and WSL-only tools, plus `luajit`, which Nix owns elsewhere |

### Non-managed directories

| Directory | Purpose |
|---|---|
| `.claude/docs/` | ADRs, glossary, context, agent instructions |
| `.github/renovate-config.json5`, `.github/workflows/renovate.yml` | Self-hosted Renovate: the pin policy and the daily run (ADR 0018) |
| `.github/wiki/` | Wiki pages synced to GitHub Wiki on push |

## Key tooling

| Tool | Role | ADR |
|---|---|---|
| Nix + Home Manager | Package management and dotfile linking | 0005 |
| nix-darwin | macOS system config + Homebrew shim | 0005 |
| winget | Windows-native app management | 0005 |
| Starship | Shell prompt | 0001 |
| Sheldon | Zsh plugin manager | 0001 |
| Ghostty + tmux | Terminal and multiplexer | 0003 |
| mise | Runtime version management | 0002 |
| uv | Python packages and virtualenvs | 0002 |

## Common operations

```bash
mise tasks        # list the four tasks; --hidden shows the steps they call
mise run apply    # install packages, link dotfiles, install git hooks (nix-darwin, Home Manager, or win/apply.ps1)
mise run secrets  # restore SSH keys from Proton Pass, then decrypt every *.sops file
mise run upgrade  # pull the merged renovate bumps, apply, then upgrade the unpinned tools
```

Renovate owns every pin: it opens a pull request for `flake.lock`, the mise `[tools]` tables, the GitHub Actions digests and the pre-commit hook revisions, and CI builds it. Never run `nix flake update` or `mise upgrade` by hand; merge the pull request and run `mise run upgrade`. Every mise pin is a full `x.y.z` (ADR 0018).

Tasks live under `.mise/` and replace the Makefile (ADR 0016). `.mise/config.toml` holds one-line tasks and never an `[env]` table; anything longer is a script in `.mise/tasks/`, as a `.sh` file with a `.ps1` pair when Windows needs it. Its `[tools]` table pins only the repo's own check tools; a tool the baseline in `config/mise/config.toml` also pins takes the baseline's version.

## New machine setup

```bash
curl -fsSL https://raw.githubusercontent.com/jordanhoare/dotfiles/main/install.sh | sh   # macOS, Linux, WSL
irm https://raw.githubusercontent.com/jordanhoare/dotfiles/main/install.ps1 | iex        # Windows
mise run secrets  # restores SSH keys, then decrypts every *.sops file
git remote set-url origin git@personal:jordanhoare/dotfiles.git
```

The entry script installs git and mise, clones the repo, and runs `mise run bootstrap`, which installs Nix, switches, and installs the baseline runtimes. mise is the only hand-installed program; Home Manager does not install it (ADR 0016).

Each Sops file decrypts directly to its target outside the repo, and a committed config includes it (`[includeIf]`, ssh `Include`), which no-ops when missing, so no second `mise run apply` pass is needed.

On WSL, clone to `/mnt/d/repositories/dotfiles` not `~/repositories/`. See ADR 0006.

## Adding tools

One installer per tool (ADR 0002): if mise can install it and a project may pin it, add it to `config/mise/config.toml` or the project's `mise.toml`. Otherwise edit `nix/modules/base.nix` (or the platform module) and run `mise run apply`. Never install tools manually, and never declare one tool in both.

## SSH and secrets

Private keys are never committed - restored from Proton Pass via `mise run secrets`.

An encrypted file is a `*.sops` file in the package matching its target: `home/<path>.sops` decrypts to `~/<path>`, `config/<path>.sops` to `~/.config/<path>`. One `.sops.yaml` rule encrypts them to `~/.ssh/personal`. `mise run decrypt` writes them all, on every platform; a committed config includes each (`[includeIf]` in `config/git/config`, `Include ~/.ssh/config.d/*` in `home/.ssh/config`). Add or change one with `sops edit <path>.sops`, never by editing the decrypted copy. The `sops` prek hook fails a commit that tracks an unencrypted `*.sops` file or the plaintext beside one (ADR 0017).

## What NOT to do

- Never commit plaintext git identity - `~/.config/git/private` lives outside the repo by design
- Never hardcode the private GitHub username in any public file
- Never declare a tool in both a Nix module and a mise config
- Never cite an ADR in code or config comments. The comment carries the why in its own words; ADR references live in `.claude/docs/`
- Never run `brew install` directly - declare casks in `nix/modules/macos.nix`
- Never use `/mnt/d` paths in shared zsh config - WSL-only

## Agent context

- `.claude/docs/context.md` - domain overview and scope
- `.claude/docs/glossary.md` - canonical terms
- `.claude/docs/adr/` - architectural decisions
