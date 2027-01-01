# AGENTS.md

このファイルは、このリポジトリで作業する AI Agent 向けの運用ルールを定義する。

## 言語設定

- 会話は常に日本語で行う。
- コード内コメント、エラーメッセージの説明、ドキュメントも日本語で扱う。

## このリポジトリで優先すること

このリポジトリは、WSL2/Ubuntu 環境および個人開発用の軽量 Linux サーバ環境を Nix と home-manager で宣言的に管理するための正本である。WSL2 の初回構築は `scripts/bootstrap.sh` と `nix run .#switch`、Linux サーバの初回構築は `scripts/bootstrap-server.sh` と `nix run .#switch-server` を前提とする。

ルートのドキュメントは高レベルの方針だけを書く。あるディレクトリ固有の運用や判断基準は、そのディレクトリの `README.md` または `AGENTS.md` に置き、上位ドキュメントへ詳細を積み増さない。

## ドキュメント原則

- `README.md` は人間向け、`AGENTS.md` は AI Agent 向けとして役割を分ける。
- `CLAUDE.md` や `GEMINI.md` を置く場合は別管理せず、`AGENTS.md` へのシンボリックリンクにする。
- tree 形式やファイル一覧をドキュメントに書かない。構造説明が必要なら prose で責務だけを書く。
- 設計理由、制約、正本、変更時の非自明な手順を書く。コードを読めば分かる説明は避ける。
- ある変更が特定ディレクトリだけに閉じるなら、ルートではなくそのディレクトリのドキュメントを更新する。

## 重要な設計判断

### Home Manager

- `home.stateVersion` は初回 `home-manager switch` 時点の互換性基準であり、以後変更しない。
- 新しい Home Manager モジュールを追加したら、`home/default.nix`（および必要なら `home/server.nix`）の import と関連ドキュメントを同期する。
- プロファイルは WSL2 フル構成（`homeConfigurations."ryosh"` / `home/default.nix`）と軽量 Linux サーバ向け構成（`homeConfigurations."server"` / `home/server.nix`）に分離し、共通の基礎設定は `home/common.nix` に置く。
- 共通モジュール（`git.nix`, `llm-agents.nix`, `claude.nix`, `antigravity.nix`）は `dotfiles.*` オプションのデフォルトを最小構成（サーバ向け）とし、WSL2 / 1Password / デスクトップ依存の機能は `home/default.nix` で明示的に有効化する。`server` プロファイルには `wsl.nix`・`ssh.nix`・1Password 依存 MCP・シェル切替・デスクトップ向けツール群を含めない。
- `config/claude/settings.json` は全環境共通の正本（`model`, `worktreeConfig`, `permissions`, `statusLine`）だけを持ち、WSL2 向けの MCP マーケットプレイス定義とフック（`rtk-rewrite.sh` / `notify.sh`）は `home/claude.nix` 側でオプション有効時のみ合成する。
- `scripts/units/01-backup.sh` と `scripts/units/05-home-manager.sh` は第1引数でプロファイル名（既定 `ryosh`）を受け取り、退避・事前削除の対象をプロファイルごとに限定する。`01-backup.sh server` は適用後にシンボリックリンクへ置き換わる対象（`~/.config/git/config`・`~/.claude/settings.json`・`~/.claude/statusline-command.sh`・`~/.gemini/config/hooks.json`）、`01-backup.sh ryosh` は加えて `~/.zshrc`・`~/.gitconfig`・`~/.config/starship.toml`・`~/.config/nvim/init.lua`・`~/.ssh/config` を `$HOME` からの相対パスを保持して退避する。`/nix/store/*-home-manager-files/*` 以外のシンボリックリンクも警告のうえ `cp -P` で退避する。`05-home-manager.sh` は単独実行時の退避漏れを防ぐため、事前チェック通過後に `DOTFILES_BACKUP_DONE=1` でなければ `01-backup.sh` を自動実行する（`bootstrap.sh` / `bootstrap-server.sh` からは `DOTFILES_BACKUP_DONE=1` を渡して二重退避を避ける）。`05-home-manager.sh server` は既存ファイルを事前削除しない（`programs.git` の書き込み先は `~/.config/git/config` であり `~/.gitconfig` の削除は不要。残した `~/.gitconfig` は同一項目で dotfiles 側より優先される）。`05-home-manager.sh`（両プロファイル）・`nix run .#switch`・`nix run .#switch-server` はいずれも `-b "backup-<日時>"` を付けて既存の実ファイルを別名退避して続行し（home-manager 固定版の slow path では `force = true` の実ファイルも `-b` で退避される。`-b` なしだと `force = true` の実ファイルは退避なしで上書きされる）、`switch-server` は他ツール由来リンクの退避も含め実行前に `01-backup.sh server` も呼ぶ。
- `scripts/bootstrap-server.sh` と `scripts/units/05-home-manager.sh` は `flake.nix` / `home/common.nix` の固定値（`x86_64-linux`・ユーザー `ryosh`・`HOME=/home/ryosh`）を事前チェックし、一致しなければ Nix 導入やファイル操作の前に終了する。
- `server` プロファイルはシェル設定（bash / zsh）を管理しないため、`hm-session-vars.sh`（`TZ`・`~/.local/bin`）の読み込みは既存シェル設定に触れず、`README.md` の手動手順に委ねる。

### LLM エージェント（Claude Code / Antigravity CLI / Codex / Copilot CLI）

- Claude Code・Antigravity CLI（旧 Gemini CLI）・Codex・Copilot CLI はすべて `llm-agents` input（github:numtide/llm-agents.nix）経由で Nix 管理する。
- `nix-claude-code` input は削除済み。npm による Gemini CLI インストールも廃止。
- Claude Code の導入や更新のために `scripts/units/06-claude.sh` を前提にしない。導入は Home Manager 側で扱う。

### Antigravity（App / CLI）

- Antigravity CLI（バイナリ名: `agy`）は Google の Gemini CLI 後継ツール（Gemini CLI は 2026-06-18 廃止）。旧 Gemini CLI 互換の `~/.gemini/settings.json`・`~/.gemini/policies/`・`~/.gemini/hooks/` は使用しない。
- WSL2 では Windows 側の `agy` が PATH に混入しうるため、存在確認を `command -v agy` だけで済ませない。
- `home/antigravity.nix` は以下の系統を管理する:
  - `~/.gemini/config/hooks.json`: Antigravity App / CLI 共通のグローバルフック。`PreToolUse` の `antigravity-safety-guard` で破壊的コマンド（`git reset`, `git push --force`, `rm -rf`, `sudo`, `op` 等）や機密ファイル（`.env`, `~/.kube/config`）アクセスをブロックする。
  - `~/.gemini/config/plugins/<name>/`: Antigravity App / CLI 共通のグローバル MCP プラグイン（`grafana-mcp`, `argocd-mcp`, `unity-mcp`, `blender-mcp`）。`dotfiles.antigravity.enableWslMcp = true` のプロファイルでのみ配置する。グローバル `~/.gemini/config/mcp_config.json` を専有しないため手動追加の MCP サーバーと競合せず、UI からプラグイン単位で個別に ON/OFF できる。
  - `~/.gemini/antigravity-cli/settings.json`: Antigravity CLI（`agy`）専用設定。CLI が `/config` 等で書き換える非重複キーを保持するため、symlink ではなくマージ方式で `config/antigravity/cli-settings.json`（`enableTerminalSandbox`, `toolPermission: "proceed-in-sandbox"`, `permissions`）を反映する。`dotfiles.antigravity.enableTurbo = true`（`server` プロファイルで有効）のときは、`config/antigravity/cli-settings.json` をベースに `enableTerminalSandbox: false`・`toolPermission: "always-proceed"`・`allowNonWorkspaceAccess: true`・`artifactReviewPolicy: "always-proceed"` を合成して反映する（`permissions.deny` と `hooks.json` の安全ガードは維持）。`jq` の `*` マージのため、重複キーおよび `permissions` 配列（CLI が追加した永続許可を含む）は dotfiles 側の内容で置き換わる。`DRY_RUN`（`-n`）では書き込まず、既存ファイルが有効な JSON オブジェクトでない場合は警告を出してスキップする。マージ結果に差分があるときだけ上書き直前に `settings.json.backup-<日時>` へ権限保持コピーで退避する。
  - `agy` 公式プラグインの宣言的同期: `dotfiles.antigravity.officialPlugins`（例: `gmail@antigravity-plugins-official`）が非空のプロファイルで `agy-plugins-sync` を導入する。公式プラグインの中身を Nix ストアに固定せず、`agy plugin list --json` と照合して未導入のみ `install`、無効のみ `enable` する additive reconcile 方式とする（宣言外の既存プラグインは削除しない）。Windows 側 `agy` の混入を避けるため Nix 管理バイナリをフルパスで呼び出し、activation での停滞を防ぐため各呼び出しに `timeout` と `</dev/null` を付ける（`runtimeInputs` に `pkgs.git`・`pkgs.coreutils`・`pkgs.jq` を含む）。Marketplace インストールには有効な `agy` ログインセッションが必要なため、`home.activation` からは `--best-effort` で呼び出し、未ログイン・オフライン時は警告を出して `switch` 全体を落とさない。ログイン後に手動で `agy-plugins-sync` を再実行できる。
- Antigravity App の権限プリセット（`Auto` / `proceed-in-sandbox` など安全なコマンドの自動実行設定）は UI（Settings > Permissions）側で管理する。`PreToolUse` フックの `"allow"` はパススルーであり自動承認にはならないため、自動実行は App の Settings UI（CLI は `settings.json`）、危険操作のブロックは共通 `hooks.json` に役割分担する。

### Codex

- Codex CLI 自体は Nix 管理パッケージとして扱う。
- `~/.codex/config.toml` をこのリポジトリで管理する場合、Codex が `projects` や `notice` を追記する前提で、symlink ではなくマージ方式を使う。

### Grafana MCP

- `mcp-grafana`（grafana/mcp-grafana）バイナリは `home/packages.nix` で Nix 管理する。nixpkgs収録パッケージのため、`home/pkgs/` に個別derivationは不要。
- Claude CodeとAntigravity（App / CLI共通）へのMCP登録は対話的コマンドやグローバル設定ファイルの直接管理を使わず、それぞれの「プラグイン」機能で宣言的に行う。Claude Code向けは`home/claude.nix`がローカルマーケットプレイス（`~/.claude/grafana-mcp-marketplace/`）をNixでビルドし`config/claude/settings.json`で有効化する。Antigravity向けは`home/antigravity.nix`が`~/.gemini/config/plugins/grafana-mcp/`（`plugin.json` + `mcp_config.json`）を配置し、自動検出させる。
- GrafanaのURL・サービスアカウントトークンは生成される`.mcp.json` / `mcp_config.json`（Nixストアに置かれ world-readable）に書かない。`command`を`home/lib/mcp.nix`の`mkOpSecretWrapper`で作るラッパーにし、MCPサーバー起動時にラッパーが1Password（アイテム名: `Grafana Viewer Access`）から取得して環境変数に入れ、本体をexecする。以前は`${VAR}`参照＋シェルでのexport方式だったが、デスクトップアプリから WSL 環境を開くと対話シェルを経由しないためexportできず、廃止した。mcp-grafanaはstdioモードでのブラウザSSO/OAuthログインに対応していないため、静的トークン方式しか選べない。
- ラッパーはLinux版`op`ではなくWindows側の`op.exe`を使う。Linux版はWindowsの1Passwordアプリと連携できず毎回`op signin`が要るが、`op.exe`ならアプリ連携（Windows Hello）で認証できる。前提としてWindowsに1Password CLIを導入し（`winget install AgileBits.1Password.CLI`）、1Passwordアプリの設定で「1Password CLI と連携」を有効にしておく。MCP起動のたびに認証ダイアログが出うる。なおWSL2 interopはWindowsバイナリ起動時に親の`stdin`パイプを消費するため、`op`呼び出しに`</dev/null`を付けないとMCPクライアントが送信済みの`initialize`リクエストが消失してタイムアウトする。
- 対象の環境変数が両方とも既に設定されていれば、ラッパーは1Passwordを参照せずその値を使う（手動での上書き用）。
- Codex等の他エージェント（ArgoCD MCP含む）への登録は同様のプラグイン機構を持たない場合が多く、各エージェントの実行時状態ファイルへ手動登録する（Nix管理対象外）。

### ArgoCD MCP

- ArgoCD MCP（argoproj-labs/mcp-for-argocd）はnixpkgs未収録のため、Nixでのビルドはせず、上流推奨の`npx -y argocd-mcp@latest stdio`で起動する（`npx`は`nodejs_24`に含まれる）。バージョンは固定しておらず、起動時にnpmから取得する。
- 登録方式はGrafana MCPと同じ（Claude Code向けは`~/.claude/argocd-mcp-marketplace/`、Antigravity向けは`~/.gemini/config/plugins/argocd-mcp/`）。
- ArgoCDのURL・APIトークンもGrafanaと同じ`home/lib/mcp.nix`のラッパー方式で、1Password（アイテム名: `ArgoCD Access`、トークンは`password`フィールド）から起動時に取得する。

### Unity MCP

- MCP for Unity（CoplayDev/unity-mcp）のサーバーはWindows側のUnityエディタが起動するため、WSL側では本体を導入・起動せず、`http://127.0.0.1:8080/mcp`へのHTTP接続だけを登録する。サーバーのバージョンはUnityプロジェクトに入れたパッケージ側で決まる。
- 登録方式はGrafana MCPと同じ（Claude Code向けは`~/.claude/unity-mcp-marketplace/`、Antigravity向けは`~/.gemini/config/plugins/unity-mcp/`）。認証情報は不要なため`mkOpSecretWrapper`は使わない。
- WSL2から`127.0.0.1`でWindows側に届くのは、`.wslconfig`の`networkingMode=mirrored`が有効な場合だけ。NATモードを前提に`0.0.0.0`での待ち受けやportproxyで回避しない（任意のC#を実行できるMCPがLANに露出しうる）。
- Unityでサーバー（HTTP Local）を起動していない間は接続エラーになるが、異常ではない。起動後にClaude Codeの`/mcp`またはAntigravityのMCP設定から再接続する。

### Blender MCP

- 公式のBlender Lab MCP（`projects.blender.org/lab/blender_mcp`）は、Windows側のBlenderアドオンが`127.0.0.1:9876`でTCPソケットサーバーを起動し、WSL側でstdio MCPサーバー（`blender-mcp`）を中継プロセスとして動かす2層構成になっている（Unity MCPのように直接HTTP接続する方式ではない）。
- `blender-mcp` v1.0.3は`mcp[cli]>=1.2.0,<2`を要求するが、nixpkgsの`python3Packages.mcp`は2.x（`FastMCP`廃止）で互換性がないため、`home/lib/mcp.nix`の`blenderMcpWrapper`がNixで固定取得したソースから初回起動時に`uv`（`pkgs.uv` + `pkgs.python312`）で`~/.cache/blender-mcp/venv`へ専用venvを構築し、2回目以降はそのvenvから直接`exec`する。認証情報は不要なため`mkOpSecretWrapper`は使わない。
- 登録方式は他のMCPと同じ（Claude Code向けは`~/.claude/blender-mcp-marketplace/`、Antigravity向けは`~/.gemini/config/plugins/blender-mcp/`）。Antigravity Marketplaceの公式`blender`プラグインはLinux側の`blender`同梱Pythonでvenvを作ろうとするためWSL2では動作しない。
- WSL2から`127.0.0.1:9876`でWindows側のBlenderアドオンに届くのは、Unity MCP同様`.wslconfig`の`networkingMode=mirrored`が有効な場合だけ。任意のPythonを実行できるためローカルバインドのまま運用する。Blenderやアドオンのサーバーが未起動の間はツール呼び出し時に接続エラーになるが異常ではない。

### Agent Skills

- 共通スキルの正本は `config/agents/skills/` に置く。
- 配信の有効化や target の切り替えは Home Manager 側の設定を正本とする。
- 配信先やスキル運用の詳細は `config/agents/README.md` で管理する。

### Git Hook

- `prek` 本体は Nix 管理するが、hook 自体は各リポジトリで個別に導入する。
- グローバル `core.hooksPath` は設定しない。
- このリポジトリの定型操作は `just setup` と `just lint` を入口にする。

### 1Password / SSH Agent

- `core.sshCommand` を上書きして回避しない。Linux 側の `~/.ssh/config` と `SSH_AUTH_SOCK` を前提に保つ。
- Windows 側 named pipe を socat でブリッジし、`SSH_AUTH_SOCK=/tmp/ssh-agent-1p.sock` に設定する（`home/wsl.nix`）。

### Nix 管理のカスタムパッケージ

- nixpkgs 未収録ツールは `home/pkgs/` で管理する。
- NPM 系ツールを Nix でビルドする場合は、サンドボックスのネットワーク制限と壊れた symlink の扱いに注意する。

## 変更時の判断基準

- `README.md` と `AGENTS.md` に同じ事実を書いている場合は、片方だけ更新しない。
- `bootstrap.sh` や `scripts/units/` の順序、役割、前提が変わったら両方のドキュメントを更新する。
- ファイルを追加しただけではドキュメント更新は不要。設計意図、責務、導線が変わるときだけ更新する。
- 新しいディレクトリに固有ルールが生まれたら、そのディレクトリへ `README.md` または `AGENTS.md` を追加する。
- 他人の未コミット変更がある前提で作業し、依頼されていない差分を戻さない。

## 変更時の実務メモ

設定反映:

```bash
# WSL2 フル構成
home-manager switch --flake ".#ryosh"
# または: nix run .#switch

# Linux サーバ軽量構成
home-manager switch --flake ".#server"
# または: nix run .#switch-server
```

依存更新を伴う場合:

```bash
nix flake update
git add flake.lock
git commit -m "chore: nix flake update"
home-manager switch --flake ".#ryosh"
```

シークレットの再配置:

```bash
op signin
bash scripts/export-ssh-keys.sh
bash scripts/export-kubeconfig.sh
```

Grafana/ArgoCD MCPのトークンはラッパーが`op item get <アイテム> --format json --reveal`で取得し、`password`ラベルのフィールドを使う（ラベルは`credential`ではない）。`--fields`で値を取る場合、`--reveal`を付けないとCONCEALEDフィールドが`[use '... --reveal' to reveal]`という文字列で返り、Grafana側で401 Invalid API keyになる。MCPが接続できないときは、`~/.claude/grafana-mcp-marketplace/grafana-mcp/.mcp.json`の`command`をターミナルから直接実行するとラッパーのエラーを確認できる。

新規端末への Nix trusted-users / substituter 初期設定（bootstrap を実行しない既存環境向け）:

```bash
printf 'trusted-users = root ryosh\nextra-substituters = https://ryo-icy-dotfiles.cachix.org\nextra-trusted-public-keys = ryo-icy-dotfiles.cachix.org-1:b0DWdQSrNhcUcy0WcXH3JuAK4KqA3wGayM9T4YRdpBk=\nextra-substituters = https://cache.numtide.com\nextra-trusted-public-keys = niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=\n' \
  | sudo tee -a /etc/nix/nix.custom.conf && sudo systemctl restart nix-daemon
```

`/etc/nix/nix.conf` は Determinate Systems が管理・上書きするため変更しない。設定は `nix.custom.conf` に書き込む（再起動後も保持される）。新規端末では `scripts/units/03-nix.sh`（`bootstrap.sh` / `bootstrap-server.sh` 経由）が自動で行う。
