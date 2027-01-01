{ config, lib, pkgs, llm-agents, ... }:
let
  cfg = config.dotfiles.antigravity;
  jsonFormat = pkgs.formats.json { };
  mcp = import ./lib/mcp.nix { inherit pkgs; };

  baseCliSettings = builtins.fromJSON (builtins.readFile ../config/antigravity/cli-settings.json);

  turboCliSettings = {
    enableTerminalSandbox = false;
    toolPermission = "always-proceed";
    allowNonWorkspaceAccess = true;
    artifactReviewPolicy = "always-proceed";
  };

  mergedCliSettings =
    baseCliSettings
    // lib.optionalAttrs cfg.enableTurbo turboCliSettings;

  cliSettingsJson = jsonFormat.generate "antigravity-cli-settings.json" mergedCliSettings;

  # Antigravity App / CLI 共通の PreToolUse 安全ガードフック。
  # App 側で権限プリセットを Auto / proceed-in-sandbox にしていても、
  # 破壊的コマンドや機密ファイルアクセスを確実にブロックする。
  safetyGuard = pkgs.writeShellApplication {
    name = "antigravity-safety-guard";
    runtimeInputs = [ pkgs.jq ];
    text = ''
      input=$(cat)
      if [ -z "$input" ]; then
        printf '{}\n'
        exit 0
      fi

      deny() {
        jq -nc --arg reason "$1" '{decision: "deny", reason: $reason}'
        exit 0
      }

      tool_name=$(jq -r '.toolCall.name // ""' <<<"$input" 2>/dev/null || true)

      case "$tool_name" in
        run_command)
          cmd=$(jq -r '.toolCall.args.CommandLine // ""' <<<"$input" 2>/dev/null || true)

          re_git_reset='(^|[;&|[:space:]])(rtk[[:space:]]+)?git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+reset([[:space:]]|$)'
          re_git_push_force='(^|[;&|[:space:]])(rtk[[:space:]]+)?git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+push([[:space:]]+[^;&|]*)?[[:space:]]+(-f|--force)([[:space:]]|$)'
          re_git_clean_force='(^|[;&|[:space:]])(rtk[[:space:]]+)?git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+clean([[:space:]]+[^;&|]*)?[[:space:]]+(-[a-zA-Z]*f[a-zA-Z]*|--force)([[:space:]]|$)'
          re_git_branch_delete='(^|[;&|[:space:]])(rtk[[:space:]]+)?git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+branch([[:space:]]+[^;&|]*)?[[:space:]]+-D([[:space:]]|$)'
          re_rm_rf='(^|[;&|[:space:]])(rtk[[:space:]]+)?rm[[:space:]]+([^;&|]*[[:space:]])?(-[a-zA-Z]*(rf|fr)[a-zA-Z]*|-r[[:space:]]+-f|-f[[:space:]]+-r)([[:space:]]|$)'
          re_sudo='(^|[;&|])[[:space:]]*sudo([[:space:]]|$)'
          re_op='(^|[;&|])[[:space:]]*op([[:space:]]|$)'
          re_chmod_777='(^|[;&|[:space:]])(rtk[[:space:]]+)?chmod[[:space:]]+([^;&|]*[[:space:]])?0?777([[:space:]]|$)'
          re_chown='(^|[;&|[:space:]])(rtk[[:space:]]+)?chown([[:space:]]|$)'
          re_curl_pipe_sh='curl[[:space:]][^;&|]*\|[[:space:]]*(ba)?sh([[:space:]]|$)'
          re_env_dump='(^|[;&|])[[:space:]]*(env|printenv)([[:space:]]*$|[[:space:]]*[;&|])'
          re_read_secret_cmd='(^|[;&|[:space:]])(rtk[[:space:]]+)?(cat|head|tail|less|more|bat)([[:space:]][^;&|]*)?[[:space:]]([^[:space:];&|]*/)?(\.env([.][^[:space:]/;&|]*)?|\.kube/config)([[:space:]]|[;&|]|$)'
          re_env_template='\.env\.(example|sample|template)([[:space:]]|$)'

          if [[ "$cmd" =~ $re_git_reset ]]; then
            deny "git reset は禁止されています。"
          elif [[ "$cmd" =~ $re_git_push_force ]]; then
            deny "git push --force / -f は禁止されています。"
          elif [[ "$cmd" =~ $re_git_clean_force ]]; then
            deny "git clean -f は禁止されています。"
          elif [[ "$cmd" =~ $re_git_branch_delete ]]; then
            deny "git branch -D は禁止されています。"
          elif [[ "$cmd" =~ $re_rm_rf ]]; then
            deny "セキュリティ上の理由から、再帰的な強制削除 (rm -rf) は禁止されています。"
          elif [[ "$cmd" =~ $re_sudo ]]; then
            deny "セキュリティ上の理由から、sudo 権限が必要な操作は禁止されています。"
          elif [[ "$cmd" =~ $re_op ]]; then
            deny "1Password CLI (op) の直接実行は禁止されています。"
          elif [[ "$cmd" =~ $re_chmod_777 ]]; then
            deny "chmod 777 は禁止されています。"
          elif [[ "$cmd" =~ $re_chown ]]; then
            deny "chown の実行は禁止されています。"
          elif [[ "$cmd" =~ $re_curl_pipe_sh ]]; then
            deny "curl の出力を直接シェルへパイプ実行することは禁止されています。"
          elif [[ "$cmd" =~ $re_env_dump ]]; then
            deny "環境変数の一覧表示は禁止されています。"
          elif [[ "$cmd" =~ $re_read_secret_cmd ]] && ! [[ "$cmd" =~ $re_env_template ]]; then
            deny "機密ファイル（.env / kubeconfig）の読み取りは禁止されています。"
          fi
          ;;

        read_file|write_file|edit_file)
          target_path=$(jq -r '.toolCall.args.Path // ""' <<<"$input" 2>/dev/null || true)
          base_name=$(basename -- "$target_path" 2>/dev/null || true)

          if [[ "$target_path" == */.kube/config ]] || [[ "$target_path" == ".kube/config" ]]; then
            deny "kubeconfig ファイルへのアクセスは禁止されています。"
          fi

          if [[ "$base_name" == ".env" ]] || [[ "$base_name" == .env.* ]]; then
            case "$base_name" in
              .env.example|.env.sample|.env.template) ;;
              *) deny ".env ファイルへのアクセスは禁止されています。" ;;
            esac
          fi
          ;;
      esac

      printf '{}\n'
    '';
  };

  hooksJson = jsonFormat.generate "antigravity-hooks.json" {
    safety-guard = {
      PreToolUse = [
        {
          matcher = "run_command|read_file|write_file|edit_file";
          hooks = [
            {
              type = "command";
              command = "${safetyGuard}/bin/antigravity-safety-guard";
              timeout = 10;
            }
          ];
        }
      ];
    };
  };

  # Antigravity App / CLI 共通のグローバルプラグイン（~/.gemini/config/plugins/<name>/）として
  # MCP サーバーを宣言的に登録する。
  # ~/.gemini/config/mcp_config.json を専有しないため UI からの手動追加と競合せず、
  # プラグイン単位で UI から個別に ON/OFF できる。
  # 親ディレクトリ自体を symlink にすると Language Server の走査で見落とされうるため、
  # plugin.json と mcp_config.json を個別配置して親を実ディレクトリにする。
  mkMcpPluginFiles = { name, displayName, description, mcpServers }:
    let
      pluginJson = jsonFormat.generate "antigravity-${name}-plugin.json" {
        inherit name displayName description;
      };
      mcpConfigJson = jsonFormat.generate "antigravity-${name}-mcp-config.json" {
        inherit mcpServers;
      };
    in {
      ".gemini/config/plugins/${name}/plugin.json" = {
        source = pluginJson;
        force = true;
      };
      ".gemini/config/plugins/${name}/mcp_config.json" = {
        source = mcpConfigJson;
        force = true;
      };
    };

  mcpPluginFiles =
    (mkMcpPluginFiles {
      name = "grafana-mcp";
      displayName = "Grafana MCP";
      description = "Grafana MCP server (grafana/mcp-grafana)";
      mcpServers.grafana = {
        command = "${mcp.grafanaMcpWrapper}/bin/mcp-grafana-op";
      };
    })
    // (mkMcpPluginFiles {
      name = "argocd-mcp";
      displayName = "ArgoCD MCP";
      description = "Argo CD MCP server (argoproj-labs/mcp-for-argocd)";
      mcpServers.argocd = {
        command = "${mcp.argocdMcpWrapper}/bin/argocd-mcp-op";
        args = [ "stdio" ];
      };
    })
    // (mkMcpPluginFiles {
      name = "unity-mcp";
      displayName = "Unity MCP";
      description = "MCP for Unity (CoplayDev/unity-mcp)";
      mcpServers.unityMCP = {
        url = mcp.unityMcpUrl;
      };
    })
    // (mkMcpPluginFiles {
      name = "blender-mcp";
      displayName = "Blender MCP";
      description = "Official Blender Lab MCP server (lab/blender_mcp)";
      mcpServers.blender = {
        command = "${mcp.blenderMcpWrapper}/bin/blender-mcp-uv";
        args = [ "--transport" "stdio" ];
      };
    });
  # 宣言された公式プラグインを `agy plugin` CLI で冪等に同期（additive reconcile）する。
  # WSL2 では Windows 側の `agy` が PATH に混入しうるため、Nix 管理バイナリをフルパスで呼ぶ。
  # activation からの実行が停止しないよう、各 agy 呼び出しに timeout と </dev/null を付ける。
  agyPluginsSync = pkgs.writeShellApplication {
    name = "agy-plugins-sync";
    runtimeInputs = [ pkgs.coreutils pkgs.git pkgs.jq ];
    text = ''
      AGY="${llm-agents.antigravity-cli}/bin/agy"
      best_effort=0

      while [ "$#" -gt 0 ]; do
        case "$1" in
          --best-effort)
            best_effort=1
            shift
            ;;
          *)
            echo "Usage: agy-plugins-sync [--best-effort]" >&2
            exit 2
            ;;
        esac
      done

      plugins=(${lib.escapeShellArgs cfg.officialPlugins})
      if [ "''${#plugins[@]}" -eq 0 ]; then
        exit 0
      fi

      if ! timeout 30 "$AGY" login --status </dev/null >/dev/null 2>&1; then
        echo "[agy-plugins-sync] WARNING: agy に未ログインのため公式プラグイン同期をスキップします（または状態確認がタイムアウトしました）。'agy login --no-browser'（または 'agy login'）後に 'agy-plugins-sync' を実行してください。" >&2
        if [ "$best_effort" -eq 1 ]; then
          exit 0
        fi
        exit 1
      fi

      if ! installed_json=$(timeout 30 "$AGY" plugin list --json </dev/null 2>/dev/null); then
        echo "[agy-plugins-sync] WARNING: 'agy plugin list --json' の実行に失敗しました。" >&2
        if [ "$best_effort" -eq 1 ]; then
          exit 0
        fi
        exit 1
      fi

      failed=0
      for target in "''${plugins[@]}"; do
        if [[ "$target" == *@* ]]; then
          name="''${target%%@*}"
          marketplace="''${target#*@}"
        else
          name="$target"
          marketplace=""
        fi

        state=$(jq -r --arg name "$name" --arg mp "$marketplace" '
          [
            .[] | select(
              .name == $name and
              ($mp == "" or (.source // "") == $mp or (.source // "") == "")
            )
          ]
          | if length == 0 then "missing"
            elif (any(.[]; .enabled == true)) then "enabled"
            else "disabled"
            end
        ' <<<"$installed_json")

        case "$state" in
          missing)
            echo "[agy-plugins-sync] Installing ''${target} ..."
            if ! timeout 120 "$AGY" plugin install "$target" </dev/null; then
              echo "[agy-plugins-sync] WARNING: ''${target} のインストールに失敗しました。" >&2
              failed=1
            fi
            ;;
          disabled)
            echo "[agy-plugins-sync] Enabling ''${target} ..."
            if ! timeout 60 "$AGY" plugin enable "$target" </dev/null; then
              echo "[agy-plugins-sync] WARNING: ''${target} の有効化に失敗しました。" >&2
              failed=1
            fi
            ;;
          enabled)
            echo "[agy-plugins-sync] Already enabled: ''${target}"
            ;;
        esac
      done

      if [ "$failed" -ne 0 ]; then
        echo "[agy-plugins-sync] WARNING: 一部の公式プラグイン同期に失敗しました。ネットワークやログイン状態を確認して再実行してください。" >&2
        if [ "$best_effort" -eq 1 ]; then
          exit 0
        fi
        exit 1
      fi
    '';
  };
in {
  options.dotfiles.antigravity = {
    enableWslMcp =
      lib.mkEnableOption "WSL2 / 1Password 依存の Antigravity MCP プラグイン（grafana / argocd / unity / blender）";
    enableTurbo =
      lib.mkEnableOption "Antigravity CLI（agy）の Turbo 相当設定（toolPermission: always-proceed、サンドボックス無効、ワークスペース外アクセス許可、アーティファクト自動続行）";
    officialPlugins = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "agy plugin CLI で宣言的に同期する公式プラグインのリスト（例: gmail@antigravity-plugins-official）";
    };
  };

  config = {
    home.packages = lib.optional (cfg.officialPlugins != [ ]) agyPluginsSync;

    # Antigravity App / CLI 共通のグローバルフック（~/.gemini/config/hooks.json）と
    # MCP プラグイン（~/.gemini/config/plugins/<name>/）
    home.file = {
      ".gemini/config/hooks.json" = {
        source = hooksJson;
        force = true;
      };
    } // lib.optionalAttrs cfg.enableWslMcp mcpPluginFiles;

    # Antigravity CLI (agy) の設定ファイルは ~/.gemini/antigravity-cli/settings.json。
    # CLI が /config 等で書き換える非重複キーを保持するため、symlink ではなくマージ方式で反映する。
    # jq の `*` マージのため、dotfiles 側と重複するキーや permissions 配列（allow/deny）は
    # dotfiles 側の内容で置き換わる（変更があるときだけ上書き直前に .backup-<日時> を残す）。
    home.activation.antigravityCliSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      SETTINGS_DIR="$HOME/.gemini/antigravity-cli"
      SETTINGS_FILE="$SETTINGS_DIR/settings.json"
      BASE_SETTINGS="${cliSettingsJson}"

      if [[ -v DRY_RUN ]]; then
        if [ -f "$SETTINGS_FILE" ]; then
          echo "Would merge $BASE_SETTINGS into $SETTINGS_FILE"
        else
          echo "Would copy $BASE_SETTINGS to $SETTINGS_FILE"
        fi
      elif [ -f "$SETTINGS_FILE" ]; then
        if ! ${pkgs.jq}/bin/jq -e 'type == "object"' "$SETTINGS_FILE" >/dev/null 2>&1; then
          echo "WARNING: $SETTINGS_FILE が有効な JSON オブジェクトではないため、既存ファイルを変更せずスキップしました。内容を確認してください。" >&2
        else
          # 既存ファイルに dotfiles 設定をマージ（dotfiles 側を優先）
          # tmp 経由でアトミックに書き込み、中断時のファイル破損を防ぐ
          _tmp=$(mktemp "$SETTINGS_DIR/.settings.json.XXXXXX")
          if ! ${pkgs.jq}/bin/jq -s '.[0] * .[1]' "$SETTINGS_FILE" "$BASE_SETTINGS" > "$_tmp"; then
            rm -f "$_tmp"
            echo "WARNING: $SETTINGS_FILE のマージに失敗したため、既存ファイルを変更せずスキップしました。" >&2
          elif ${pkgs.jq}/bin/jq -se '.[0] == .[1]' "$SETTINGS_FILE" "$_tmp" >/dev/null 2>&1; then
            rm -f "$_tmp"
          else
            _backup="''${SETTINGS_FILE}.backup-$(${pkgs.coreutils}/bin/date +%Y%m%d-%H%M%S)"
            if cp -p "$SETTINGS_FILE" "$_backup"; then
              ${pkgs.coreutils}/bin/chmod --reference="$SETTINGS_FILE" "$_tmp" 2>/dev/null || chmod 600 "$_tmp"
              if mv "$_tmp" "$SETTINGS_FILE"; then
                echo "Backed up $SETTINGS_FILE to $_backup before merging."
              else
                rm -f "$_tmp"
                echo "WARNING: $SETTINGS_FILE の更新に失敗しました（退避先: $_backup）。" >&2
              fi
            else
              rm -f "$_tmp"
              echo "WARNING: $SETTINGS_FILE のバックアップ作成に失敗したため、既存ファイルを変更せずスキップしました。" >&2
            fi
          fi
        fi
      else
        # 初回: dotfiles 設定をそのままコピー
        mkdir -p "$SETTINGS_DIR"
        cp "$BASE_SETTINGS" "$SETTINGS_FILE"
        chmod 600 "$SETTINGS_FILE"
      fi
    '';

    # 公式プラグインの同期は未ログイン・オフライン時でも switch を落とさないよう --best-effort で実行する。
    home.activation.antigravityOfficialPlugins =
      lib.mkIf (cfg.officialPlugins != [ ]) (lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        if [[ ! -v DRY_RUN ]]; then
          ${agyPluginsSync}/bin/agy-plugins-sync --best-effort || true
        fi
      '');
  };
}
