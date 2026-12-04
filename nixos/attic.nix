# Pull from and push to the `personal` attic cache at https://cache.men.sh (hosted in the homelab,
# see the infra repo's README, "Public access").
#
# Only this machine's system closure (NixOS + home-manager) gets pushed. It's built from this
# public repo, so the public cache never holds anything that isn't already public. This is
# deliberately not `attic watch-store`: that would push every new store path, including the source
# of any repo that `nix develop`/`nix build` copies into the store, e.g. work projects.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Printed by `attic cache info men:personal`. Pulling and pushing stay off until it's set and
  # this host's push token (attic_push_token_<hostname>) is in secrets/personal.yaml.
  cachePublicKey = null;
in
lib.mkIf (cachePublicKey != null) {
  nix.settings = {
    # Behind cache.nixos.org (40). attic also skips paths cache.nixos.org already has on push.
    extra-substituters = [ "https://cache.men.sh/personal?priority=50" ];
    extra-trusted-public-keys = [ cachePublicKey ];
  };

  sops.secrets.attic_push_token.key = "attic_push_token_${config.networking.hostName}";

  environment.etc."attic-push/config.toml".text = ''
    default-server = "men"
    [servers.men]
    endpoint = "https://cache.men.sh/"
    token-file = "${config.sops.secrets.attic_push_token.path}"
  '';

  systemd.services.attic-push = {
    description = "Push the current system closure to the personal attic cache";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    environment = {
      HOME = "/var/lib/attic-push";
      XDG_CONFIG_HOME = "/var/lib/attic-push/.config";
    };
    preStart = ''
      install -D -m 0644 /etc/attic-push/config.toml "$XDG_CONFIG_HOME/attic/config.toml"
    '';
    serviceConfig = {
      Type = "oneshot";
      StateDirectory = "attic-push";
      # Already-pushed paths are skipped, so re-running against an unchanged system is cheap.
      ExecStart = "${lib.getExe pkgs.attic-client} push personal /run/current-system";
      Nice = 19;
    };
  };
  systemd.timers.attic-push = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "10min";
      OnUnitInactiveSec = "1h";
    };
  };
}
