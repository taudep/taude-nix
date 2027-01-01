{
  description = "nix-darwin configs — Todds-MacBook-Neo (laptop) and headless-mini";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin.url = "github:nix-darwin/nix-darwin/master";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";
    home-manager.url = "github:nix-community/home-manager/master";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # Plain dotfiles repo, not a flake — just used as a source of files for
    # home-manager to symlink into place.
    dot-local = {
      url = "github:taudep/dot-local";
      flake = false;
    };

    # LazyVim's starting Neovim config (plain files).
    lazyvim-starter = {
      url = "github:LazyVim/starter";
      flake = false;
    };

    # Settings for an always-on Mac with no screen (nix-darwin module). Pinned to
    # a reviewed commit, with its own nixpkgs and nix-darwin, so updating the
    # laptop's inputs doesn't change the headless machine.
    headless.url = "github:kunchenguid/headless/e9168b7977b39c488241fbfb62bbb12268cd2862";
  };

  outputs = inputs@{ self, nix-darwin, nixpkgs, home-manager, dot-local, lazyvim-starter, headless }:
  let

    # ── Shared system config ─────────────────────────────────────────────
    # The base for laptops and desktops: macOS defaults, keyboard,
    # base Homebrew list, and emacs (nix-managed so doom can run on top).
    mkBaseConfig = { username, hostPlatform }: { pkgs, ... }: {
      environment.systemPackages = [
        pkgs.vim
        pkgs.emacs  # GNU Emacs from nixpkgs; Doom config lives in dot-local/doom/
      ];

      # Nix itself is managed by the Determinate Systems installer.
      nix.enable = false;

      # Remove default Apple apps we don't want on a fresh Mac.
      # SIP-protected apps (/System/Applications) are skipped with a warning.
      system.activationScripts.postActivation.text = ''
        echo "Removing default Apple apps..." >&2
        apps=(
          "Chess"
          "Games"
          "GarageBand"
          "iMovie"
          "Keynote"
          "Mail"
          "Maps"
          "Numbers"
          "Pages"
          "Photo Booth"
          "Safari"
        )
        for app in "''${apps[@]}"; do
          for dir in /Applications /System/Applications; do
            path="$dir/$app.app"
            if [ -d "$path" ]; then
              if rm -rf "$path" 2>/dev/null; then
                echo "  removed $path" >&2
              else
                echo "  skipped $path (protected by SIP, remove manually if desired)" >&2
              fi
            fi
          done
        done

        echo "Installing global npm packages..." >&2
        npm_bin=""
        for candidate in /opt/homebrew/bin/npm /usr/local/bin/npm; do
          if [ -x "$candidate" ]; then
            npm_bin="$candidate"
            break
          fi
        done
        if [ -n "$npm_bin" ]; then
          # npm is a `#!/usr/bin/env node` script: put its folder (where node
          # lives) on PATH, since activation runs as root without Homebrew's
          # PATH. A failed install is a warning, not a stop: it mustn't block
          # the rest of activation (home files, /run/current-system).
          PATH="$(dirname "$npm_bin"):$PATH" "$npm_bin" install -g @bitwarden/cli \
            || echo "  warning: npm install -g @bitwarden/cli failed; continuing" >&2
        else
          echo "  skipped: npm not found (is the homebrew 'node' formula installed?)" >&2
        fi
      '';

      system.keyboard.enableKeyMapping = true;
      system.keyboard.remapCapsLockToControl = true;

      system.defaults = {
        NSGlobalDomain."com.apple.swipescrolldirection" = false;
        trackpad.Clicking = true;
        finder = {
          AppleShowAllExtensions = true;
          AppleShowAllFiles = true;
          FXEnableExtensionChangeWarning = false;
        };
      };

      # Base Homebrew packages.
      # cleanup = "none" so unmanaged brews/casks are left alone.
      homebrew = {
        enable = true;
        taps = [
          "manaflow-ai/cmux"
        ];
        brews = [
          "bat"
          "fd"
          "fmt"
          "gh"
          "git"
          "glow"
          "jq"
          "node"
          "ripgrep"
          "superfile"
          "tmux"
          "uv"
        ];
        casks = [
          "ghostty"
          "cmux"
        ];
        onActivation = {
          autoUpdate = true;
          upgrade = true;
          cleanup = "none";
        };
      };

      system.configurationRevision = self.rev or self.dirtyRev or null;
      system.stateVersion = 6;
      nixpkgs.hostPlatform = hostPlatform;
      system.primaryUser = username;
      users.users.${username}.home = "/Users/${username}";
    };

    # ── Home machine HM config (taude) ───────────────────────────────────
    homeHMModule = { pkgs, ... }: {
      home.stateVersion = "24.05";
      home.username = "taude";
      home.file = {
        # The shared zshrc from dot-local, plus settings for this Mac only.
        ".zshrc".text = builtins.readFile "${dot-local}/zsh/zshrc" + ''

          # ── This Mac only (nix-darwin-config: homeHMModule) ──
          export ELEVENLABS_VOICE_ID="zvx04zhbj0eLFZFXNLXg"
          export EXPLAINER_CONTENT_DIR="$HOME/Library/Mobile Documents/com~apple~CloudDocs/Todd's Obsidian Vault/1 Projects/taude.xyz Blog/social"
          # Claude's scratch scripts: anything dropped here is runnable by name.
          export PATH="$HOME/dev/scripts:$PATH"
        '';
        ".zprofile".source                 = "${dot-local}/zsh/zprofile";
        ".gitconfig".source                = "${dot-local}/git/gitconfig";
        ".config/starship.toml".source     = "${dot-local}/starship/starship.toml";
        ".config/doom/config.el".source    = "${dot-local}/doom/config.el";
        ".config/doom/init.el".source      = "${dot-local}/doom/init.el";
        ".config/doom/packages.el".source  = "${dot-local}/doom/packages.el";
      };
    };

    # ── Builder ──────────────────────────────────────────────────────────
    mkDarwinConfig = { username, hostPlatform ? "aarch64-darwin", hmModule, extraModules ? [] }:
      nix-darwin.lib.darwinSystem {
        modules = [
          (mkBaseConfig { inherit username hostPlatform; })
        ] ++ extraModules ++ [
          home-manager.darwinModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.backupFileExtension = "backup";
            home-manager.users.${username} = hmModule;
          }
        ];
      };

  in
  {
    # Home Mac (personal):
    #   darwin-rebuild switch --flake .#Todds-MacBook-Neo
    darwinConfigurations."Todds-MacBook-Neo" = mkDarwinConfig {
      username = "taude";
      hmModule = homeHMModule;
    };

    # Building blocks, usable on their own. See modules/.
    darwinModules = {
      dev-tools = import ./modules/dev-tools.nix { inherit dot-local home-manager lazyvim-starter; };
      headless-mac = import ./modules/headless-mac.nix { inherit headless; };
    };

    # Dev tools and nothing else, for any Apple silicon Mac with user taude:
    #   darwin-rebuild switch --flake .#dev-tools
    darwinConfigurations."dev-tools" = nix-darwin.lib.darwinSystem {
      modules = [
        self.darwinModules.dev-tools
        {
          nix.enable = false; # Determinate manages Nix
          nixpkgs.hostPlatform = "aarch64-darwin";
          system.stateVersion = 6;
          system.primaryUser = "taude";
          users.users.taude.home = "/Users/taude";
        }
      ];
    };

    # Headless Mac mini. The name is generic on purpose (this repo is public),
    # so it has to be given explicitly:
    #   darwin-rebuild switch --flake .#headless-mini
    darwinConfigurations."headless-mini" = headless.inputs.nix-darwin.lib.darwinSystem {
      modules = [
        self.darwinModules.headless-mac
        self.darwinModules.dev-tools
        {
          headless.user = "taude";
          devTools.remotePrompt = true;
          headless.sshKeys = [
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILaN//9M/TQd5IrjlrNDUQ63dqZphIVn2In3CrBr1J+A"
          ];
          nixpkgs.hostPlatform = "aarch64-darwin";
          system.stateVersion = 6;
        }
      ];
    };
  };
}
