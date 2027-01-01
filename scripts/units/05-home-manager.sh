#!/usr/bin/env bash
# home-manager switch を実行する
# home-manager が所有する予定のファイルを先に削除してから switch する
# 使い方: bash scripts/units/05-home-manager.sh [ryosh|server]
# 単独実行可能

set -euo pipefail

PROFILE="${1:-ryosh}"

case "$PROFILE" in
  ryosh)
    targets=(~/.zshrc ~/.gitconfig ~/.config/starship.toml ~/.ssh/config)
    ;;
  server)
    # server プロファイルでは既存ファイルを事前削除しない
    # （programs.git の書き込み先は ~/.config/git/config のため ~/.gitconfig の削除は不要。
    #   既存の実ファイルは 01-backup.sh で退避したうえ、switch の -b で日時付き別名へ移動して続行する）
    targets=()
    ;;
  *)
    echo "  ERROR: 未対応のプロファイルです: ${PROFILE}（指定可能: ryosh, server）" >&2
    exit 1
    ;;
esac

# home/common.nix および flake.nix（x86_64-linux）の固定値と整合させる
EXPECTED_USER="ryosh"
EXPECTED_HOME="/home/ryosh"
EXPECTED_ARCH="x86_64"
CURRENT_USER="$(whoami)"
CURRENT_ARCH="$(uname -m)"
if [[ "$CURRENT_ARCH" != "$EXPECTED_ARCH" ]]; then
  echo "  ERROR: この設定は ${EXPECTED_ARCH}-linux 専用です（現在: ${CURRENT_ARCH}）" >&2
  exit 1
fi
if [[ "$CURRENT_USER" != "$EXPECTED_USER" ]] || [[ "$HOME" != "$EXPECTED_HOME" ]]; then
  echo "  ERROR: この設定はユーザー '${EXPECTED_USER}'（HOME='${EXPECTED_HOME}'）専用です（現在: ユーザー='${CURRENT_USER}', HOME='${HOME}'）" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 単独実行時も既存の実ファイルや他ツール由来リンクを switch 前に退避する
# （bootstrap.sh / bootstrap-server.sh 経由では DOTFILES_BACKUP_DONE=1 で二重実行を避ける）
if [[ "${DOTFILES_BACKUP_DONE:-0}" != "1" ]]; then
  bash "$SCRIPT_DIR/01-backup.sh" "$PROFILE"
fi

# Nix が PATH にない場合は追加する（単独実行時の対応）
NIX_PROFILE="/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh"
# shellcheck disable=SC1090
[[ -f "$NIX_PROFILE" ]] && source "$NIX_PROFILE"

if ! command -v nix &>/dev/null; then
  echo "  ERROR: nix が見つかりません。先に 03-nix.sh を実行してください"
  exit 1
fi

# dotfiles リポジトリのルートを特定する
DOTFILES_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"

# home-manager は自分が所有していないファイルを上書きしないため、事前に削除する
# （バックアップは 01-backup.sh で済んでいる前提）
if [[ "${#targets[@]}" -gt 0 ]]; then
  for f in "${targets[@]}"; do
    if [[ -f "$f" ]] && [[ ! -L "$f" ]]; then
      rm -f "$f"
      echo "  Removed: $f"
    fi
  done
fi

nix run home-manager/master -- switch \
  -b "backup-$(date +%Y%m%d-%H%M%S)" \
  --flake "${DOTFILES_DIR}#${PROFILE}" \
  --extra-experimental-features "nix-command flakes"

echo "  home-manager switch (${PROFILE}) complete."
