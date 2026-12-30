{ pkgs }:
let
  # 1PasswordアイテムからURL（urls[0]）とトークン（passwordフィールド）を取り出し、
  # 環境変数に入れてMCPサーバー本体をexecするラッパー。
  # シェルでのexportを前提にしないので、デスクトップアプリからWSL環境を開いた場合の
  # ように対話シェルを経由しない起動でも動く。
  # WSL2ではWindows側のop.exeを使う（1Passwordアプリ連携によりWindows Helloで認証でき、
  # `op signin` が不要）。Linux版opはWindowsのアプリと連携できないため使わない。
  # 両方の変数が既に環境にあれば1Passwordを参照しない（手動での上書き用）。
  mkOpSecretWrapper = { name, item, urlVar, tokenVar, runtimeInputs ? [ ], exec }:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [ pkgs.jq pkgs.coreutils ] ++ runtimeInputs;
      text = ''
        if [ -z "''${${urlVar}:-}" ] || [ -z "''${${tokenVar}:-}" ]; then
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
          # op.exeの出力はCRLFになりうるため\rを除去する。
          # WSL2 interopはWindowsバイナリ起動時に親のstdinを吸い取るため、
          # MCPクライアントが送信したinitializeリクエストを消費しないよう</dev/nullを付ける。
          if ! item_json=$("$op" item get "${item}" --format json --reveal </dev/null | tr -d '\r'); then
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

  # 公式 Blender Lab MCP サーバー（projects.blender.org/lab/blender_mcp）。
  # v1.0.3 は mcp[cli]>=1.2.0,<2 を要求するが nixpkgs の python3Packages.mcp は 2.x のため、
  # ソースだけ Nix で固定取得し、初回起動時に uv で専用 venv を構築してキャッシュする。
  blenderMcpSrc = pkgs.fetchzip {
    url = "https://projects.blender.org/api/v1/repos/lab/blender_mcp/archive/v1.0.3.tar.gz";
    hash = "sha256-pYeByO4Oi5eyynsJhGVd1vBWXHvhGn+Y5LGit6Kazlw=";
  };
in {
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

  # Windows側のUnityエディタが起動するHTTPサーバーへ接続する（詳細はAGENTS.md）。
  unityMcpUrl = "http://127.0.0.1:8080/mcp";

  blenderMcpWrapper = pkgs.writeShellApplication {
    name = "blender-mcp-uv";
    runtimeInputs = [ pkgs.uv pkgs.coreutils pkgs.util-linux ];
    text = ''
      cache_root="''${XDG_CACHE_HOME:-$HOME/.cache}/blender-mcp"
      venv_dir="$cache_root/venv"
      stamp="$venv_dir/.source"
      expected="${blenderMcpSrc}/mcp"

      mkdir -p "$cache_root"
      if [ ! -x "$venv_dir/bin/blender-mcp" ] || [ "$(cat "$stamp" 2>/dev/null || true)" != "$expected" ]; then
        (
          flock -x 9
          if [ ! -x "$venv_dir/bin/blender-mcp" ] || [ "$(cat "$stamp" 2>/dev/null || true)" != "$expected" ]; then
            src_tmp=$(mktemp -d "$cache_root/.src.XXXXXX")
            trap 'rm -rf "$src_tmp"' EXIT
            # Nix store は read-only のため、setuptools が egg-info を書けるよう一時ディレクトリへコピーする。
            cp -r "$expected/." "$src_tmp/"
            chmod -R u+w "$src_tmp"
            # venv 内の shebang に最終パスが入るよう直接 venv_dir に構築する。
            # 構築完了後にのみ stamp を書くため、中断時は次回起動で再構築される。
            rm -rf "$venv_dir"
            # 構築ログが MCP の stdio (stdout) や initialize リクエスト (stdin) に干渉しないよう隔離する。
            uv venv --python "${pkgs.python312}/bin/python3" "$venv_dir" </dev/null >&2
            uv pip install --python "$venv_dir/bin/python" "$src_tmp" </dev/null >&2
            printf '%s\n' "$expected" > "$stamp"
            rm -rf "$src_tmp"
            trap - EXIT
          fi
        ) 9>"$cache_root/.lock"
      fi

      export BLENDER_MCP_HOST="''${BLENDER_MCP_HOST:-127.0.0.1}"
      export BLENDER_MCP_PORT="''${BLENDER_MCP_PORT:-9876}"
      exec "$venv_dir/bin/blender-mcp" "$@"
    '';
  };
}
