{
  pkgs,
  lib,
  unstable,
  ...
}:

let
  settings = (pkgs.formats.json { }).generate "claude-settings.json" {
    enabledPlugins = {
      "gopls-lsp@claude-plugins-official" = true;
    };
    effortLevel = "high";
    modelSettings = {
      "claude-sonnet-5-5".effortLevel = "medium";
      "claude-opus-5-5".effortLevel = "high";
    };
    tui = "fullscreen";
    switchModelsOnFlag = true;
    disableDeepLinkRegistration = "disable";
  };
in
{
  home.packages = [ unstable.claude-code ];

  xdg.desktopEntries.claude-code-url-handler = {
    name = "Claude Code URL Handler";
    exec = "${unstable.claude-code}/bin/claude --handle-uri %u";
    noDisplay = true;
    mimeType = [ "x-scheme-handler/claude-cli" ];
  };

  # merged instead of symlinked: claude writes to this file at runtime
  home.activation.claudeSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    f="$HOME/.claude/settings.json"
    tmp=$(mktemp)
    if [ -s "$f" ]; then
      ${pkgs.jq}/bin/jq -s '.[0] * .[1]' "$f" ${settings} > "$tmp"
    else
      cp ${settings} "$tmp"
    fi
    run install -Dm600 "$tmp" "$f"
    rm "$tmp"
  '';
}
