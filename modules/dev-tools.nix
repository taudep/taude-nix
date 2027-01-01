# Dev tools for any of Todd's Macs: editors, command-line tools, coding agents,
# shell setup, aliases and dotfiles. Knows nothing about the machine's role.
# The Mac's own config must set system.primaryUser and that user's home.
#
# Not in Nix: Homebrew itself, Claude Code (it updates itself), and the plugins
# of Doom and LazyVim.
{ dot-local, home-manager, lazyvim-starter }:
{ config, pkgs, lib, ... }:
let
  user = config.system.primaryUser;
  home = config.users.users.${user}.home;
  repos = "${home}/dev/repos"; # where every repo is cloned
  # Weaker than a machine's own dotfile, which then wins.
  dotfile = path: { source = lib.mkOverride 1100 "${dot-local}/${path}"; };

  # dot-local's prompt with this Mac's name after the logo, and orange for blue.
  starship = builtins.readFile "${dot-local}/starship/starship.toml";
  logoEnd = "(bg:#a3aed2 fg:#090c0c)\\\n";
  remoteStarship =
    builtins.replaceStrings
      [ logoEnd "#a3aed2" "#e3e5e5" "#769ff0" "#394260" "#212736" "#1d2230" "#a0a9cb" ]
      [ "(bg:#f6c177 fg:#090c0c)\\\n$hostname\\\n" "#f6c177" "#1f130a" "#e8894a" "#5a3520" "#3a2418" "#2b1b12" "#e0b894" ]
      starship
    + ''

      [hostname]
      ssh_only = false
      trim_at = "."
      style = "bold bg:#f6c177 fg:#090c0c"
      format = "[$hostname ]($style)"
    '';
in
{
  imports = [ home-manager.darwinModules.home-manager ];

  options.devTools.remotePrompt = lib.mkEnableOption
    "a prompt with this Mac's name and its own colours, for a Mac used over SSH";

  config = {
    assertions = [{
      assertion = !config.devTools.remotePrompt || lib.hasInfix logoEnd starship;
      message = "dev-tools: dot-local's starship.toml changed; update logoEnd in modules/dev-tools.nix";
    }];

    environment.systemPackages = [
      pkgs.neovim # with LazyVim, below
      pkgs.tree-sitter # LazyVim builds its syntax parsers with this
      pkgs.emacs # Doom runs on this
      pkgs.ripgrep # Doom search
      pkgs.fd # Doom file finding
      pkgs.autojump
      pkgs.bat
      pkgs.fzf # no key bindings: Ctrl-R and Ctrl-T are television's
      pkgs.glow
      pkgs.go
      pkgs.jq
      pkgs.just
      pkgs.lazygit
      pkgs.mise
      pkgs.starship
      pkgs.television # tv
    ];

    # Agents and tools that change often. A switch installs what's missing and,
    # unless the machine says otherwise, upgrades nothing: run `brew upgrade`.
    homebrew = {
      enable = true;
      # node: pi needs Homebrew's anyway, so there is only one on the Mac.
      # superfile (spf): nixpkgs lags well behind.
      brews = [ "gh" "node" "opencode" "pi-coding-agent" "superfile" "uv" ];
      casks = [ "codex" ];
      onActivation = {
        autoUpdate = lib.mkDefault false;
        upgrade = lib.mkDefault false;
        cleanup = lib.mkDefault "none";
      };
    };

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
    };

    programs.zsh = {
      # Completion starts here, before the tools that add to it, instead of at
      # the end of /etc/zshrc.
      enableGlobalCompInit = false;
      # nix-darwin loads aliases in login shells only; this adds the rest.
      interactiveShellInit = ''
        autoload -U compinit && compinit
        ${config.system.build.setAliases.text}
        eval "$(${pkgs.mise}/bin/mise activate zsh)"
        source ${pkgs.autojump}/share/autojump/autojump.zsh
        eval "$(${pkgs.television}/bin/tv init zsh)"
      '';
      promptInit = ""; # starship, started by dot-local's zshrc
    };

    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      backupFileExtension = "backup";
      users.${user} = {
        home.stateVersion = lib.mkDefault "24.05";
        home.username = user;
        # Todd's skills for the coding agents. Cloned once and never pulled here, so a
        # switch can't change a repo in use; install.sh links the skills for
        # each agent, and running it again picks up new ones.
        home.activation.agentfiles = home-manager.lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          agentfiles="${repos}/agentfiles"
          if [ ! -e "$agentfiles" ]; then
            run mkdir -p "${repos}"
            run ${pkgs.git}/bin/git clone --quiet https://github.com/taudep/agentfiles "$agentfiles" \
              || echo "  warning: couldn't clone agentfiles; switch again when online" >&2
          fi
          if [ -x "$agentfiles/install.sh" ]; then
            PATH="$HOME/.local/bin:$PATH" run ${pkgs.bash}/bin/bash "$agentfiles/install.sh" \
              || echo "  warning: agentfiles/install.sh failed" >&2
          fi
        '';
        home.file = {
          ".zshrc" = dotfile "zsh/zshrc";
          ".zprofile" = dotfile "zsh/zprofile";
          # Not ~/.gitconfig: gh writes its GitHub login helper there.
          ".config/git/config" = dotfile "git/gitconfig";
          ".config/starship.toml" =
            if config.devTools.remotePrompt
            then { text = remoteStarship; }
            else dotfile "starship/starship.toml";
          # LazyVim. Linked file by file, so the folder stays writable: it keeps
          # lazy-lock.json there, and your own files can go in lua/plugins/.
          ".config/nvim/init.lua".source = lib.mkOverride 1100 "${lazyvim-starter}/init.lua";
          ".config/nvim/lua" = {
            source = lib.mkOverride 1100 "${lazyvim-starter}/lua";
            recursive = true;
          };
          ".config/doom/config.el" = dotfile "doom/config.el";
          ".config/doom/init.el" = dotfile "doom/init.el";
          ".config/doom/packages.el" = dotfile "doom/packages.el";
        };
      };
    };
  };
}
