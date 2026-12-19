{ lib, isWSL ? true, ... }: {
  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    shellAliases = {
      ls   = "eza --icons --git";
      ll   = "eza --icons --git -l";
      la   = "eza --icons --git -la";
      lt   = "eza --icons --git --tree --level=2";
      # bat is the Nix package binary name (apt installs it as batcat)
      cat  = "bat";

      grep = "grep --color";
      gpull  = "git switch $(git symbolic-ref refs/remotes/origin/HEAD | sed 's|refs/remotes/origin/||') && git pull";
      gclean = "git fetch -p && git branch --merged | grep -v '*' | xargs -r git branch -d";
      greset = "git reset --soft HEAD^";
      greset-all = "git reset --hard HEAD^";
      lg = "lazygit";

      vi   = "nvim";
      vim  = "nvim";

      # ccusage は Nix 管理のバイナリを直接使用（packages.nix 参照）
      ccu  = "ccusage";
      ccum = "ccusage monthly";
      ccus = "ccusage session";
    # WSL2: クリップボードへのコピー（文字コードを CP932 に変換してから clip.exe へ渡す）
    } // lib.optionalAttrs isWSL { clip = "iconv -t cp932 | clip.exe"; };

    initContent = lib.mkMerge [
      ''
        # kubectl オートコンプリート
        source <(kubectl completion zsh)

        # GitHub リポジトリを fzf で選択して ghq でクローン（~/codes 以下）
        function gclone() {
          local repo
          repo=$(gh api --paginate /user/repos --jq '.[].ssh_url' | fzf)
          [[ -n "$repo" ]] && ghq get "$repo"
        }

        # ghq 管理のリポジトリを fzf で選択して cd（引数があればあいまい検索）
        function gcd() {
          local selected
          local list
          list=$(ghq list)
          if [ -n "$1" ]; then
            selected=$(echo "$list" | grep -i "$1" | head -1)
          else
            selected=$(echo "$list" | fzf --height=40%)
          fi

          if [ -n "$selected" ]; then
            cd "$(ghq root)/$selected" || return
          fi
        }

        # Grafana MCP用のURL・トークンを1PasswordからexportしてClaude Codeを起動
        function grafana-env() {
          export GRAFANA_URL
          export GRAFANA_SERVICE_ACCOUNT_TOKEN
          GRAFANA_URL=$(op item get "Grafana Viewer Access" --format json | jq -r '.urls[0].href') || return
          GRAFANA_SERVICE_ACCOUNT_TOKEN=$(op item get "Grafana Viewer Access" --fields password --reveal) || return
        }

        function argocd-env() {
          export ARGOCD_BASE_URL
          export ARGOCD_API_TOKEN
          ARGOCD_BASE_URL=$(op item get "ArgoCD Access" --format json | jq -r '.urls[0].href') || return
          ARGOCD_API_TOKEN=$(op item get "ArgoCD Access" --fields password --reveal) || return
        }
      ''
      (lib.optionalString (!isWSL) ''
        # X11/Wayland セッション種別を自動検出してクリップボードへコピー
        function clip() {
          if [ "''${XDG_SESSION_TYPE}" = "wayland" ] || [ -n "''${WAYLAND_DISPLAY}" ]; then
            wl-copy "$@"
          else
            xclip -selection clipboard "$@"
          fi
        }
      '')
      (lib.mkAfter ''
        command -v mise >/dev/null 2>&1 && eval "$(mise activate zsh)"
      '')
    ];
  };

  programs.direnv = {
    enable = true;
    enableZshIntegration = true;
    nix-direnv.enable = true;
  };
}
