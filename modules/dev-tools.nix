# Dev tools for any of Todd's Macs: editors, command-line tools, coding agents,
# shell setup, aliases and dotfiles. Knows nothing about the machine's role.
# The Mac's own config must set system.primaryUser and that user's home.
#
# Not in Nix: Homebrew itself, Claude Code (it updates itself) and Doom's
# packages.
{ dot-local, home-manager }:
{ config, pkgs, lib, ... }:
let
  user = config.system.primaryUser;
  home = config.users.users.${user}.home;
  # Weaker than a machine's own dotfile, which then wins.
  dotfile = path: { source = lib.mkOverride 1100 "${dot-local}/${path}"; };
in
{
  imports = [ home-manager.darwinModules.home-manager ];

  environment.systemPackages = [
    pkgs.neovim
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
      home.file = {
        ".zshrc" = dotfile "zsh/zshrc";
        ".zprofile" = dotfile "zsh/zprofile";
        # Not ~/.gitconfig: gh writes its GitHub login helper there.
        ".config/git/config" = dotfile "git/gitconfig";
        ".config/starship.toml" = dotfile "starship/starship.toml";
        ".config/doom/config.el" = dotfile "doom/config.el";
        ".config/doom/init.el" = dotfile "doom/init.el";
        ".config/doom/packages.el" = dotfile "doom/packages.el";
      };
    };
  };
}
