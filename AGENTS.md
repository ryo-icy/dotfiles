# AGENTS.md

このファイルは、このリポジトリで作業する AI Agent 向けの運用ルールを定義する。

## 言語設定

- 会話は常に日本語で行う。
- コード内コメント、エラーメッセージの説明、ドキュメントも日本語で扱う。

## このリポジトリで優先すること

このリポジトリは、WSL2/Ubuntu および Kubuntu 環境を Nix と home-manager で宣言的に管理するための正本である。初回構築は WSL2 が `scripts/bootstrap.sh`、Kubuntu が `scripts/bootstrap-kubuntu.sh`。日常更新は `nix run .#switch`（WSL2）/ `nix run .#switch-kubuntu`（Kubuntu）を前提とする。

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
- 新しい Home Manager モジュールを追加したら、`home/default.nix` の import と関連ドキュメントを同期する。

### LLM エージェント（Claude Code / Antigravity CLI / Codex / Copilot CLI）

- Claude Code・Antigravity CLI（旧 Gemini CLI）・Codex・Copilot CLI はすべて `llm-agents` input（github:numtide/llm-agents.nix）経由で Nix 管理する。
- `nix-claude-code` input は削除済み。npm による Gemini CLI インストールも廃止。
- Claude Code の導入や更新のために `scripts/units/06-claude.sh` を前提にしない。導入は Home Manager 側で扱う。

### Antigravity（App / CLI）

- Antigravity CLI（バイナリ名: `agy`）は Google の Gemini CLI 後継ツール（Gemini CLI は 2026-06-18 廃止）。旧 Gemini CLI 互換の `~/.gemini/settings.json`・`~/.gemini/policies/`・`~/.gemini/hooks/` は使用しない。
- WSL2 では Windows 側の `agy` が PATH に混入しうるため、存在確認を `command -v agy` だけで済ませない。
- `home/antigravity.nix` は以下の3系統を管理する:
  - `~/.gemini/config/hooks.json`: Antigravity App / CLI 共通のグローバルフック。`PreToolUse` の `antigravity-safety-guard` で破壊的コマンド（`git reset`, `git push --force`, `rm -rf`, `sudo`, `op` 等）や機密ファイル（`.env`, `~/.kube/config`）アクセスをブロックする。
  - `~/.gemini/config/plugins/<name>/`: Antigravity App / CLI 共通のグローバル MCP プラグイン（`grafana-mcp`, `argocd-mcp`, WSL2 のみ `unity-mcp`）。グローバル `~/.gemini/config/mcp_config.json` を専有しないため手動追加（hister 等）と競合せず、UI からプラグイン単位で個別に ON/OFF できる。
  - `~/.gemini/antigravity-cli/settings.json`: Antigravity CLI（`agy`）専用設定。CLI 自身が `/config` や永続許可で書き換えるため、symlink ではなくマージ方式で `config/antigravity/cli-settings.json`（`enableTerminalSandbox`, `toolPermission: "proceed-in-sandbox"`, `permissions`）を反映する。
- Antigravity App の権限プリセット（`Auto` / `proceed-in-sandbox` など安全なコマンドの自動実行設定）は UI（Settings > Permissions）側で管理する。`PreToolUse` フックの `"allow"` はパススルーであり自動承認にはならないため、自動実行は App の Settings UI（CLI は `settings.json`）、危険操作のブロックは共通 `hooks.json` に役割分担する。

### Codex

- Codex CLI 自体は Nix 管理パッケージとして扱う。
- `~/.codex/config.toml` をこのリポジトリで管理する場合、Codex が `projects` や `notice` を追記する前提で、symlink ではなくマージ方式を使う。

### Hister（個人検索エンジン）

- histerサーバーはarcana（Komodoで管理するDockerホスト）上のコンテナとして稼働する。以前はhome-managerのsystemd `--user`サービス（`home/hister.nix`）として常駐させていたが、この構成は撤去済み。サーバーURLは`http://10.0.1.240:4433`固定。
- 各エージェントへのMCP登録（例: Claude Codeなら`claude mcp add --transport http --scope user hister http://10.0.1.240:4433/mcp`）はそのエージェント自身の実行時状態ファイル（Claude Codeなら`~/.claude.json`、Antigravity CLIなら`~/.gemini/`配下等）に書き込まれるため、Nix管理の対象外。旧URL（`127.0.0.1:4433/mcp`）で登録済みの端末では再登録が必要。
- `rules.json`（skip/priority/aliases）はarcana側のhisterコンテナが持つ運用データであり、ローカルの`~/.config/hister/rules.json`はもう参照されない。エイリアス等の設定変更はarcana側で行う。

### Grafana MCP

- `mcp-grafana`（grafana/mcp-grafana）バイナリは `home/packages.nix` で Nix 管理する。nixpkgs収録パッケージのため、hister等と異なり `home/pkgs/` に個別derivationは不要。
- Claude CodeとAntigravity（App / CLI共通）へのMCP登録は対話的コマンドやグローバル設定ファイルの直接管理を使わず、それぞれの「プラグイン」機能で宣言的に行う。Claude Code向けは`home/claude.nix`がローカルマーケットプレイス（`~/.claude/grafana-mcp-marketplace/`）をNixでビルドし`config/claude/settings.json`で有効化する。Antigravity向けは`home/antigravity.nix`が`~/.gemini/config/plugins/grafana-mcp/`（`plugin.json` + `mcp_config.json`）を配置し、自動検出させる。
- GrafanaのURL・サービスアカウントトークンは生成される`.mcp.json` / `mcp_config.json`（Nixストアに置かれ world-readable）に書かない。`command`を`home/lib/mcp.nix`の`mkOpSecretWrapper`で作るラッパーにし、MCPサーバー起動時にラッパーが1Password（アイテム名: `Grafana Viewer Access`）から取得して環境変数に入れ、本体をexecする。以前は`${VAR}`参照＋シェルでのexport方式だったが、デスクトップアプリから WSL 環境を開くと対話シェルを経由しないためexportできず、廃止した。mcp-grafanaはstdioモードでのブラウザSSO/OAuthログインに対応していないため、静的トークン方式しか選べない。
- WSL2のラッパーはLinux版`op`ではなくWindows側の`op.exe`を使う。Linux版はWindowsの1Passwordアプリと連携できず毎回`op signin`が要るが、`op.exe`ならアプリ連携（Windows Hello）で認証できる。前提としてWindowsに1Password CLIを導入し（`winget install AgileBits.1Password.CLI`）、1Passwordアプリの設定で「1Password CLI と連携」を有効にしておく。MCP起動のたびに認証ダイアログが出うる。なおWSL2 interopはWindowsバイナリ起動時に親の`stdin`パイプを消費するため、`op`呼び出しに`</dev/null`を付けないとMCPクライアントが送信済みの`initialize`リクエストが消失してタイムアウトする。Kubuntuでは Nix 管理の`op`をそのまま使う。
- 対象の環境変数が両方とも既に設定されていれば、ラッパーは1Passwordを参照せずその値を使う（手動での上書き用）。
- Codex等の他エージェント（ArgoCD MCP含む）への登録は同様のプラグイン機構を持たない場合が多く、hister同様に各エージェントの実行時状態ファイルへ手動登録する（Nix管理対象外）。

### ArgoCD MCP

- ArgoCD MCP（argoproj-labs/mcp-for-argocd）はnixpkgs未収録のため、Nixでのビルドはせず、上流推奨の`npx -y argocd-mcp@latest stdio`で起動する（`npx`は`nodejs_24`に含まれる）。バージョンは固定しておらず、起動時にnpmから取得する。
- 登録方式はGrafana MCPと同じ（Claude Code向けは`~/.claude/argocd-mcp-marketplace/`、Antigravity向けは`~/.gemini/config/plugins/argocd-mcp/`）。
- ArgoCDのURL・APIトークンもGrafanaと同じ`home/lib/mcp.nix`のラッパー方式で、1Password（アイテム名: `ArgoCD Access`、トークンは`password`フィールド）から起動時に取得する。

### Unity MCP

- MCP for Unity（CoplayDev/unity-mcp）のサーバーはWindows側のUnityエディタが起動するため、WSL側では本体を導入・起動せず、`http://127.0.0.1:8080/mcp`へのHTTP接続だけを登録する。サーバーのバージョンはUnityプロジェクトに入れたパッケージ側で決まる。
- 登録方式はGrafana MCPと同じ（Claude Code向けは`~/.claude/unity-mcp-marketplace/`、Antigravity向けは`~/.gemini/config/plugins/unity-mcp/`）。認証情報は不要なため`mkOpSecretWrapper`は使わない。
- WSL2から`127.0.0.1`でWindows側に届くのは、`.wslconfig`の`networkingMode=mirrored`が有効な場合だけ。NATモードを前提に`0.0.0.0`での待ち受けやportproxyで回避しない（任意のC#を実行できるMCPがLANに露出しうる）。
- Unityでサーバー（HTTP Local）を起動していない間は接続エラーになるが、異常ではない。起動後にClaude Codeの`/mcp`またはAntigravityのMCP設定から再接続する。
- `config/claude/settings.json`は全環境で共通のため、Claude CodeではKubuntuでもプラグインは有効になるがサーバー定義を空にして接続しない。AntigravityではKubuntu（`isWSL = false`）に`unity-mcp`プラグイン自体を配置しない。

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
- WSL2: Windows 側 named pipe を socat でブリッジし、`SSH_AUTH_SOCK=/tmp/ssh-agent-1p.sock` に設定する（`home/wsl.nix`）。
- Kubuntu: 1Password for Linux デスクトップアプリが `~/.1password/agent.sock` を提供する（`home/kubuntu.nix`）。

### Kubuntu / Wayland

- Kubuntu は KDE Plasma の Wayland セッション（`plasma-workspace-wayland` パッケージ）を使用する。`scripts/units/12-wayland.sh` が導入し、bootstrap 後に SDDM で「Plasma (Wayland)」を選択して初回ログインする必要がある。
- タッチパッドジェスチャーは `libinput-gestures` + `qdbus` で実装する。KDE Wayland は `zwp_virtual_keyboard_manager_v1` を実装していないため `xdotool`・`wtype` によるキー注入は動作しない。KDE グローバルショートカットは `qdbus org.kde.kglobalaccel` 経由で呼び出す。
- KWin の `SwipeMinFingerCount=4`（`kwinrc [Gestures]`）で 3本指スワイプを KWin ジェスチャー認識から除外し、libinput-gestures に完全委任する。これを設定しないと 3本指スワイプがスクロールとして漏れる。
- タッチパッド設定（NaturalScroll・tapToClick・clickMethod）は `touchpadxlibinputrc` に書き `kcminit kcm_touchpad` autostart で適用する。`qdbus org.kde.KWin /KWin reconfigure` だけでは touchpadxlibinputrc が再読み込みされない。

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

設定反映（WSL2）:

```bash
home-manager switch --flake ".#ryosh"
```

または:

```bash
nix run .#switch
```

設定反映（Kubuntu）:

```bash
home-manager switch --flake ".#ryosh-kubuntu"
```

または:

```bash
nix run .#switch-kubuntu
```

依存更新を伴う場合:

```bash
nix flake update
git add flake.lock
git commit -m "chore: nix flake update"
home-manager switch --flake ".#<設定名>"
```

シークレットの再配置:

```bash
op signin
bash scripts/export-ssh-keys.sh
bash scripts/export-kubeconfig.sh
```

Grafana/ArgoCD MCPのトークンはラッパーが`op item get <アイテム> --format json --reveal`で取得し、`password`ラベルのフィールドを使う（ラベルは`credential`ではない）。`--fields`で値を取る場合、`--reveal`を付けないとCONCEALEDフィールドが`[use '... --reveal' to reveal]`という文字列で返り、Grafana側で401 Invalid API keyになる。MCPが接続できないときは、`~/.claude/grafana-mcp-marketplace/grafana-mcp/.mcp.json`の`command`をターミナルから直接実行するとラッパーのエラーを確認できる。

新規端末への Nix trusted-users / cachix 初期設定（bootstrap を実行しない既存環境向け）:

```bash
printf 'trusted-users = root ryosh\nextra-substituters = https://ryo-icy-dotfiles.cachix.org\nextra-trusted-public-keys = ryo-icy-dotfiles.cachix.org-1:b0DWdQSrNhcUcy0WcXH3JuAK4KqA3wGayM9T4YRdpBk=\n' \
  | sudo tee -a /etc/nix/nix.custom.conf && sudo systemctl restart nix-daemon
```

`/etc/nix/nix.conf` は Determinate Systems が管理・上書きするため変更しない。設定は `nix.custom.conf` に書き込む（再起動後も保持される）。新規端末では `scripts/units/03-nix.sh`（bootstrap 経由）が自動で行う。
