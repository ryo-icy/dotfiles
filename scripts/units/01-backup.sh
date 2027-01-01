#!/usr/bin/env bash
# 既存の dotfile を home-manager switch 前にバックアップする
# 使い方: bash scripts/units/01-backup.sh [ryosh|server]
# 単独実行可能

set -euo pipefail

PROFILE="${1:-ryosh}"

case "$PROFILE" in
  ryosh)
    targets=(
      ~/.zshrc
      ~/.gitconfig
      ~/.config/git/config
      ~/.config/starship.toml
      ~/.config/nvim/init.lua
      ~/.ssh/config
      ~/.claude/settings.json
      ~/.claude/statusline-command.sh
      ~/.gemini/config/hooks.json
    )
    ;;
  server)
    targets=(
      ~/.config/git/config
      ~/.claude/settings.json
      ~/.claude/statusline-command.sh
      ~/.gemini/config/hooks.json
    )
    ;;
  *)
    echo "  ERROR: 未対応のプロファイルです: ${PROFILE}（指定可能: ryosh, server）" >&2
    exit 1
    ;;
esac

BACKUP_DIR="$HOME/.dotfiles-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP_DIR"

backed_up=0
for f in "${targets[@]}"; do
  if [[ -L "$f" ]]; then
    link_target="$(readlink "$f" || true)"
    # home-manager 管理済みのリンクは退避対象外
    if [[ "$link_target" == /nix/store/*-home-manager-files/* ]]; then
      continue
    fi
    # 他ツール由来のシンボリックリンクは警告しつつリンク自体を退避する
    # （-b オプションはシンボリックリンクを退避しないため、衝突時は手動でリンクを外す必要がある）
    rel="${f#"$HOME"/}"
    mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
    cp -P "$f" "$BACKUP_DIR/$rel"
    echo "  WARNING: home-manager 以外のシンボリックリンクを退避しました: $f -> $link_target（switch が衝突エラーで止まる場合は手動でリンクを外してください）" >&2
    backed_up=$((backed_up + 1))
  elif [[ -f "$f" ]]; then
    rel="${f#"$HOME"/}"
    mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
    cp "$f" "$BACKUP_DIR/$rel"
    echo "  Backed up: $f"
    backed_up=$((backed_up + 1))
  fi
done

if [[ "$backed_up" -eq 0 ]]; then
  echo "  バックアップ対象なし（既に home-manager 管理済みか、ファイルが存在しない）"
  rmdir "$BACKUP_DIR"
else
  echo "  Backup location: $BACKUP_DIR"
fi
