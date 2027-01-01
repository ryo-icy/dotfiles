# dotfiles

開発環境（WSL2/Ubuntu および個人開発用の軽量 Linux サーバ）を、Nix + [home-manager](https://github.com/nix-community/home-manager) で宣言的に管理するための dotfiles リポジトリです。

WSL2 フル構成（`ryosh` プロファイル）では SSH に 1Password の SSH Agent を経由し、SSH 公開鍵と kubeconfig は 1Password からエクスポートして配置します。軽量 Linux サーバ向け構成（`server` プロファイル）では既存の SSH 鍵やシェル設定に触れず、`git`・`claude`・`agy` の共通環境のみを導入します。

## セットアップ

### WSL2 フル構成（`ryosh`）

新規:

```bash
git clone git@github.com:ryo-icy/dotfiles.git ~/codes/dotfiles
cd ~/codes/dotfiles
bash scripts/bootstrap.sh
```

`bootstrap.sh` は、既存設定のバックアップ、Docker / Nix / Home Manager の導入、1Password SSH Agent ブリッジの準備、公開鍵と kubeconfig の再配置までを順に実行します。LLM エージェント（Claude Code・Antigravity CLI・Codex・Copilot CLI）は Home Manager（`05-home-manager.sh`）が導入します。

既存:

```bash
cd ~/codes/dotfiles
home-manager switch --flake ".#ryosh"
```

または:

```bash
nix run .#switch
```

`05-home-manager.sh` と `nix run .#switch` は `-b "backup-<日時>"` を付けて実行するため、`~/.config/git/config`・`~/.claude/statusline-command.sh`・`~/.claude/settings.json`・`~/.config/nvim/init.lua` 等の既存実ファイルは日時付き別名で退避されます。`home-manager switch --flake ".#ryosh"` を直接実行する場合は、`-b` なしだと `force = true` のファイル（`~/.claude/settings.json`・`~/.gemini/config/hooks.json`・`~/.config/nvim/init.lua`）が退避なしで上書きされるため、事前に `bash scripts/units/01-backup.sh ryosh` を実行するか `-b "backup-$(date +%Y%m%d-%H%M%S)"` を付けてください。

特定の処理だけやり直したい場合は、`scripts/units/` 配下のユニットを個別に実行します。

### Linux サーバ向け軽量構成（`server`）

前提として、このプロファイルは `x86_64-linux` かつユーザー名 `ryosh`（`HOME=/home/ryosh`）専用です（`bootstrap-server.sh` および `05-home-manager.sh` の事前チェックで検証します）。

新規:

```bash
git clone git@github.com:ryo-icy/dotfiles.git ~/codes/dotfiles
cd ~/codes/dotfiles
bash scripts/bootstrap-server.sh
```

`bootstrap-server.sh`・`05-home-manager.sh server`・`nix run .#switch-server` はいずれも、適用前に `01-backup.sh server` を実行して既存の実ファイルや他ツール由来のシンボリックリンク（`~/.config/git/config`・`~/.claude/settings.json`・`~/.claude/statusline-command.sh`・`~/.gemini/config/hooks.json`）を退避し、`home-manager switch -b "backup-<日時>"` で既存の実ファイルを別名退避して続行します。`bootstrap-server.sh` ではこれに加えて Nix の導入（`ryo-icy-dotfiles.cachix.org` と `cache.numtide.com` の設定を含む）も行いますが、WSL2 向けユニット（Docker / npiperelay / SSH 鍵 / chsh / kubeconfig）は実行しません。`05-home-manager.sh server` は既存ファイルを事前削除しません（既存の `~/.gitconfig`・`~/.ssh/config`・`~/.zshrc` 等には触れません）。

> 注:
> - `-b` オプションを付けずに `home-manager switch --flake ".#server"` を直接実行すると、`force = true` のファイル（`~/.claude/settings.json`・`~/.gemini/config/hooks.json`）は退避されずに上書きされ、`~/.config/git/config` や `~/.claude/statusline-command.sh` は衝突で停止します。直接実行する場合は事前に `bash scripts/units/01-backup.sh server` を実行し、`-b "backup-$(date +%Y%m%d-%H%M%S)"` を付けてください。
> - `-b` オプションは他ツール由来のシンボリックリンクを退避しません。`01-backup.sh` が警告を出して衝突エラーで停止する場合は、手動で該当リンクを外してから再実行してください。
> - `~/.gemini/antigravity-cli/settings.json` はマージ方式のため、dotfiles 側と重複するキーや `permissions` 配列（CLI が追加した永続許可を含む）は dotfiles 側の内容で置き換わります（内容が変わる場合のみ、上書き直前に `settings.json.backup-<日時>` として自動退避されます）。`server` プロファイルでは `agy` が Turbo 相当設定（`toolPermission: "always-proceed"`・サンドボックス無効・ワークスペース外アクセス許可・アーティファクト自動続行）で反映されますが、`permissions.deny` ルールと安全ガードフック（`~/.gemini/config/hooks.json`）は維持されます。
> - 既存の `~/.gitconfig` を残した場合、同じ設定項目では `~/.gitconfig` が `~/.config/git/config`（dotfiles 側）より優先されるため、dotfiles 側の Git 設定を優先したい場合は内容を確認のうえ `~/.gitconfig` を退避または削除してください。

初回適用後は、以下の手動ステップを行ってください。

1. PATH と環境変数を反映する（再ログイン、または `source /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh`）。`server` プロファイルでは既存のシェル設定を管理しないため、`TZ` と `~/.local/bin` の PATH を反映したい場合は `~/.profile` や `~/.bashrc` へ以下を手動で追記してください。

   ```bash
   if [ -f "$HOME/.nix-profile/etc/profile.d/hm-session-vars.sh" ]; then
     . "$HOME/.nix-profile/etc/profile.d/hm-session-vars.sh"
   fi
   ```

2. `claude` を起動してログインする
3. `agy login --no-browser` で Antigravity CLI にログインする
4. `agy-plugins-sync` を実行して宣言済みの公式プラグイン（Gmail / Google Sheets / Google Calendar / Google Drive 等）を導入する
5. `agy` の `/plugin` または初回ツール利用時の認可フローで公式プラグインの OAuth 接続を行う

既存:

```bash
cd ~/codes/dotfiles
home-manager switch --flake ".#server"
```

または:

```bash
nix run .#switch-server
```

※ `home-manager switch --flake ".#server"` を直接実行する場合は、事前に `bash scripts/units/01-backup.sh server` を実行し、`-b "backup-$(date +%Y%m%d-%H%M%S)"` を付けてください。

## 日常運用

- 設定変更を反映するときは、プロファイルに応じた `home-manager switch` コマンド（WSL2 は `.#ryosh` / `nix run .#switch`、サーバは `.#server` / `nix run .#switch-server`）を使います。
- 依存を更新するときは `nix flake update` のあとに `flake.lock` をコミットし、再度 switch を実行します。
- LLM エージェントの更新は `nix flake update` 後に各プロファイルの switch で行います。
- `server` プロファイルで `agy` 公式プラグインを同期したいときは `agy-plugins-sync` を実行します。
- このリポジトリの Git hook は `just setup` で導入し、`just lint` でまとめて実行します。

`home.stateVersion` はパッケージ更新用の値ではなく、初回アクティベーション時点の互換性基準です。更新目的で変更しないでください。

## シークレットと外部管理

- SSH 公開鍵と kubeconfig はこのリポジトリで生成せず、1Password からエクスポートして再配置する運用です。
- SSH 公開鍵は `~/.ssh/imported_keys/`、kubeconfig は `~/.kube/config` に配置されます。
- SSH 秘密鍵は 1Password 管理を前提とし、配置はされません。
- Windows 側 named pipe を Linux 側ソケットへブリッジします。

再エクスポートが必要な場合:

```bash
op signin
bash scripts/export-ssh-keys.sh
bash scripts/export-kubeconfig.sh
```
