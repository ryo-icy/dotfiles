{ pkgs, lib, isWSL ? true, ... }:
let
  jsonFormat = pkgs.formats.json { };

  # MCPサーバーをClaude Codeの「プラグイン」機能経由で宣言的に登録する。
  # `claude mcp add` のような対話的コマンドは実行しない。
  # URL・トークンはNixストアに焼き込まない。`.mcp.json` の command を下記ラッパーにし、
  # MCPサーバー起動時にラッパーが1Passwordから取得する。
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

  # 1PasswordアイテムからURL（urls[0]）とトークン（passwordフィールド）を取り出し、
  # 環境変数に入れてMCPサーバー本体をexecするラッパー。
  # シェルでのexportを前提にしないので、Claude Codeデスクトップアプリから
  # WSL環境を開いた場合のように対話シェルを経由しない起動でも動く。
  # WSL2ではWindows側のop.exeを使う（1Passwordアプリ連携によりWindows Helloで認証でき、
  # `op signin` が不要）。Linux版opはWindowsのアプリと連携できないため使わない。
  # 両方の変数が既に環境にあれば1Passwordを参照しない（手動での上書き用）。
  mkOpSecretWrapper = { name, item, urlVar, tokenVar, runtimeInputs ? [ ], exec }:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [ pkgs.jq pkgs.coreutils ]
        ++ lib.optional (!isWSL) pkgs._1password-cli
        ++ runtimeInputs;
      text = ''
        if [ -z "''${${urlVar}:-}" ] || [ -z "''${${tokenVar}:-}" ]; then
          ${if isWSL then ''
          op=""
          if command -v op.exe >/dev/null 2>&1; then
            op=$(command -v op.exe)
          else
            for c in /mnt/c/Users/*/AppData/Local/Microsoft/WinGet/Links/op.exe \
                     /mnt/c/Users/*/AppData/Local/Microsoft/WinGet/Packages/AgileBits.1Password.CLI_*/op.exe \
                     "/mnt/c/Program Files/1Password CLI/op.exe"; do
              if [ -x "$c" ]; then op="$c"; break; fi
            done
          fi
          if [ -z "$op" ]; then
            echo "${name}: Windows側のop.exeが見つからない（winget install AgileBits.1Password.CLI で導入する）" >&2
            exit 1
          fi
          '' else ''
          op=op
          ''}
          # op.exeの出力はCRLFになりうるため\rを除去する
          if ! item_json=$("$op" item get "${item}" --format json --reveal | tr -d '\r'); then
            echo "${name}: 1Passwordアイテム「${item}」を取得できなかった" >&2
            exit 1
          fi
          ${urlVar}=$(jq -er '.urls[0].href' <<<"$item_json")
          ${tokenVar}=$(jq -er '[.fields[] | select(.label == "password")][0].value' <<<"$item_json")
          export ${urlVar} ${tokenVar}
        fi
        exec ${exec} "$@"
      '';
    };

  grafanaMcpWrapper = mkOpSecretWrapper {
    name = "mcp-grafana-op";
    item = "Grafana Viewer Access";
    urlVar = "GRAFANA_URL";
    tokenVar = "GRAFANA_SERVICE_ACCOUNT_TOKEN";
    exec = "${pkgs.mcp-grafana}/bin/mcp-grafana";
  };

  # nixpkgs未収録のため、上流（argoproj-labs/mcp-for-argocd）推奨のnpx起動にする。
  # argocd-mcpのshebangが`env node`なのでnodejsをPATHに入れる。
  argocdMcpWrapper = mkOpSecretWrapper {
    name = "argocd-mcp-op";
    item = "ArgoCD Access";
    urlVar = "ARGOCD_BASE_URL";
    tokenVar = "ARGOCD_API_TOKEN";
    runtimeInputs = [ pkgs.nodejs_24 ];
    exec = "npx -y argocd-mcp@latest";
  };

  grafanaMcpMarketplace = mkMcpMarketplace {
    name = "grafana-mcp";
    description = "Grafana MCP server (grafana/mcp-grafana)";
    server.grafana = {
      type = "stdio";
      command = "${grafanaMcpWrapper}/bin/mcp-grafana-op";
    };
  };

  argocdMcpMarketplace = mkMcpMarketplace {
    name = "argocd-mcp";
    description = "Argo CD MCP server (argoproj-labs/mcp-for-argocd)";
    server.argocd = {
      type = "stdio";
      command = "${argocdMcpWrapper}/bin/argocd-mcp-op";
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
        url = "http://127.0.0.1:8080/mcp";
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
