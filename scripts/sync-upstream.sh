#!/usr/bin/env bash
# 将上游仓库（GitHub）同步到当前仓库。
#
# 用法:
#   scripts/sync-upstream.sh [分支名]
#
# 环境变量:
#   UPSTREAM_URL  上游仓库地址，默认 https://github.com/Tencent/WeKnora.git
#   UPSTREAM_BRANCH 上游分支名，默认 main
#   TARGET_REMOTE 当前仓库远端名，默认 origin
#   FORCE         为 true 时对本地无法快进的分支执行强制推送
#
#   CI 推送凭据（可选，均提供时才注入）:
#   CNB_TOKEN       流水线临时令牌，以 cnb 用户身份推送
#   TARGET_URL      当前仓库地址，如 https://cnb.cool/<slug>.git
#
# 退出码:
#   0  已同步或已是最新
#   1  同步失败
set -euo pipefail

UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/Tencent/WeKnora.git}"
UPSTREAM_BRANCH="${UPSTREAM_BRANCH:-main}"
TARGET_REMOTE="${TARGET_REMOTE:-origin}"
TARGET_BRANCH="${1:-$UPSTREAM_BRANCH}"
FORCE="${FORCE:-false}"

log() { printf '[sync-upstream] %s\n' "$*"; }
die() { printf '[sync-upstream][ERROR] %s\n' "$*" >&2; exit 1; }

[ -d .git ] || die "当前目录不是 Git 仓库"

# 分支名白名单校验，避免把用户输入直接拼进 git 命令
case "$TARGET_BRANCH" in
  *[!A-Za-z0-9._/-]* | -*) die "非法分支名: $TARGET_BRANCH" ;;
esac
[ -z "$TARGET_BRANCH" ] && die "分支名不能为空"

# 流水线里通常是浅克隆，同步需要完整的提交历史
if [ "$(git rev-parse --is-shallow-repository 2>/dev/null)" = "true" ]; then
  log "检测到浅克隆，先补全历史"
  git fetch --unshallow "$TARGET_REMOTE" 2>/dev/null || git fetch "$TARGET_REMOTE" || true
fi

if ! git remote get-url upstream >/dev/null 2>&1; then
  log "添加 upstream 远端: $UPSTREAM_URL"
  git remote add upstream "$UPSTREAM_URL"
else
  git remote set-url upstream "$UPSTREAM_URL"
fi

# 显式注入推送凭据，不依赖运行环境里是否预置了 credential helper
if [ -n "${CNB_TOKEN:-}" ] && [ -n "${TARGET_URL:-}" ]; then
  log "为 $TARGET_REMOTE 注入推送凭据"
  CRED_HOST="$(printf '%s' "$TARGET_URL" | sed -E 's#^https?://##; s#/.*$##')"
  git remote set-url "$TARGET_REMOTE" "https://cnb:${CNB_TOKEN}@${CRED_HOST}/$(printf '%s' "$TARGET_URL" | sed -E 's#^https?://[^/]+/##')"
fi

log "拉取上游 $UPSTREAM_URL 的 $UPSTREAM_BRANCH ..."
git fetch --prune upstream "+refs/heads/*:refs/remotes/upstream/*"

if ! git rev-parse --verify --quiet "upstream/$UPSTREAM_BRANCH" >/dev/null; then
  die "上游不存在分支: $UPSTREAM_BRANCH"
fi

LOCAL_SHA="$(git rev-parse --verify --quiet "$TARGET_REMOTE/$TARGET_BRANCH" 2>/dev/null || echo '')"
UPSTREAM_SHA="$(git rev-parse "upstream/$UPSTREAM_BRANCH")"

log "上游 $UPSTREAM_BRANCH: ${UPSTREAM_SHA:0:9}"
if [ -n "$LOCAL_SHA" ]; then
  log "本地 $TARGET_REMOTE/$TARGET_BRANCH: ${LOCAL_SHA:0:9}"
fi

if [ -n "$LOCAL_SHA" ] && [ "$LOCAL_SHA" = "$UPSTREAM_SHA" ]; then
  log "已是最新，无需同步"
  exit 0
fi

if [ -n "$LOCAL_SHA" ] && git merge-base --is-ancestor "$LOCAL_SHA" "$UPSTREAM_SHA"; then
  log "可快进合并，直接推进到上游"
  git push "$TARGET_REMOTE" "refs/remotes/upstream/$UPSTREAM_BRANCH:refs/heads/$TARGET_BRANCH"
  log "完成: $TARGET_REMOTE/$TARGET_BRANCH -> ${UPSTREAM_SHA:0:9}"
  exit 0
fi

if [ -n "$LOCAL_SHA" ]; then
  log "本地存在上游没有的提交（本地领先或已分叉）"
  AHEAD="$(git rev-list --count "upstream/$UPSTREAM_BRANCH..$TARGET_REMOTE/$TARGET_BRANCH" || echo '?')"
  log "本地领先上游 $AHEAD 个提交"
fi

if [ "$FORCE" = "true" ]; then
  log "FORCE=true，强制对齐上游"
  git push --force-with-lease="$TARGET_BRANCH:$LOCAL_SHA" "$TARGET_REMOTE" \
    "refs/remotes/upstream/$UPSTREAM_BRANCH:refs/heads/$TARGET_BRANCH"
  log "完成: 已强制对齐到 ${UPSTREAM_SHA:0:9}"
  exit 0
fi

log "无法快进，跳过推送以避免覆盖本地提交。如确需覆盖，请设置 FORCE=true"
log "如需把本地改动并入上游，请手动执行: git merge upstream/$UPSTREAM_BRANCH 并解决冲突"
exit 1
