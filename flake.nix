{
  description = "nix-darwin configs — Todds-MacBook-Neo (home), tprekaski-LG2HQNVP4H (work) and headless-mini";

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

    # Settings for an always-on Mac with no screen (nix-darwin module). Pinned to
    # a reviewed commit, with its own nixpkgs and nix-darwin, so updating the
    # laptops' inputs doesn't change the headless machine.
    headless.url = "github:kunchenguid/headless/e9168b7977b39c488241fbfb62bbb12268cd2862";
  };

  outputs = inputs@{ self, nix-darwin, nixpkgs, home-manager, dot-local, headless }:
  let

    # ── Shared system config ─────────────────────────────────────────────
    # Everything both machines have in common: macOS defaults, keyboard,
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

      # Base Homebrew packages shared by both machines.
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

    # ── Work machine extra Homebrew packages ─────────────────────────────
    # This module is composed additively on top of mkBaseConfig — list
    # options (taps/brews/casks) are concatenated by the nix module system.
    workBrewModule = { ... }: {
      homebrew = {
        taps = [
          "anomalyco/tap"
          "atlassian/acli"
          "azure/azd"
          "drolosoft/tap"
          "emin-ozata/tap"
          "hashicorp/tap"
          "snowflakedb/snowflake-cli"
          "snyk/tap"
          "xo/xo"
        ];
        brews = [
          # Dev / cloud
          "act"
          "ansible"
          "autojump"
          "awscli"
          "azure-cli"
          "azd"
          "fzf"
          "git-filter-repo"
          "go"
          "hugo"
          "just"
          "llm"
          "loc"
          "mackup"
          "opencode"
          "plantuml"
          "tlrc"
          "tree"
          "xdg-ninja"
          "yq"
          # Python
          "pipx"
          "pyenv"
          "python@3.12"
          "python@3.13"
          "python@3.14"
          # Ruby
          "chruby"
          "ruby"
          "ruby-install"
          # Kubernetes
          "helm"
          "k9s"
          "kubernetes-cli"
          "kustomize"
          # Editors / TUIs
          "broot"
          "btop"
          "lazygit"
          "neovim"
          "vim"
          "zellij"
          # Data / DB
          "duckdb"
          "pgcli"
          "postgresql@18"
          "redis"
          "snowflake-cli"
          "usql"
          # Other
          "acli"
          "cmux-resurrect"
          "ffmpeg"
          "gator"
          "lazycut"
          "podman"
          "snyk"
          "terraform"
        ];
        casks = [
          "1password-cli"
          "copilot-cli"
          "openlens"
          "podman-desktop"
          "temurin"
          "zettlr"
        ];
      };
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

    # ── Work machine HM config (tprekaski) ───────────────────────────────
    workHMModule = { pkgs, ... }: {
      home.stateVersion = "24.05";
      home.username = "tprekaski";
      home.file = {
        # Shell
        ".zshrc".source               = "${dot-local}/zsh/zshrc.work";
        ".zprofile".source            = "${dot-local}/zsh/zprofile.work";
        ".bash_aliases".source        = "${dot-local}/zsh/bash_aliases";
        ".p10k.zsh".source            = "${dot-local}/zsh/p10k.zsh";
        # Tmux
        ".tmux.conf".source           = "${dot-local}/tmux/tmux.conf";
        # Git (shared config, no user-specific secrets)
        ".gitconfig".source           = "${dot-local}/git/gitconfig";
        # Secrets bootstrap script (populated by op CLI at shell startup)
        ".local/bin/load-secrets" = {
          source     = "${dot-local}/scripts/load-secrets";
          executable = true;
        };
        # Doom Emacs
        ".config/doom/config.el".source   = "${dot-local}/doom/config.el";
        ".config/doom/init.el".source     = "${dot-local}/doom/init.el";
        ".config/doom/packages.el".source = "${dot-local}/doom/packages.el";
        # Tool configs (audited: no secrets)
        ".config/ghostty/config.toml".source  = "${dot-local}/ghostty/config.toml";
        ".config/k9s/config.yaml".source      = "${dot-local}/k9s/config.yaml";
        ".config/k9s/aliases.yaml".source     = "${dot-local}/k9s/aliases.yaml";
        ".config/lazygit/config.yml".source   = "${dot-local}/lazygit/config.yml";
        ".config/zellij/config.kdl".source    = "${dot-local}/zellij/config.kdl";
        ".config/btop/btop.conf".source       = "${dot-local}/btop/btop.conf";
        ".config/glow/glow.yml".source        = "${dot-local}/glow/glow.yml";
      };
    };

    # ── Headless Mac mini (always on, reached over SSH) ──────────────────
    # Stands alone: mkBaseConfig is for laptops (it removes apps, and upgrades
    # every Homebrew package on each switch, which could break the services).
    # Not in Nix: Homebrew and Nix themselves, Claude Code (it updates itself),
    # Doom's packages and the sign-ins. The taude-headless-mac-setup skill in
    # agentfiles does those.
    headlessModule = { username, splashModel ? "unsloth/Qwen4-35B-A3B-GGUF:Q8_0" }: { config, pkgs, lib, ... }:
    let
      home = "/Users/${username}";
      # A boot service that runs as the user, with nobody signed in.
      bootService = { label, args, log, throttle }: {
        serviceConfig = {
          Label = label;
          UserName = username;
          ProgramArguments = args;
          EnvironmentVariables = {
            HOME = home;
            USER = username;
            LOGNAME = username;
            SHELL = "/bin/zsh";
            PATH = "/opt/homebrew/bin:/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:/usr/bin:/bin:/usr/sbin:/sbin";
          };
          WorkingDirectory = home;
          RunAtLoad = true;
          KeepAlive = true;
          ThrottleInterval = throttle;
          StandardOutPath = log;
          StandardErrorPath = log;
        };
      };
    in {
      headless = {
        user = username;
        sshKeys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILaN//9M/TQd5IrjlrNDUQ63dqZphIVn2In3CrBr1J+A"
        ];
        keyOnlySsh = true;
        autoLogin = false; # services start without it, so no password is stored
        tailscale.enable = true;
        # extras (never sleep, start after power loss, Siri/Spotlight off, …)
        # are all on by default.
      };

      nixpkgs.hostPlatform = "aarch64-darwin";
      system.stateVersion = 6;

      # Editors. Doom Emacs runs on this Emacs; its config comes from dot-local.
      environment.systemPackages = [
        pkgs.neovim
        pkgs.emacs
        pkgs.ripgrep # Doom search
        pkgs.fd # Doom file finding
        pkgs.autojump
        pkgs.glow
        pkgs.jq
        pkgs.lazygit
        pkgs.mise
        pkgs.starship
        pkgs.television # tv
      ];

      # For every shell, including commands run over SSH.
      environment.systemPath = lib.mkBefore [
        "${home}/.local/bin" # claude
        "/opt/homebrew/bin"
        "/opt/homebrew/sbin"
        "${home}/.config/emacs/bin" # doom
      ];

      environment.shellAliases = {
        lg = "lazygit";
        v = "nvim";
        e = "emacs -nw"; # Doom, in the terminal
        cc = "claude"; # same as dot-local's zshrc
        oc = "opencode";
        # The same agents on the local model.
        lcc = "splash claude";
        loc = "splash opencode";
      };

      programs.zsh = {
        # Completion starts here, before the tools that add to it, instead of
        # at the end of /etc/zshrc.
        enableGlobalCompInit = false;
        # nix-darwin loads aliases in login shells only; this adds the rest.
        interactiveShellInit = ''
          autoload -U compinit && compinit
          ${config.system.build.setAliases.text}
          eval "$(${pkgs.mise}/bin/mise activate zsh)"
          source ${pkgs.autojump}/share/autojump/autojump.zsh
          eval "$(${pkgs.television}/bin/tv init zsh)"
        '';
        # Config from the dot-local clone on the machine (doom.sh makes it).
        promptInit = ''
          if [ -r "$HOME/dev/repos/dot-local/starship/starship.toml" ]; then
            export STARSHIP_CONFIG="$HOME/dev/repos/dot-local/starship/starship.toml"
          fi
          eval "$(${pkgs.starship}/bin/starship init zsh)"
        '';
      };

      # Tools that change often come from Homebrew. A switch installs what's
      # missing and upgrades nothing: run `brew upgrade` when it suits.
      homebrew = {
        enable = true;
        taps = [ "incoai/tap" ];
        brews = [ "gh" "incoai/tap/splash" "opencode" "pi-coding-agent" "uv" ];
        casks = [ "codex" "rex-app" ];
        onActivation = {
          autoUpdate = false;
          upgrade = false;
          cleanup = "none";
        };
      };

      # Local model server, on localhost: reach it through an SSH tunnel. The
      # first start downloads the model (about 61 GB for the default).
      launchd.daemons.splash = bootService {
        label = "local.splash";
        args = [
          "/opt/homebrew/bin/splash" "serve"
          "--model" splashModel
          "--host" "127.0.0.1" "--port" "8000"
          "--idle-release" "off" # keep the model in memory
        ];
        log = "${home}/splash-server/splash.log";
        throttle = 60;
      };

      # Terminal sessions that outlive the connection.
      launchd.daemons.rex = bootService {
        label = "local.rex";
        args = [ "/opt/homebrew/bin/rex" "server" "run" "--log-max-size" "50MiB" ];
        log = "${home}/rex-server/rex.log";
        throttle = 30;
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

    # Work Mac (Seismic):
    #   darwin-rebuild switch --flake .#tprekaski-LG2HQNVP4H
    darwinConfigurations."tprekaski-LG2HQNVP4H" = mkDarwinConfig {
      username     = "tprekaski";
      hmModule     = workHMModule;
      extraModules = [ workBrewModule ];
    };

    # Headless Mac mini. The name is generic on purpose (this repo is public),
    # so it has to be given explicitly:
    #   darwin-rebuild switch --flake .#headless-mini
    darwinConfigurations."headless-mini" = headless.inputs.nix-darwin.lib.darwinSystem {
      modules = [
        headless.darwinModules.headless
        (headlessModule { username = "taude"; })
      ];
    };
  };
}
