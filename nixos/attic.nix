# Pull from and push to the private `personal` attic cache at https://cache.men.sh (hosted in the
# homelab, see the infra repo's README, "Public access").
#
# `attic watch-store` pushes every new path in this store that cache.nixos.org doesn't have, so
# builds of other flakes (work projects included) are shared between neon and xenon. Those
# flakes' sources get pushed too, which is why the cache is private: pulling needs this host's
# token as well (the netrc below).
#
# Paths added while offline or while attic is down aren't retried; `attic push personal <path>`
# catches them up by hand.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Printed by `attic cache info men:personal`. Pulling and pushing stay off until it's set and
  # this host's token (attic_push_token_<hostname>) is in secrets/personal.yaml.
  cachePublicKey = "personal:55gbMed+Qw0nJqPBTzfxHd36rjGqRtMw1yPykulQ6kU=";
in
lib.mkIf (cachePublicKey != null) {
  nix.settings = {
    # Behind cache.nixos.org (40).
    extra-substituters = [ "https://cache.men.sh/personal?priority=50" ];
    extra-trusted-public-keys = [ cachePublicKey ];
    netrc-file = config.sops.templates."attic-netrc".path;
  };

  # Push + pull on `personal` only. Doubles as the pull credential: attic takes the token as the
  # netrc password.
  sops.secrets.attic_push_token.key = "attic_push_token_${config.networking.hostName}";
  sops.templates."attic-netrc".content = ''
    machine cache.men.sh
    password ${config.sops.placeholder.attic_push_token}
  '';

  environment.etc."attic-watch-store/config.toml".text = ''
    default-server = "men"
    [servers.men]
    endpoint = "https://cache.men.sh/"
    token-file = "${config.sops.secrets.attic_push_token.path}"
  '';

  systemd.services.attic-watch-store = {
    description = "Push new Nix store paths to the personal attic cache";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    environment = {
      HOME = "/var/lib/attic-watch-store";
      XDG_CONFIG_HOME = "/var/lib/attic-watch-store/.config";
    };
    preStart = ''
      install -D -m 0644 /etc/attic-watch-store/config.toml "$XDG_CONFIG_HOME/attic/config.toml"
    '';
    serviceConfig = {
      StateDirectory = "attic-watch-store";
      ExecStart = "${lib.getExe pkgs.attic-client} watch-store personal";
      # Laptops go offline; keep retrying.
      Restart = "always";
      RestartSec = "30s";
      Nice = 19;
    };
  };
}
