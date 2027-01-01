# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

A nix-darwin flake (`flake.nix`) that declaratively configures Todd's two Macs — a
personal laptop and an always-on Mac mini. For the laptop it removes default Apple apps, sets macOS
system defaults/keyboard remap, manages Homebrew packages, and hydrates dotfiles via
home-manager. It's the whole repo — there is no build step, package.json, or test
suite; `flake.nix`, `modules/` and `flake.lock` are the only source of truth.

Nix itself is installed and managed by the Determinate Systems installer, not
nix-darwin (`nix.enable = false` in the flake) — don't add `nix.settings.*` options,
they'd be silently ignored since nix-darwin isn't managing `/etc/nix/nix.conf`.

## Commands

Validate the flake after any edit (fast, evaluation only, no build):

```sh
nix flake check --no-build
```

Do a full build to catch build-time errors without touching the running system:

```sh
nix build .#darwinConfigurations.<name>.system --no-link --print-out-paths
```

Apply a config to the current machine. `darwin-rebuild` elevates internally as
needed — do not prefix with `sudo`:

```sh
darwin-rebuild switch --flake ~/dev/repos/nix-darwin-config
```

`<name>` above is one of the `darwinConfigurations` attribute names below (defaults to
matching the machine's hostname when omitted). First run on a machine with no
nix-darwin yet needs the bootstrap form instead, since `darwin-rebuild` doesn't exist
on PATH until after the first switch:

```sh
nix run nix-darwin/master#darwin-rebuild -- switch --flake ~/dev/repos/nix-darwin-config
```

## Architecture

`modules/` holds the parts any Mac can use; the laptop's pieces are in the `let` block
in `flake.nix`:

- `mkBaseConfig { username, hostPlatform }` — the nix-darwin system module for
  a laptop or desktop: app removal, `system.defaults`, keyboard, nix-managed Emacs (base for
  Doom), and the base Homebrew list (`bat`, `fd`, `gh`, `git`, `jq`, `node`,
  `ripgrep`, `superfile`, `tmux`, `uv`; casks `ghostty`, `cmux`). Parameterized so it can be
  reused for machines with different account names/architectures.
- `homeHMModule` — the laptop's home-manager module, which symlinks
  dotfiles. Sources files from the `dot-local` flake input
  (`github:taudep/dot-local`, `flake = false` — it's just raw files, not a flake) via
  `home.file.<path>.source = "${dot-local}/...";`.   `home-manager.backupFileExtension = "backup"` is set at the `mkDarwinConfig` call
  site so real pre-existing dotfiles get backed up instead of blocking activation the
  first time a machine switches.
- `mkDarwinConfig { username, hostPlatform, hmModule, extraModules }` — wires the base
  config, any `extraModules` (per-machine additions; none in use now), and the given `hmModule` together
  into a `nix-darwin.lib.darwinSystem`. This is what each `darwinConfigurations.<name>`
  output calls, except `headless-mini`.
- `modules/dev-tools.nix` — editors, CLI tools, agents, shell, aliases, dotfiles. Works
  on any Mac that sets `system.primaryUser` and that user's home, so keep anything about
  a machine's role out of it. Its dotfiles are `mkOverride 1100`, so a machine's own
  version wins, and git config goes in `~/.config/git/config` because `gh` writes its
  login helper to `~/.gitconfig`.
- `modules/headless-mac.nix` — the always-on Mac: SSH, power, Tailscale, and the Splash
  and Rex LaunchDaemons. Separate from `mkBaseConfig`, whose `upgrade = true` and app
  removal suit a laptop, not a server. Built with the `headless` input's own nix-darwin
  and nixpkgs. This repo is public, so keep the real hostname and addresses out of it.

`darwinConfigurations` currently has two real machines:

- `Todds-MacBook-Neo` — personal Mac, user `taude`, uses `homeHMModule`, no extra
  Homebrew modules.
- `headless-mini` — Mac mini, user `taude`, `headless-mac` and `dev-tools`. The name doesn't match
  its hostname, so it is always given explicitly.
- `dev-tools` — not a machine: `modules/dev-tools.nix` alone, to apply on any other Mac.

Apart from `dev-tools`, every entry in `darwinConfigurations` is a real, applied machine. Per-machine differences should go
through `mkDarwinConfig`'s args (`username`, `hostPlatform`, `hmModule`,
`extraModules`) or by adding new params, not by hand-editing a duplicated module.

`system.primaryUser` and `users.users.${username}.home` must both be set for any
user-scoped option (Homebrew, home-manager) to evaluate — nix-darwin's home-manager
integration derives `home.homeDirectory` from `users.users.${username}.home`, it does
not accept it being set directly on the home-manager side.

### Related repos

- [`taudep/dot-local`](https://github.com/taudep/dot-local) — the actual dotfile
  contents (`zsh/`, `git/`, `starship/`, `doom/`), consumed by
  `homeHMModule` and `modules/dev-tools.nix`. It's private, so a machine needs a GitHub token
  to fetch it. Adding a new dotfile means adding the file there
  first, then adding a `home.file` entry here pointing at it.

### Activation script notes (`system.activationScripts.postActivation.text`, in `mkBaseConfig`)

Runs after Homebrew's own activation, so brew-installed binaries (e.g. `node`/`npm`)
are available by the time it runs. Two things it currently does beyond app removal:
apps under `/System/Applications` are SIP-protected and can't be `rm`'d even as root —
that loop expects `rm` to fail there and just logs a skip rather than erroring the
whole activation. The npm-global-install step probes both `/opt/homebrew/bin/npm`
(Apple Silicon) and `/usr/local/bin/npm` (Intel) since Homebrew's prefix differs by
architecture and activation scripts don't reliably inherit an interactive shell PATH.
