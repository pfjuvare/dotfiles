#!/usr/bin/env bash
# test-push.test.sh — exercises test-push.sh against a throwaway repo with a fake `weboard` backed by a fake
# platform dir: push copies the asset there (and logs which version), pull copies the whole board back.
# Never touches a real platform. Run: bash test-push.test.sh
set -euo pipefail

TP="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test-push.sh"
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

# fake weboard: `push <asset>` logs "<asset>=<first line of its file>" and copies it to the platform;
# `pull` copies the platform's board into the current dir and logs "pull".
# Credentials as weboard >= 2.3 finds them: WE_* already in the environment win; otherwise a REGULAR .env
# in the cwd; a symlinked .env is ignored. Each call logs "<cmd> <WE_URL>" to $ENV_LOG.
mkdir -p "$T/bin" "$T/platform"
cat >"$T/bin/weboard" <<'EOF'
#!/usr/bin/env bash
plat="${FAKE_PLATFORM:?}/$(cat webeoc.board.json)"
if [ -z "${WE_URL:-}" ] && [ -f .env ] && [ ! -L .env ]; then WE_URL=$(sed -n 's/^WE_URL=//p' .env); fi
[ -n "${WE_URL:-}" ] || { echo "Missing key WE_URL in .env" >&2; exit 1; }
echo "$1 $WE_URL" >>"$ENV_LOG"
case "$1" in
  push)
    [ "${FAKE_FAIL:-}" = "$2" ] && { echo "Error sending request: TypeError: fetch failed" >&2; exit 1; }
    d=$(ls -d board-*/"$2" 2>/dev/null | head -1); f=$(ls -d "$d"/* | grep -v /config.json | head -1); [ -n "$f" ] || f="$d/config.json"
    # like the real CLI: a table push can't create a table; a view push creates the table it uses
    # (FAKE_VIEW_TABLE names it), with default settings
    case "$d" in board-tables/*) [ -d "$plat/$d" ] || { echo "'$2' does not exist." >&2; exit 1; } ;;
      *) [ -z "${FAKE_VIEW_TABLE:-}" ] || mkdir -p "$plat/board-tables/$FAKE_VIEW_TABLE" ;; esac
    echo "$2=$(head -1 "$f")" >>"$WEBOARD_LOG"
    mkdir -p "$plat/$(dirname "$d")"; rm -rf "${plat:?}/${d:?}"; cp -R "$d" "$plat/$(dirname "$d")/"
    echo "$2 successfully pushed" ;;
  pull) echo pull >>"$PULL_LOG"; cp -R "$plat"/. . ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$T/bin/weboard"
export PATH="$T/bin:$PATH" WEBOARD_LOG="$T/log" PULL_LOG="$T/pulls" FAKE_PLATFORM="$T/platform" ENV_LOG="$T/envs"
# another environment's credentials left in the shell (e.g. from a dotenv -e .env.test run) must never be used
export WE_URL=inherited-test WE_PASSWORD=inherited-pw
: >"$PULL_LOG"

git init -q --bare "$T/origin.git"
repo="$T/repo"; mkdir -p "$repo/boards/b1/board-displays/View A" "$repo/boards/b1/board-resources/Res"
cd "$repo"
git init -q -b dev
git config user.email t@t; git config user.name t
echo b1 >boards/b1/webeoc.board.json
echo '{"board":"b1"}' >boards/b1/board-config.json
echo dev-view >"boards/b1/board-displays/View A/view.xhtml"
printf 'dev-res\nline2\nline3\nline4\nline5\n' >"boards/b1/board-resources/Res/res.js"
mkdir -p "boards/b1/board-tables/ZTbl"; echo dev-tbl >"boards/b1/board-tables/ZTbl/config.json"
# agvic layout: the dev .env at the repo root, linked into the board dir by symlinks.sh
echo 'WE_URL=dev-root' >.env; ln -s ../../.env boards/b1/.env; echo '.env' >.gitignore
git add -A; git commit -qm base
git remote add origin "$T/origin.git"; git push -q origin dev
# the platform starts as dev, as `weboard pull` returns it: config with platform-only keys and filters
# sorted, code reformatted
mkdir -p "$T/platform/b1"; cp -R boards/b1/board-displays boards/b1/board-resources boards/b1/board-tables "$T/platform/b1/"
printf '{"name":"View A","viewFilters":[{"name":"B"},{"name":"A"}],"contentType":"x"}\n' >"boards/b1/board-displays/View A/config.json"
git add -A; git commit -qm "view config"; git push -q origin dev
printf '{\n  "globalid": "g-1",\n  "name": "View A",\n  "viewFilters": [{"name": "A"}, {"name": "B"}],\n  "contenttype": "x",\n  "thumbnail": {"icon": "t"}\n}\n' >"$T/platform/b1/board-displays/View A/config.json"
printf 'dev-res\nline2\nline3\nline4\nline5\n\n' >"$T/platform/b1/board-resources/Res/res.js"
git worktree add -q .claude/worktrees/s1 -b worktree-s1
( cd .claude/worktrees/s1
  echo stream-view >"boards/b1/board-displays/View A/view.xhtml"
  mkdir -p "boards/b1/board-displays/View B"; echo stream-new >"boards/b1/board-displays/View B/view.xhtml"
  echo stream-tbl >"boards/b1/board-tables/ZTbl/config.json"
  git add -A; git commit -qm change )
git worktree add -q .claude/worktrees/s2 -b worktree-s2
( cd .claude/worktrees/s2
  echo other >"boards/b1/board-displays/View A/view.xhtml"; git add -A; git commit -qm other )
last() { tail -n "$1" "$WEBOARD_LOG" | sort | tr '\n' ' '; }
pulls() { wc -l <"$PULL_LOG" | tr -d ' '; }

"$TP" push s1 >/dev/null
check "push: table first, then the stream build of both views" '[ "$(head -1 "$WEBOARD_LOG")" = "ZTbl=stream-tbl" ] && [ "$(last 2)" = "View A=stream-view View B=stream-new " ]'
check "push: the live board is pulled once to snapshot it" '[ "$(pulls)" = 1 ]'
check "push: the snapshot keeps the board's config files (board-config.json too)" '[ -f .git/test-snapshots/s1/boards/b1/board-config.json ] && [ -f .git/test-snapshots/s1/boards/b1/webeoc.board.json ]'
check "push: snapshot records the new view as not live before" 'grep -q "b1/View B	absent" .git/test-snapshots/s1/index && grep -q "b1/View A	live" .git/test-snapshots/s1/index'

: >"$WEBOARD_LOG"
"$TP" push s1 >/dev/null
check "re-push: the snapshot isn't taken again" '[ "$(grep -c "b1/View A" .git/test-snapshots/s1/index)" = 1 ]'

: >"$WEBOARD_LOG"
out=$("$TP" before s1 --dry-run)
check "before --dry-run pushes nothing" '[ ! -s "$WEBOARD_LOG" ]'
check "before --dry-run lists the new view as having no before version" 'grep -q "no before version.*View B" <<<"$out"'
check "before --dry-run says it puts back the live snapshot" 'grep -q "View A (live snapshot)" <<<"$out"'

"$TP" before s1 >/dev/null
check "before: the snapshot's table first, then View A (View B has no before)" '[ "$(cat "$WEBOARD_LOG" | tr "\n" " ")" = "ZTbl=dev-tbl View A=dev-view " ]'
check "before: claims kept" '[ "$(awk -F"\t" "\$2==\"s1\"" .git/test-slots.tsv | wc -l)" -eq 3 ]'
check "before: state recorded" '! awk -F"\t" "\$2==\"s1\" && \$5!=\"before\"{f=1} END{exit !f}" .git/test-slots.tsv'
check "status shows BEFORE" '"$TP" status | grep -q "s1 .*BEFORE"'
check "another stream still can't take a claimed asset" '! "$TP" push s2 >/dev/null 2>&1'

: >"$WEBOARD_LOG"
"$TP" after s1 >/dev/null
check "after: stream build back" '[ "$(last 2)" = "View A=stream-view View B=stream-new " ]'
check "after: state back to after" '"$TP" status | grep -q "s1 .*after"'

"$TP" clear "b1/View B" 2>/dev/null
check "clear keeps the state column" '[ "$(awk -F"\t" "{print NF}" .git/test-slots.tsv | sort -u)" = 5 ]'

: >"$WEBOARD_LOG"
"$TP" release s1 --restore >/dev/null
check "release --restore puts the snapshot back, table first" '[ "$(cat "$WEBOARD_LOG" | tr "\n" " ")" = "ZTbl=dev-tbl View A=dev-view " ]'
check "release drops the claims and the snapshot" '[ ! -s .git/test-slots.tsv ] && [ ! -d .git/test-snapshots/s1 ]'

check "before refuses a stream with no claims" '! "$TP" before s1 >/dev/null 2>&1'

# --- a colleague's work on the live platform that isn't on dev ---------------------------------------
git worktree add -q .claude/worktrees/s3 -b worktree-s3
( cd .claude/worktrees/s3
  printf 'dev-res\nline2\nline3\nline4\nstream-line5\n' >"boards/b1/board-resources/Res/res.js"
  git add -A; git commit -qm s3 )
printf 'colleague-line1\nline2\nline3\nline4\nline5\n' >"$T/platform/b1/board-resources/Res/res.js"
: >"$WEBOARD_LOG"
set +e; out=$("$TP" push s3 2>&1); rc=$?; set -e
check "conflict: push stops with exit 3 and pushes nothing" '[ $rc -eq 3 ] && [ ! -s "$WEBOARD_LOG" ]'
check "conflict: says which asset and that it isn't on dev" 'grep -q "b1/Res — live differs from dev: pushed by someone without committing" <<<"$out"'
check "conflict: offers the options" 'grep -q "test-push integrate s3" <<<"$out" && grep -q -- "--overwrite-live" <<<"$out"'
check "conflict: claims nothing" '! grep -q "	s3	" .git/test-slots.tsv'

"$TP" integrate s3 >/dev/null
check "integrate: 3-way merge keeps both the colleague's and the stream's change" \
  '[ "$(head -1 .claude/worktrees/s3/boards/b1/board-resources/Res/res.js)" = colleague-line1 ] && [ "$(tail -1 .claude/worktrees/s3/boards/b1/board-resources/Res/res.js)" = stream-line5 ]'
( cd .claude/worktrees/s3; git commit -qam "integrate live Res" )
: >"$WEBOARD_LOG"
"$TP" push s3 >/dev/null
check "after integrating, the push goes ahead with the merged build" '[ "$(cat "$WEBOARD_LOG")" = "Res=colleague-line1" ] && [ "$(tail -1 "$T/platform/b1/board-resources/Res/res.js")" = stream-line5 ]'
: >"$WEBOARD_LOG"
"$TP" before s3 >/dev/null
check "before puts the colleague's live version back, not dev's" '[ "$(cat "$WEBOARD_LOG")" = "Res=colleague-line1" ] && [ "$(tail -1 "$T/platform/b1/board-resources/Res/res.js")" = line5 ]'
"$TP" release s3 --restore >/dev/null
check "release --restore leaves the colleague's version live" '[ "$(head -1 "$T/platform/b1/board-resources/Res/res.js")" = colleague-line1 ] && [ "$(tail -1 "$T/platform/b1/board-resources/Res/res.js")" = line5 ]'

# --- live = origin/dev, but the local dev is behind ---------------------------------------------------
git clone -q -b dev "$T/origin.git" "$T/other"
( cd "$T/other"; git config user.email o@o; git config user.name o
  mkdir -p "boards/b1/board-displays/View A"; echo colleague-view >"boards/b1/board-displays/View A/view.xhtml"
  git commit -qam colleague; git push -q origin dev )
echo colleague-view >"$T/platform/b1/board-displays/View A/view.xhtml"
git worktree add -q .claude/worktrees/s4 -b worktree-s4
( cd .claude/worktrees/s4; echo s4-view >"boards/b1/board-displays/View A/view.xhtml"; git commit -qam s4 )
set +e; out=$("$TP" push s4 2>&1); rc=$?; set -e
check "behind: stops and says dev is behind origin" '[ $rc -eq 3 ] && grep -q "b1/View A — live = origin/dev, but your local dev is behind" <<<"$out"'
set +e; "$TP" push s4 >/dev/null 2>&1; rc=$?; set -e
check "a stopped push stays stopped on the next try (the conflict is remembered)" '[ $rc -eq 3 ]'
: >"$WEBOARD_LOG"
"$TP" push s4 --overwrite-live >/dev/null
check "--overwrite-live pushes the stream build anyway" '[ "$(cat "$WEBOARD_LOG")" = "View A=s4-view" ]'
: >"$WEBOARD_LOG"
"$TP" before s4 >/dev/null
check "before puts the colleague's live view back" '[ "$(cat "$WEBOARD_LOG")" = "View A=colleague-view" ]'
"$TP" release s4 >/dev/null
git worktree add -q .claude/worktrees/s5 -b worktree-s5
( cd .claude/worktrees/s5; echo s5-view >"boards/b1/board-displays/View A/view.xhtml"; git commit -qam s5 )
set +e; "$TP" push s5 >/dev/null 2>&1; rc=$?; set -e
check "behind, then dev pulled and merged: the push goes ahead" '[ $rc -eq 3 ] && git pull -q origin dev && ( cd .claude/worktrees/s5 && git merge -q -X ours dev -m m ) && "$TP" push s5 >/dev/null'

# --- someone pushes over a claimed asset while it's under test -----------------------------------------
"$TP" release s5 --restore >/dev/null
git worktree add -q .claude/worktrees/s6 -b worktree-s6
( cd .claude/worktrees/s6; echo s6-view >"boards/b1/board-displays/View A/view.xhtml"; git commit -qam s6 )
"$TP" push s6 >/dev/null
over() { echo "$1" >"$T/platform/b1/board-displays/View A/view.xhtml"; : >"$WEBOARD_LOG"; }
over colleague-2
set +e; out=$("$TP" before s6 2>&1); rc=$?; set -e
check "drift: before stops with exit 3 and pushes nothing" '[ $rc -eq 3 ] && [ ! -s "$WEBOARD_LOG" ] && [ "$(cat "$T/platform/b1/board-displays/View A/view.xhtml")" = colleague-2 ]'
check "drift: says which asset was pushed over and offers --overwrite-live" 'grep -q "b1/View A — live changed since test-push" <<<"$out" && grep -q -- "--overwrite-live" <<<"$out"'
check "drift: before keeps the after state" '"$TP" status | grep -q "s6 .*after"'
"$TP" before s6 --overwrite-live >/dev/null
check "drift: before --overwrite-live switches anyway" '[ "$(cat "$WEBOARD_LOG")" = "View A=colleague-view" ] && "$TP" status | grep -q "s6 .*BEFORE"'
: >"$WEBOARD_LOG"; "$TP" after s6 >/dev/null; "$TP" before s6 >/dev/null
check "no drift: after then before switch without --overwrite-live" '[ "$(cat "$WEBOARD_LOG" | tr "\n" " ")" = "View A=s6-view View A=colleague-view " ]'
over colleague-3
set +e; out=$("$TP" after s6 2>&1); rc=$?; set -e
check "drift: after (re-push) stops while the before version was pushed over" '[ $rc -eq 3 ] && [ ! -s "$WEBOARD_LOG" ] && grep -q "b1/View A — live changed" <<<"$out"'
"$TP" after s6 --overwrite-live >/dev/null
check "drift: after --overwrite-live pushes the build" '[ "$(cat "$WEBOARD_LOG")" = "View A=s6-view" ]'
over colleague-4
set +e; "$TP" release s6 --restore >/dev/null 2>&1; rc=$?; set -e
check "drift: release --restore stops and keeps the claims" '[ $rc -eq 3 ] && [ ! -s "$WEBOARD_LOG" ] && grep -q "	s6	" .git/test-slots.tsv'
"$TP" release s6 --restore --overwrite-live >/dev/null
check "drift: release --restore --overwrite-live restores and drops the claims" '[ "$(cat "$WEBOARD_LOG")" = "View A=colleague-view" ] && ! grep -q "	s6	" .git/test-slots.tsv'

# --- baseline: GitLab + live platform vs dev before a stream is created ----------------------------------
"$TP" release s6 >/dev/null 2>&1 || true
rm -rf "$T/platform/b1"; mkdir -p "$T/platform/b1"; git archive dev boards/b1 | tar -x -C "$T"/platform --strip-components=1 boards/b1
set +e; out=$("$TP" baseline 2>&1); rc=$?; set -e
check "baseline: live = dev → exit 0, no drift" '[ $rc -eq 0 ] && grep -q "live: b1 matches" <<<"$out"'
# a colleague's branch pushed live, plus a live-only asset on no branch, plus origin/dev ahead of local dev
git checkout -q -b colleague dev; echo colleague-branch >"boards/b1/board-displays/View A/view.xhtml"; git commit -qam colleague
git push -q origin colleague; git checkout -q dev; git branch -q -D colleague
echo colleague-branch >"$T/platform/b1/board-displays/View A/view.xhtml"
mkdir -p "$T/platform/b1/board-resources/Stray.js"; echo stray >"$T/platform/b1/board-resources/Stray.js/Stray.js"
git clone -q "$T/origin.git" "$T/other2"; ( cd "$T/other2" && git config user.email o@o && git config user.name o && git checkout -q dev && echo doc >README && git add README && git commit -qm doc && git push -q origin dev )
: >"$WEBOARD_LOG"; : >"$PULL_LOG"
set +e; out=$("$TP" baseline 2>&1); rc=$?; set -e
check "baseline: drift → exit 3" '[ $rc -eq 3 ]'
check "baseline: fast-forwards local dev to origin/dev" '[ "$(git rev-parse dev)" = "$(git rev-parse origin/dev)" ] && grep -q "fast-forwarded" <<<"$out"'
check "baseline: attributes the drifted view to the branch it matches" 'grep -q "b1/View A.*differs.*origin/colleague" <<<"$out"'
check "baseline: flags a live-only asset that is on no branch" 'grep -q "b1/Stray.js.*live only.*no GitLab branch" <<<"$out"'
check "baseline: pulls once and pushes nothing" '[ "$(wc -l <"$PULL_LOG")" -eq 1 ] && [ ! -s "$WEBOARD_LOG" ]'

# a stream adding a NEW table: the table push fails until a view push has created the table, so it is
# retried after the views (its settings, e.g. incidentIndependent, only land via the table push)
git worktree add -q .claude/worktrees/nt -b worktree-nt
( cd .claude/worktrees/nt
  mkdir -p "boards/b1/board-tables/NewTbl" "boards/b1/board-displays/View N"
  echo new-tbl >"boards/b1/board-tables/NewTbl/config.json"; echo new-view >"boards/b1/board-displays/View N/view.xhtml"
  git add -A; git commit -qm newtbl )
: >"$WEBOARD_LOG"
set +e; out=$(FAKE_VIEW_TABLE=NewTbl "$TP" push nt 2>&1); rc=$?; set -e
check "push: a new table is pushed after the view that creates it" '[ $rc -eq 0 ] && [ "$(cat "$WEBOARD_LOG" | tr "\n" " ")" = "View N=new-view NewTbl=new-tbl " ]'
check "push: a new table that still doesn't exist after the views fails the push" '( cd .claude/worktrees/nt && mkdir -p boards/b1/board-tables/Ghost && echo g >boards/b1/board-tables/Ghost/config.json && git add -A && git commit -qm ghost ) && ! FAKE_VIEW_TABLE=NewTbl "$TP" push nt >/dev/null 2>&1'
"$TP" release nt >/dev/null 2>&1 || true

# a stream adding a NEW view (Z New) and linking to it from an EXISTING view (View A): a viewlink resolves its
# target at upload, so the new view must be live before the view that links to it
git worktree add -q .claude/worktrees/nv -b worktree-nv dev
( cd .claude/worktrees/nv
  mkdir -p "boards/b1/board-displays/Z New"; echo z-new >"boards/b1/board-displays/Z New/view.xhtml"
  echo links-to-z >"boards/b1/board-displays/View A/view.xhtml"
  git add -A; git commit -qm newview )
: >"$WEBOARD_LOG"
"$TP" push nv --overwrite-live >/dev/null 2>&1 || true
check "push: a new view goes before the changed views that may link to it" '[ "$(cat "$WEBOARD_LOG" | tr "\n" " ")" = "Z New=z-new View A=links-to-z " ]'

# a view saved before a column it joins existed keeps a compile error until it is saved again: after
# the push, test-push asks the platform for view errors and re-pushes each broken view once
cat >"$T/bin/fake-view-errors" <<'EOF2'
#!/usr/bin/env bash
# args: <board dir> <kind:name>...; prints "<name><TAB><error>" for each view listed in $FAKE_BROKEN
[ -n "${WE_URL:-}" ] || { echo "no WE_URL" >&2; exit 1; }; echo "view-errors $WE_URL" >>"$ENV_LOG"
shift; for spec in "$@"; do n=${spec#*:}; grep -qxF "$n" "$FAKE_BROKEN" 2>/dev/null && printf '%s\tInvalid column name\n' "$n"; done; exit 0
EOF2
chmod +x "$T/bin/fake-view-errors"
git worktree add -q .claude/worktrees/ve -b worktree-ve dev
( cd .claude/worktrees/ve
  mkdir -p "boards/b1/board-displays/View E"; echo ve >"boards/b1/board-displays/View E/view.xhtml"
  git add -A; git commit -qm ve )
echo "View E" >"$T/broken"; : >"$WEBOARD_LOG"
set +e; out=$(TP_VIEW_ERRORS="$T/bin/fake-view-errors" FAKE_BROKEN="$T/broken" "$TP" push ve --overwrite-live 2>&1); rc=$?; set -e
check "push: a view the platform reports broken is re-pushed once, then the push fails if it still is" '[ "$(grep -c "^View E=" "$WEBOARD_LOG")" = 2 ] && [ $rc -ne 0 ] && grep -q "View E" <<<"$out"'
: >"$T/broken"; : >"$WEBOARD_LOG"
set +e; TP_VIEW_ERRORS="$T/bin/fake-view-errors" FAKE_BROKEN="$T/broken" "$TP" push ve --overwrite-live >/dev/null 2>&1; rc=$?; set -e
check "push: no view errors → each view pushed once, push succeeds" '[ $rc -eq 0 ] && [ "$(grep -c "^View E=" "$WEBOARD_LOG")" = 1 ]'
"$TP" release ve >/dev/null 2>&1 || true

# a re-push that fails partway (network): the assets pushed before the failure are live from the new build
# but not re-claimed. Re-running must not read them as "someone pushed over it".
git worktree add -q .claude/worktrees/pf -b worktree-pf dev
( cd .claude/worktrees/pf
  mkdir -p "boards/b1/board-displays/P1" "boards/b1/board-displays/P2"
  echo p1-v1 >"boards/b1/board-displays/P1/view.xhtml"; echo p2-v1 >"boards/b1/board-displays/P2/view.xhtml"
  git add -A; git commit -qm v1 )
"$TP" push pf >/dev/null 2>&1
( cd .claude/worktrees/pf
  echo p1-v2 >"boards/b1/board-displays/P1/view.xhtml"; echo p2-v2 >"boards/b1/board-displays/P2/view.xhtml"
  git commit -qam v2 )
FAKE_FAIL=P2 "$TP" push pf >/dev/null 2>&1 || true
: >"$WEBOARD_LOG"
set +e; out=$("$TP" push pf 2>&1); rc=$?; set -e
check "push: after a push failed partway, the re-run isn't blocked by its own already-pushed assets" '[ $rc -eq 0 ] && grep -q "^P2=p2-v2" "$WEBOARD_LOG"'
"$TP" release pf >/dev/null 2>&1 || true

# --- root lists/ (nsw-dpird, sacfs layout): listed to push separately, never pushed by weboard ---------------
git worktree add -q .claude/worktrees/s7 -b worktree-s7 dev
( cd .claude/worktrees/s7; mkdir -p lists; echo '{"name":"L"}' >lists/L.json
  mkdir -p "boards/b1/board-displays/View L"; echo s7-view >"boards/b1/board-displays/View L/view.xhtml"; git add -A; git commit -qm s7 )
out=$("$TP" push s7 --dry-run 2>&1)
check "root lists/: a changed list is listed to push separately, not pushed" 'grep -q "push separately: lists/L.json" <<<"$out" && ! grep -q "push: .*L.json" <<<"$out"'

# --- credentials: which .env each weboard call gets --------------------------------------------------------
check "creds: every push, pull and view-errors call used the dev .env behind the board's symlink, never the inherited WE_*" \
  '[ -s "$ENV_LOG" ] && grep -q "^view-errors dev-root$" "$ENV_LOG" && ! grep -qv " dev-root$" "$ENV_LOG"'
check "creds: no .env is linked into worktrees or snapshots" \
  '[ -z "$(find .claude/worktrees .git/test-snapshots -name .env 2>/dev/null)" ]'
base() { : >"$ENV_LOG"; set +e; out=$("$TP" baseline 2>&1); rc=$?; set -e; }
rm boards/b1/.env; base
check "creds: no board .env (nsw-dpird layout) → the repo-root .env" 'grep -q "^pull dev-root$" "$ENV_LOG"'
echo 'WE_URL=board-own' >boards/b1/.env; base
check "creds: a real board .env (QFD layout) wins over the root one" 'grep -q "^pull board-own$" "$ENV_LOG"'
echo 'WE_URL=Board-Own/' >.env.test; base
check "dev only: a dev .env pointing at the same instance as .env.test → refused, nothing pulled" \
  '[ $rc -ne 0 ] && [ ! -s "$ENV_LOG" ] && grep -q "same instance as .env.test" <<<"$out"'
echo 'WE_URL=test-url' >.env.test; base
check "dev only: different instances → goes ahead" 'grep -q "^pull board-own$" "$ENV_LOG"'
echo 'WE_URL=board-own' >.env.rehearsal; base
check "dev only: a non-test/prod env file on the dev instance (QFD .env.rehearsal) is not a clash" 'grep -q "^pull board-own$" "$ENV_LOG"'
rm .env.rehearsal
git checkout -q -b test; set +e; out=$("$TP" status 2>&1); rc=$?; set -e
check "dev only: refuses to run when the main checkout is on an environment branch (test)" \
  '[ $rc -ne 0 ] && grep -q "environment branch" <<<"$out"'
git checkout -q dev; git branch -q -D test; git checkout -q -b qa; echo 'WE_URL=qa-url' >.env.qa
set +e; out=$("$TP" status 2>&1); rc=$?; set -e
check "dev only: a branch with its own .env.<branch> counts as an environment branch" \
  '[ $rc -ne 0 ] && grep -q "has .*\.env\.qa" <<<"$out"'
git checkout -q dev; git branch -q -D qa; rm .env.qa .env.test
rm boards/b1/.env .env; base
check "creds: no dev .env anywhere → stops and says where it looked, nothing pulled" \
  '[ $rc -ne 0 ] && [ ! -s "$ENV_LOG" ] && grep -q "no dev .env" <<<"$out"'
# the parser matches dotenv (what weboard uses): quotes stripped, unquoted value ends at #, only WE_* exported
printf '%s\n' '# comment' 'export WE_USER=svc # trailing' "WE_PASSWORD='a\$b#c d'" 'WE_URL="https://h/x/"' 'OTHER=1' >"$T/parse.env"
got=$(bash -c '. "$1"; we_vars "$2" | tr "\0" "\n"' _ "$(dirname "$TP")/weboard-env.sh" "$T/parse.env")
check "creds: .env parsing matches dotenv" '[ "$got" = "$(printf "WE_USER=svc\nWE_PASSWORD=a\$b#c d\nWE_URL=https://h/x/")" ]'

echo; [ $fails -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
