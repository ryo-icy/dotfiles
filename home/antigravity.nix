{ lib, pkgs, ... }:
let
  jsonFormat = pkgs.formats.json { };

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
in {
  # Antigravity App / CLI 共通のグローバルフック（~/.gemini/config/hooks.json）
  home.file.".gemini/config/hooks.json" = {
    source = hooksJson;
    force = true;
  };

  # Antigravity CLI (agy) の設定ファイルは ~/.gemini/antigravity-cli/settings.json。
  # CLI が /config や "Persist to settings.json" で書き換える項目を保持するため、
  # symlink ではなくマージ方式（dotfiles 側優先）で反映する。
  home.activation.antigravityCliSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    SETTINGS_DIR="$HOME/.gemini/antigravity-cli"
    SETTINGS_FILE="$SETTINGS_DIR/settings.json"
    BASE_SETTINGS="${../config/antigravity/cli-settings.json}"

    mkdir -p "$SETTINGS_DIR"

    if [ -f "$SETTINGS_FILE" ]; then
      # 既存ファイルに dotfiles 設定をマージ（dotfiles 側を優先）
      # tmp 経由でアトミックに書き込み、中断時のファイル破損を防ぐ
      _tmp=$(mktemp "$SETTINGS_DIR/.settings.json.XXXXXX")
      ${pkgs.jq}/bin/jq -s '.[0] * .[1]' "$SETTINGS_FILE" "$BASE_SETTINGS" > "$_tmp" \
        && mv "$_tmp" "$SETTINGS_FILE" \
        || rm -f "$_tmp"
    else
      # 初回: dotfiles 設定をそのままコピー
      cp "$BASE_SETTINGS" "$SETTINGS_FILE"
      chmod 644 "$SETTINGS_FILE"
    fi
  '';
}
