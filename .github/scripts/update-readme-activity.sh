#!/usr/bin/env bash
set -euo pipefail

if [[ ! -f README.md || ! -d .git ]]; then
  echo "README 或 Git checkout 不存在，跳过项目 README 更新时间。"
  exit 0
fi

source_branch="${GITHUB_REF_NAME:-main}"
git config user.name "github-actions[bot]"
git config user.email "github-actions[bot]@users.noreply.github.com"
git fetch origin "$source_branch"
git rebase FETCH_HEAD

run_at="$(date -u '+%Y-%m-%d %H:%M:%S UTC') (run #${GITHUB_RUN_NUMBER:-local})"

python3 - "$run_at" <<'PY'
from pathlib import Path
import sys

path = Path("README.md")
start = "<!-- workflow-run-time -->"
end = "<!-- /workflow-run-time -->"
content = path.read_text(encoding="utf-8")
if start not in content or end not in content:
    raise SystemExit("README.md 缺少 Workflow 时间标记，未更新。")

begin = content.index(start) + len(start)
finish = content.index(end, begin)
updated = content[:begin] + sys.argv[1] + content[finish:]
path.write_text(updated, encoding="utf-8")
PY

git add README.md

if git diff --cached --quiet; then
  echo "README 更新时间没有变化。"
  exit 0
fi

git commit -m "docs: record Actions run #${GITHUB_RUN_NUMBER:-local}"
for attempt in 1 2 3; do
  if git push origin "HEAD:${source_branch}"; then
    exit 0
  fi
  if [[ "$attempt" -eq 3 ]]; then
    echo "推送本项目 README 连续失败 3 次。" >&2
    exit 1
  fi
  sleep 5
  git fetch origin "$source_branch"
  git rebase FETCH_HEAD
done
