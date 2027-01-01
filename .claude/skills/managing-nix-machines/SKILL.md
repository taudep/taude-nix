---
name: managing-nix-machines
description: Use when changing, applying or debugging Todd's Mac setup through nix-darwin — editing dotfiles (zshrc, gitconfig, starship, doom), Homebrew packages, macOS defaults or per-machine settings; when a darwin-rebuild switch "didn't take", activation fails, or a home file is read-only; or when adding a new Mac.
---

# Managing Todd's Macs with nix-darwin

## Overview

Two repos make each Mac: **this flake** (`~/dev/repos/nix-darwin-config`, GitHub `taudep/taude-nix`) and **dot-local** (`taudep/dot-local`, plain files, flake input). Home files like `~/.zshrc` are symlinks into the read-only `/nix/store`; change the source, rebuild, switch. Never edit the symlinked file itself.

| Host (`darwinConfigurations.*`) | User | Home module | Extras |
|---|---|---|---|
| `Todds-MacBook-Neo` | taude | `homeHMModule` | — |
| `tprekaski-LG2HQNVP4H` (work) | tprekaski | `workHMModule` | `workBrewModule` |
| `headless-mini` (always-on Mac mini) | taude | — | `headlessModule` only, no `mkBaseConfig` |

Shared: `mkBaseConfig` (systemPackages, defaults, base Homebrew, `postActivation` script). Determinate Nix manages Nix (`nix.enable = false`), so `nix.settings` does nothing.

## Where a change goes

| Change | Edit |
|---|---|
| Both Macs, a dotfile | dot-local file, then push + `nix flake update dot-local` here |
| One Mac only, a few lines | that host's HM module: `".zshrc".text = builtins.readFile "${dot-local}/zsh/zshrc" + ''…'';` (work uses `zshrc.work`) |
| The headless Mac | `headlessModule`; Todd applies it with `ssh -t HOST '~/headless/setup.sh'` after the push |
| Homebrew both / work only | `mkBaseConfig.homebrew` / `workBrewModule` (`cleanup = "none"`: removing a brew from the list doesn't uninstall it) |
| A secret (API key, token) | **Never in nix.** `/nix/store` is world-readable and the flake is on GitHub. Use an untracked `~/.zshrc.local` sourced from zshrc, or Keychain / 1Password (`op`) at shell start. If one was pasted in chat, tell Todd to rotate it. |

**The flake reads dot-local from the lock, not from `~/dev/repos/dot-local`.** The local clone may be behind GitHub or dirty. To see what a build actually uses:
```sh
nix flake archive --json | jq -r '.inputs["dot-local"].path'   # locked source in the store
gh api repos/taudep/dot-local/contents/zsh --jq '.[].name'       # what GitHub has (git fetch may hang on credentials; gh works)
```

## The loop

1. Edit (see table).
2. **Build every host, not just this one**, since both share `mkBaseConfig` and dot-local (you can build the other Mac's config here):
   ```sh
   cd ~/dev/repos/nix-darwin-config && nix flake check --no-build
   nix build --no-link .#darwinConfigurations.Todds-MacBook-Neo.system
   nix build --no-link .#darwinConfigurations.tprekaski-LG2HQNVP4H.system
   nix build --no-link .#darwinConfigurations.headless-mini.system
   ```
   The flake only sees git-tracked files: `git add` a new file before building.
3. Try uncommitted dot-local edits: add `--override-input dot-local path:$HOME/dev/repos/dot-local` to build/switch. Only if that clone is up to date with GitHub, or other files silently revert.
4. **Switch: Todd runs it in his terminal.** It asks for his password, which your Bash tool can't supply (`! cmd` has no TTY either). No `sudo`; `darwin-rebuild` elevates itself. Ask for a log you can read:
   ```sh
   darwin-rebuild switch --flake ~/dev/repos/nix-darwin-config 2>&1 | tee /tmp/darwin-switch.log
   ```
   The other Mac: Todd commits and pushes, then `git pull` + switch there.
5. Verify (below), then offer to commit. Commit/push only when Todd says.

## Verify, and when a switch "didn't take"

```sh
readlink /nix/var/nix/profiles/system   # newest generation built
readlink /run/current-system            # generation actually activated
readlink ~/.zshrc; tail ~/.zshrc        # which home-manager-files, and its content
zsh -ic 'echo $VAR'                     # a fresh shell; the old one never re-reads zshrc
```

- **Profile moved but `/run/current-system` didn't** → activation aborted partway. Read `/tmp/darwin-switch.log` for the first error. Activation is one script, so a failing step stops everything after it, including home files. Example: `npm install` in `postActivation` died with `env: node: No such file or directory` (root's PATH has no Homebrew). Fix the step: give it PATH, make it `|| echo warning`, then switch again.
- **Neither moved** → build or eval failed: run the `nix build` above for the error.
- **Both moved, file unchanged** → the edit went to the wrong host's module, the wrong dot-local file, or a dot-local edit wasn't pushed and locked.
- **Wrong host built** → `scutil --get LocalHostName` must match a `darwinConfigurations` name, or pass `#<name>`.
- `home-manager` refusing to clobber an existing file → it renames it `*.backup` (`backupFileExtension`); look for that file.

## New Mac

See README "Setting up a new machine": add a `darwinConfigurations.<LocalHostName>` entry, install Homebrew, then `nix run nix-darwin/master#darwin-rebuild -- switch --flake ~/dev/repos/nix-darwin-config`.

## Common mistakes

- Editing `~/.zshrc` directly (read-only, and overwritten on switch).
- Treating `~/dev/repos/dot-local` as what's deployed.
- Building only the current host, so the change breaks the other Mac.
- Telling Todd to `sudo darwin-rebuild`, or trying to run the switch yourself.
- Putting any secret in `flake.nix`, dot-local, or a `.text` block.
