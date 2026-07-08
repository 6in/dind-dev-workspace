#!/usr/bin/env bash
# コンテナへ引き渡す認証情報をホスト側で取得する。
# Makefile から `. set_env.sh` で読み込まれる想定。

export GITHUB_TOKEN="$(gh auth token)"

# AWS 認証（PROFILE 指定時のみ。aws CLI 未インストールならスキップ）
if [ -n "${PROFILE}" ] && command -v aws >/dev/null 2>&1; then
  LOGIN_SESSION=$(aws configure get login_session --profile "${PROFILE}" 2>/dev/null || true)
  if [ -n "${LOGIN_SESSION}" ]; then
    PROFILE_CREDS=$(aws configure export-credentials --profile "${PROFILE}" --format env 2>/dev/null || true)
    if [ -z "${PROFILE_CREDS}" ]; then
      aws login --profile "${PROFILE}"
      PROFILE_CREDS=$(aws configure export-credentials --profile "${PROFILE}" --format env 2>/dev/null || true)
    fi
    if [ -n "${PROFILE_CREDS}" ]; then
      eval "${PROFILE_CREDS}"
    fi
  fi
fi

# リポジトリ別の GitHub PAT を 1Password から取得（op CLI がある場合のみ）
if [ -n "${REPO}" ] && command -v op >/dev/null 2>&1; then
  export GITHUB_PAT="$(op read "op://Me/github-pat-${REPO}/password" 2>/dev/null || true)"
fi

# PAT が取れなければ gh のトークンで代用
export GITHUB_PAT="${GITHUB_PAT:-${GITHUB_TOKEN}}"
