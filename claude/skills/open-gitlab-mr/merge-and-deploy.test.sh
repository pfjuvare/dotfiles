#!/usr/bin/env bash
# merge-and-deploy.test.sh — the dev-only guard of merge-and-deploy.sh, against a throwaway repo with a fake
# gitlab-mr.sh (MR status / merge) and a fake weboard. Never touches GitLab or a platform.
# Run: bash merge-and-deploy.test.sh
set -euo pipefail

src="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

# the scripts as installed: skills/open-gitlab-mr/ next to skills/delegate/, gitlab-mr.sh faked
mkdir -p "$T/skills/open-gitlab-mr" "$T/skills/delegate" "$T/bin"
cp "$src/open-gitlab-mr/merge-and-deploy.sh" "$T/skills/open-gitlab-mr/"
cp "$src/delegate/weboard-env.sh" "$T/skills/delegate/"
cat >"$T/skills/open-gitlab-mr/gitlab-mr.sh" <<'EOF'
#!/usr/bin/env bash
case "$1" in
  status) echo "!$2 opened mergeable conflicts=false mr/s1→${FAKE_TARGET:?}" ;;
  merge) echo "merge $2" >>"$MERGE_LOG" ;;
  *) exit 1 ;;
esac
EOF
cat >"$T/bin/weboard" <<'EOF'
#!/usr/bin/env bash
echo "$* $WE_URL" >>"$PUSH_LOG"; echo "$2 successfully pushed"
EOF
chmod +x "$T/skills/open-gitlab-mr/"*.sh "$T/bin/weboard"
MD="$T/skills/open-gitlab-mr/merge-and-deploy.sh"
export PATH="$T/bin:$PATH" MERGE_LOG="$T/merges" PUSH_LOG="$T/pushes"

git init -q --bare "$T/origin.git"
repo="$T/repo"; mkdir -p "$repo/boards/b1/board-displays/View A"; cd "$repo"
git init -q -b dev; git config user.email t@t; git config user.name t
echo b1 >boards/b1/webeoc.board.json; echo v1 >"boards/b1/board-displays/View A/view.xhtml"
printf '.env\n.env.*\n' >.gitignore; echo 'WE_URL=dev-url' >.env; echo 'WE_URL=test-url' >.env.test
git add -A; git commit -qm base; git remote add origin "$T/origin.git"; git push -q origin dev
git checkout -q -b mr/s1; echo v2 >"boards/b1/board-displays/View A/view.xhtml"; mkdir -p lists; echo "{}" >lists/L.json
git add -A; git commit -qm s1; git push -q origin mr/s1
git checkout -q -b test dev; git push -q origin test
git checkout -q -b qa dev; git push -q origin qa

run() { : >"$MERGE_LOG"; : >"$PUSH_LOG"; git checkout -q "$1"; set +e; out=$(FAKE_TARGET=$1 "$MD" 7 "${@:2}" 2>&1); rc=$?; set -e; }

run test
check "MR into test: refused before merging, nothing pushed" \
  '[ $rc -ne 0 ] && grep -q "environment branch" <<<"$out" && [ ! -s "$MERGE_LOG" ] && [ ! -s "$PUSH_LOG" ]'
run test --dry-run
check "MR into test: refused in --dry-run too" '[ $rc -ne 0 ] && grep -q "environment branch" <<<"$out"'
for b in main prod; do
  git checkout -q -b "$b" dev; run "$b"
  check "MR into $b: refused before merging" '[ $rc -ne 0 ] && [ ! -s "$MERGE_LOG" ] && [ ! -s "$PUSH_LOG" ]'
done
echo 'WE_URL=qa-url' >.env.qa; run qa
check "MR into a branch with its own .env.<branch> (qa): refused" '[ $rc -ne 0 ] && grep -q "\.env\.qa" <<<"$out" && [ ! -s "$MERGE_LOG" ]'
rm .env.qa
run dev --dry-run
check "MR into dev: --dry-run goes ahead (would merge, lists the push)" \
  '[ $rc -eq 0 ] && grep -q "would merge !7" <<<"$out" && grep -q "push:   b1/View A" <<<"$out" && [ ! -s "$MERGE_LOG" ]'
check "MR into dev: a root lists/ change is listed to push separately" 'grep -q "push separately: lists/L.json" <<<"$out"'
echo 'WE_URL=TEST-url/' >.env; git checkout -q dev
git merge -q --no-ff mr/s1 -m "Merge branch 'mr/s1' into 'dev'

See merge request x!7"; git push -q origin dev; git reset -q --hard HEAD~1   # as GitLab merges: origin ahead
run dev
check "MR into dev, but the dev .env points at the test instance: refused before merging, nothing pushed" \
  '[ $rc -ne 0 ] && grep -q "same instance as .env.test" <<<"$out" && [ ! -s "$MERGE_LOG" ] && [ ! -s "$PUSH_LOG" ]'
# QFD layout: per-board .env files, no root .env, and a board with no .env at all (b2) doesn't block b1
rm .env; echo 'WE_URL=dev-url' >boards/b1/.env; mkdir -p boards/b2/board-displays; run dev
check "MR into dev: merged and pushed to dev with the board's dev .env (a board without one doesn't block it)" \
  '[ $rc -eq 0 ] && grep -q "merge 7" "$MERGE_LOG" && [ "$(cat "$PUSH_LOG")" = "push View A dev-url" ]'

echo; [ $fails -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
