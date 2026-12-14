# weboard-env.sh — sourced by test-push.sh and ../open-gitlab-mr/merge-and-deploy.sh.
#
# Runs weboard with the DEV credentials passed in as environment variables, read from one named file,
# instead of relying on a .env in the board dir. weboard >= 2.3.0 refuses to read a .env through a
# symlink (TD-11992), so the board-dir links made by symlinks.sh no longer work; variables already in
# the environment take precedence over any .env weboard finds itself (verified on 2.3.1).
#
# The dev file, in the MAIN checkout (worktrees and snapshot dirs never get a copy or a link):
#   1. boards/<dir>/.env — a real per-board file (QFD) or a link to the root one (agvic, old layout)
#   2. .env at the repo root (nsw-dpird: no board-dir file at all)
# WE_* inherited from the shell (e.g. Test credentials from a `dotenv -e .env.test` run) are dropped
# first, so only the dev file is ever used.

# we_vars <file> → the file's WE_* assignments, NUL-separated, parsed like dotenv (which weboard uses):
# optional `export`, quotes stripped, an unquoted value ends at `#`, no variable expansion.
we_vars() {
  python3 - "$1" <<'PY'
import re, sys
line_re = re.compile(r"""^\s*(?:export\s+)?([\w.-]+)(?:\s*=\s*?|:\s+?)(\s*'(?:\\'|[^'])*'|\s*"(?:\\"|[^"])*"|\s*`(?:\\`|[^`])*`|[^#\r\n]+)?\s*(?:#.*)?$""", re.M)
src = open(sys.argv[1], encoding="utf-8").read().replace("\r\n", "\n").replace("\r", "\n")
for m in line_re.finditer(src):
    key, val = m.group(1), (m.group(2) or "").strip()
    if not key.startswith("WE_"):
        continue
    if len(val) > 1 and val[0] == val[-1] and val[0] in "'\"`":
        q, val = val[0], val[1:-1]
        if q == '"':
            val = val.replace("\\n", "\n").replace("\\r", "\r")
    sys.stdout.write(f"{key}={val}\0")
PY
}

# we_env_file <main> <board dir name> → the dev .env for that board (see above), or fail
we_env_file() {
  local f="$1/boards/$2/.env"
  if [ -e "$f" ]; then readlink -f "$f"; return 0; fi
  [ -f "$1/.env" ] && { printf '%s\n' "$1/.env"; return 0; }
  echo "no dev .env for $2: looked for $1/boards/$2/.env and $1/.env" >&2
  return 1
}

# These scripts only ever deploy the DEV branch to the DEV instance.
# we_env_branch <main> <branch> → fail (with a message) when <branch> is an environment branch other than
# dev: one with its own .env.<branch> at the repo root, or a common environment name.
WE_ENV_BRANCHES="main master prod production test uat train training demo rehearsal staging preprod"
we_env_branch() {
  local b=$2 n
  case "$b" in dev|develop) return 0 ;; esac
  for n in $WE_ENV_BRANCHES; do
    [ "$b" = "$n" ] && { echo "'$b' is an environment branch: only the dev branch is deployed, and only to dev" >&2; return 1; }
  done
  [ ! -f "$1/.env.$b" ] || { echo "'$b' is an environment branch (it has $1/.env.$b): only the dev branch is deployed, and only to dev" >&2; return 1; }
}

# we_url <file> → its WE_URL, normalised (lower case, no trailing slash) for comparison
we_url() { we_vars "$1" | tr '\0' '\n' | sed -n 's/^WE_URL=//p' | tail -1 | tr 'A-Z' 'a-z' | sed 's:/*$::'; }

# we_not_other_env <main> <dev file> → fail when the dev file points at the same instance as a NON-dev
# environment's file at the repo root. Only these names count: other files may share the dev instance on
# purpose (QFD's .env.rehearsal points at qfd-dev).
WE_NON_DEV_ENVS="test uat train training demo staging preprod prod production"
we_not_other_env() {
  local u o ou n
  u=$(we_url "$2"); [ -n "$u" ] || { echo "$2 has no WE_URL" >&2; return 1; }
  for n in $WE_NON_DEV_ENVS; do
    o="$1/.env.$n"
    [ -f "$o" ] && [ "$(readlink -f "$o")" != "$(readlink -f "$2")" ] || continue
    ou=$(we_url "$o")
    [ "$ou" != "$u" ] || { echo "the dev .env ($2) points at the same instance as ${o##*/} ($u): refusing to push" >&2; return 1; }
  done
}

# we_dev <main> <board dir name> <run dir> <command...> → run <command> in <run dir> with dev creds only
we_dev() {
  local main=$1 board=$2 run=$3 f; shift 3
  f=$(we_env_file "$main" "$board") || return 1
  we_not_other_env "$main" "$f" || return 1
  (
    for v in $(compgen -e | grep '^WE_' || true); do unset "$v"; done
    unset INIT_CWD
    while IFS= read -r -d '' kv; do export "${kv?}"; done < <(we_vars "$f")
    cd "$run" && "$@"
  )
}
# weboard_dev <main> <board dir name> <run dir> <weboard args...> → weboard in <run dir>, dev creds only
weboard_dev() { local m=$1 b=$2 r=$3; shift 3; we_dev "$m" "$b" "$r" weboard "$@"; }
