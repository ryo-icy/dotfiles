{ pkgs, lib, isWSL ? true, ... }:
let
  jsonFormat = pkgs.formats.json { };
  mcp = import ./lib/mcp.nix { inherit pkgs lib isWSL; };

  # MCPサーバーをClaude Codeの「プラグイン」機能経由で宣言的に登録する。
  # `claude mcp add` のような対話的コマンドは実行しない。
  # URL・トークンはNixストアに焼き込まない。`.mcp.json` の command を
  # home/lib/mcp.nix のラッパーにし、MCPサーバー起動時に1Passwordから取得する。
  mkMcpMarketplace = { name, description, server }:
    let
      marketplaceJson = jsonFormat.generate "${name}-marketplace.json" {
        name = "${name}-marketplace";
        owner.name = "ryosh";
        plugins = [
          {
            inherit name;
            source = "./${name}";
          }
        ];
      };
      pluginJson = jsonFormat.generate "${name}-plugin.json" {
        inherit name description;
      };
      mcpJson = jsonFormat.generate "${name}.mcp.json" {
        mcpServers = server;
      };
    in pkgs.runCommand "claude-${name}-marketplace" { } ''
      install -Dm644 ${marketplaceJson} $out/.claude-plugin/marketplace.json
      install -Dm644 ${pluginJson} $out/${name}/.claude-plugin/plugin.json
      install -Dm644 ${mcpJson} $out/${name}/.mcp.json
    '';

  grafanaMcpMarketplace = mkMcpMarketplace {
    name = "grafana-mcp";
    description = "Grafana MCP server (grafana/mcp-grafana)";
    server.grafana = {
      type = "stdio";
      command = "${mcp.grafanaMcpWrapper}/bin/mcp-grafana-op";
    };
  };

  argocdMcpMarketplace = mkMcpMarketplace {
    name = "argocd-mcp";
    description = "Argo CD MCP server (argoproj-labs/mcp-for-argocd)";
    server.argocd = {
      type = "stdio";
      command = "${mcp.argocdMcpWrapper}/bin/argocd-mcp-op";
      args = [ "stdio" ];
    };
  };

  # Windows側のUnityエディタが起動するHTTPサーバーへ接続する（詳細はAGENTS.md）。
  # settings.jsonは全環境で共通のため、Kubuntuではプラグインだけ残しサーバー定義を空にする。
  unityMcpMarketplace = mkMcpMarketplace {
    name = "unity-mcp";
    description = "MCP for Unity (CoplayDev/unity-mcp)";
    server = lib.optionalAttrs isWSL {
      unityMCP = {
        type = "http";
        url = mcp.unityMcpUrl;
      };
    };
  };
in {
  home.file = {
    ".claude/settings.json" = {
      source = ../config/claude/settings.json;
      force = true;
    };
    ".claude/statusline-command.sh" = {
      source = ../config/claude/statusline-command.sh;
      executable = true;
    };
    ".claude/hooks/notify.sh" = {
      source = ../config/claude/hooks/notify.sh;
      executable = true;
    };
    ".claude/hooks/rtk-rewrite.sh" = {
      source = ../config/claude/hooks/rtk-rewrite.sh;
      executable = true;
    };
    ".claude/grafana-mcp-marketplace".source = grafanaMcpMarketplace;
    ".claude/argocd-mcp-marketplace".source = argocdMcpMarketplace;
    ".claude/unity-mcp-marketplace".source = unityMcpMarketplace;
  };
}
