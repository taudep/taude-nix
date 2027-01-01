# nix-darwin config

Lives at `~/dev/repos/nix-darwin-config`. Used to set up Todd's Macs. Machine configs are
defined in `flake.nix` under `darwinConfigurations`:

- `Todds-MacBook-Neo` — personal laptop, user `taude`, fully set up.
- `headless-mini` — an always-on Mac mini with no screen, reached over SSH:
  `headless-mac` plus `dev-tools`.
- `dev-tools` — only the dev tools, for any other Apple silicon Mac.

Two modules in `modules/` can be used on any Mac, separately or together:

| Module | What it is |
|---|---|
| `headless-mac` | The machine: never sleeps, key-only SSH, Tailscale, Splash and Rex at boot |
| `dev-tools` | Editors, command-line tools, coding agents, shell, aliases, dotfiles |

The laptop is built by `mkDarwinConfig` in `flake.nix`: the base config in
`mkBaseConfig` (system defaults, keyboard remap, Homebrew list) plus a home-manager
module that links dotfiles from [dot-local](https://github.com/taudep/dot-local).
See "Setting up a new machine" below for how to add another.

## Apply the config

First time on a fresh Mac (nix-darwin not installed yet, so `darwin-rebuild` doesn't exist yet):

```sh
nix run nix-darwin/master#darwin-rebuild -- switch --flake ~/dev/repos/nix-darwin-config
```

Every time after that, `darwin-rebuild` is on PATH:

```sh
darwin-rebuild switch --flake ~/dev/repos/nix-darwin-config
```

Do not prefix with `sudo` — `darwin-rebuild` elevates internally as needed. If the
flake's default config name (matched by hostname) isn't the one you want, target it
explicitly: `darwin-rebuild switch --flake ~/dev/repos/nix-darwin-config#<name>`.

On a brand-new Mac, install Homebrew itself (https://brew.sh) before the first switch —
nix-darwin manages *packages* through Homebrew but doesn't install Homebrew itself.

## Setting up a new machine

1. Clone this repo on the new machine: `git clone https://github.com/taudep/taude-nix ~/dev/repos/nix-darwin-config`.
2. Find its real hostname: `scutil --get LocalHostName`.
3. In `flake.nix`, add a new `darwinConfigurations.<hostname>` entry calling
   `mkDarwinConfig`, so a plain `darwin-rebuild switch` (no `#name`) picks it up
   automatically.
4. Check `whoami` on that machine and pass it as `username` to `mkDarwinConfig`.
5. If it's an Intel Mac, also pass `hostPlatform = "x86_64-darwin";`.
6. Pick or write a home-manager module for it: reuse `homeHMModule` if
   its dotfile needs match the laptop's, or write a new module following the same
   pattern and pass it as `hmModule`. If it needs its own additional Homebrew
   packages, put them in a new module and pass it via `extraModules`.
7. Install Homebrew if it isn't already there, then run the first-time bootstrap command
   above.
8. If that machine needs dotfiles/settings not yet in
   [dot-local](https://github.com/taudep/dot-local), add them there first — copy the
   files in, commit, push — then reference them from `home.file` in the relevant
   home-manager module in `flake.nix`.
9. Commit and push whatever you changed in this repo back to `taudep/taude-nix` so
   it's captured for next time.

## Dev tools on any Mac

- **From nixpkgs:** neovim (with [LazyVim](https://www.lazyvim.org)), emacs, ripgrep, fd, fzf, bat, glow, jq, just, lazygit, go, mise,
  autojump, television (`tv`), starship.
- **From Homebrew:** codex, opencode, pi-coding-agent, gh, node, superfile
  (`spf`), uv. By default a switch
  installs what's missing and never upgrades.
- **Aliases:** `lg` lazygit, `v` nvim, `e` Doom Emacs, `cc` Claude Code, `oc` OpenCode.
- **Dotfiles from dot-local:** zsh, starship, git and Doom. A machine's own version of a
  file wins. To apply a dot-local change: push it, `nix flake update dot-local` here,
  push, switch. If Doom's files changed, also run `doom sync`.
- **Prompt:** `devTools.remotePrompt = true` shows the Mac's name in the bar and swaps the
  blue for orange, so a Mac used over SSH is easy to tell apart. On for `headless-mini`.
- **Skills for the coding agents:** [agentfiles](https://github.com/taudep/agentfiles) is cloned into
  `~/dev/repos`, where every repo goes, and its `install.sh` runs on each switch. To
  update: `git pull` there, then `./install.sh` if there are new skills.
- **LazyVim:** its starter config is linked into `~/.config/nvim`; plugins install the first
  time `nvim` opens. Add your own in `~/.config/nvim/lua/plugins/`.

**A Mac with no config of its own** (user `taude`): install Nix and Homebrew, clone this
repo, then `brew install gh && gh auth login` and:

```sh
export NIX_CONFIG="extra-experimental-features = nix-command flakes
access-tokens = github.com=$(gh auth token)"   # dot-local is private
nix run nix-darwin/master#darwin-rebuild -- switch --flake ~/dev/repos/nix-darwin-config#dev-tools
```

**A Mac with an entry here:** add `self.darwinModules.dev-tools` to its modules; for
one built with `mkDarwinConfig`, `extraModules = [ self.darwinModules.dev-tools ];`.

Claude Code and Doom Emacs install themselves: see `setup.sh` and `doom.sh` in the
`taude-headless-mac-setup` skill in [agentfiles](https://github.com/taudep/agentfiles).

## The headless Mac

`headless-mini` doesn't use `mkBaseConfig`, which removes apps and upgrades every
Homebrew package on each switch: here that could break a service.

- **System** settings come from the [headless](https://github.com/kunchenguid/headless)
  module, pinned to a commit with its own nixpkgs, so `nix flake update` for the laptop
  doesn't move it: change the commit in `flake.nix` instead.
- **macOS updates** download by themselves but wait to be installed, because installing
  restarts the Mac. Install them with `sudo softwareupdate --install --all --restart`.
- **Screen Sharing** is on, as a way in when SSH isn't.
- **Splash** serves a local model on `127.0.0.1:8000`; `splash.model` changes it.
- **Aliases:** `lcc` and `loc` run Claude Code and OpenCode on the local model.

To change it: edit, commit and push, then run the apply script on the mini, which pulls
this repo, builds as the user and asks for the admin password to switch:

```sh
ssh -t HOST '~/headless/setup.sh'
```

Add a login key under `headless.sshKeys` before you need it: password login is off.
First-time setup and health checks are in the `taude-headless-mac-setup` skill.

## What it does

- Nix itself is installed and managed by the Determinate Systems installer, not
  nix-darwin (`nix.enable = false`) — nix-darwin only manages the Mac-level config below.
- Installs packages listed in `environment.systemPackages` (currently `vim` and a
  nix-managed `emacs`, which Doom Emacs runs on top of via dotfiles from `dot-local`).
- Removes default Apple apps that live in `/Applications` or `/System/Applications`
  (Chess, Games, GarageBand, iMovie, Keynote, Mail, Maps, Numbers, Pages, Photo Booth,
  Safari) on every switch.
- Apps under `/System/Applications` are SIP-protected and can't be removed by a
  script even as root — the removal loop logs a skip for those rather than erroring;
  remove those by hand via Launchpad (click-and-hold the icon, click the X) if you
  want them gone.
- Installs global npm packages (currently `@bitwarden/cli`) via the activation
  script, once Homebrew's own `node` install has run.
- Manages Homebrew (`homebrew.enable`) with a base package list
  (`bat`, `fd`, `fmt`, `gh`, `git`, `glow`, `jq`, `node`, `ripgrep`, `superfile`, `tmux`,
  `uv`; casks `ghostty`, `cmux`).
  `onActivation.cleanup = "none"` so anything else installed via brew is left alone —
  it just isn't declaratively managed.
