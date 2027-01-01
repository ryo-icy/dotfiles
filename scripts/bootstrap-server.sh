#!/usr/bin/env bash
# 個人開発用 Linux サーバ向けの初回セットアップ
# 軽量 server プロファイルに必要なユニットのみ順番に実行する
#
# 使い方: bash scripts/bootstrap-server.sh
# root では実行しないこと

set -euo pipefail

UNITS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/units" && pwd)"

echo "=== Bootstrap: Nix + home-manager (server profile) ==="
echo ""

# Pre-flight チェック
if [[ "$(whoami)" == "root" ]]; then
  echo "ERROR: root では実行しないでください"
  exit 1
fi

EXPECTED_ARCH="x86_64"
CURRENT_ARCH="$(uname -m)"
if [[ "$CURRENT_ARCH" != "$EXPECTED_ARCH" ]]; then
  echo "ERROR: server プロファイルは ${EXPECTED_ARCH}-linux 専用です（現在: ${CURRENT_ARCH}）" >&2
  exit 1
fi

EXPECTED_USER="ryosh"
EXPECTED_HOME="/home/ryosh"
CURRENT_USER="$(whoami)"
if [[ "$CURRENT_USER" != "$EXPECTED_USER" ]] || [[ "$HOME" != "$EXPECTED_HOME" ]]; then
  echo "ERROR: server プロファイルはユーザー '${EXPECTED_USER}'（HOME='${EXPECTED_HOME}'）専用です（現在: ユーザー='${CURRENT_USER}', HOME='${HOME}'）" >&2
  exit 1
fi

echo "[1/3] 01-backup (server) ..."
bash "$UNITS_DIR/01-backup.sh" server
echo ""

echo "[2/3] 03-nix ..."
bash "$UNITS_DIR/03-nix.sh"
echo ""

echo "[3/3] 05-home-manager (server) ..."
DOTFILES_BACKUP_DONE=1 bash "$UNITS_DIR/05-home-manager.sh" server
echo ""

echo "=== Server bootstrap complete! ==="
echo ""
echo "次の手動ステップ:"
echo "  1. PATH と環境変数を反映:     再ログイン または source /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh"
echo "                                  （TZ と ~/.local/bin を反映するには source ~/.nix-profile/etc/profile.d/hm-session-vars.sh も必要。手順は README.md 参照）"
echo "  2. Claude Code にログイン:    claude"
echo "  3. Antigravity CLI にログイン: agy login --no-browser"
echo "  4. 公式プラグインを同期:      agy-plugins-sync"
echo "  5. 公式プラグインの OAuth 接続: agy を起動して /plugin（または初回ツール利用時の認可フロー）で接続"
echo "  6. 日常の設定更新:            nix run .#switch-server（または home-manager switch --flake \".#server\"）"
