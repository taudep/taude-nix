# An always-on Mac with no screen, reached over SSH: never sleeps, key-only SSH,
# Tailscale, and Splash (local model) and Rex (terminal sessions) as services
# that start at boot with nobody signed in.
#
# Use it with the headless input's nix-darwin. Set headless.user and
# headless.sshKeys in the machine's entry; everything else has a default.
# Bootstrap: the taude-headless-mac-setup skill in agentfiles.
{ headless }:
{ config, lib, ... }:
let
  user = config.headless.user;
  home = "/Users/${user}";
  # A boot service that runs as the user.
  bootService = { label, args, log, throttle }: {
    serviceConfig = {
      Label = label;
      UserName = user;
      ProgramArguments = args;
      EnvironmentVariables = {
        HOME = home;
        USER = user;
        LOGNAME = user;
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
in
{
  imports = [ headless.darwinModules.headless ];

  options.splash.model = lib.mkOption {
    type = lib.types.str;
    default = "unsloth/Qwen4-35B-A3B-GGUF:Q8_0";
    description = "Model Splash serves. Downloaded on first start (the default is about 61 GB).";
  };

  config = {
    headless = {
      keyOnlySsh = true;
      autoLogin = false; # services start without it, so no password is stored
      tailscale.enable = true;
      # extras (never sleep, start after power loss, Siri/Spotlight off, …)
      # are all on by default.
    };

    # A switch never upgrades Homebrew packages here: it could break a service.
    homebrew = {
      enable = true;
      taps = [ "incoai/tap" ];
      brews = [ "incoai/tap/splash" ];
      casks = [ "rex-app" ];
      onActivation = {
        autoUpdate = false;
        upgrade = false;
        cleanup = "none";
      };
    };

    # So `ssh HOST rex` and `ssh HOST splash` work.
    environment.systemPath = lib.mkBefore [ "/opt/homebrew/bin" ];

    environment.shellAliases = {
      # Coding agents on the local model.
      lcc = "splash claude";
      loc = "splash opencode";
    };

    # On localhost only: reach it through an SSH tunnel.
    launchd.daemons.splash = bootService {
      label = "local.splash";
      args = [
        "/opt/homebrew/bin/splash" "serve"
        "--model" config.splash.model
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
}
