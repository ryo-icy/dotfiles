{ pkgs, ... }:
let
  jsonFormat = pkgs.formats.json { };

  # MCPサーバーをClaude Codeの「プラグイン」機能経由で宣言的に登録する。
  # `claude mcp add` のような対話的コマンドは実行しない。
  # URL・トークンはNixストアに焼き込まず、`.mcp.json` には変数名の参照だけを書く。
  # 実体はシェル側で1Passwordからexportしておく（`grafana-env` / `argocd-env`）。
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
      command = "mcp-grafana";
      env = {
        GRAFANA_URL = "\${GRAFANA_URL}";
        GRAFANA_SERVICE_ACCOUNT_TOKEN = "\${GRAFANA_SERVICE_ACCOUNT_TOKEN}";
      };
    };
  };

  # nixpkgs未収録のため、上流（argoproj-labs/mcp-for-argocd）推奨のnpx起動にする。
  # npxはHome Manager管理のnodejs_24に含まれる。
  argocdMcpMarketplace = mkMcpMarketplace {
    name = "argocd-mcp";
    description = "Argo CD MCP server (argoproj-labs/mcp-for-argocd)";
    server.argocd = {
      type = "stdio";
      command = "npx";
      args = [ "-y" "argocd-mcp@latest" "stdio" ];
      env = {
        ARGOCD_BASE_URL = "\${ARGOCD_BASE_URL}";
        ARGOCD_API_TOKEN = "\${ARGOCD_API_TOKEN}";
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
  };
}
