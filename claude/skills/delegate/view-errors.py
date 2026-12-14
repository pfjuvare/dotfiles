#!/usr/bin/env python3
"""view-errors.py <board dir> <kind:name>... — print "<name>\t<errors>" for each view WebEOC holds compile errors for.

kind = displayviews | inputviews. Takes WE_URL / WE_USER / WE_PASSWORD from the environment (test-push passes
the dev .env in, see weboard-env.sh), else reads them literally from <board dir>/.env (never shell-sourced),
and the board name from <board dir>/webeoc.board.json, then GETs each view from the boards/v2
API (its `viewErrors`). A view's errors are only re-recorded when that view is saved, so one saved before a
column it joins existed stays broken until it's pushed again. Exit 0 = checked, 2 = couldn't check.
"""
import http.cookiejar, json, os, sys, urllib.parse, urllib.request

def main():
    if len(sys.argv) < 3:
        return 0
    bdir, specs = sys.argv[1], sys.argv[2:]
    keys = ("WE_URL", "WE_USER", "WE_PASSWORD")
    env = {k: os.environ[k] for k in keys if os.environ.get(k)}
    if len(env) < len(keys):  # not passed in: the board dir's own .env
        env = {}
        with open(os.path.join(bdir, ".env")) as f:
            for line in f:
                line = line.strip()
                if line and not line.startswith("#") and "=" in line:
                    k, v = line.split("=", 1)
                    env[k.strip()] = v.strip().strip('"').strip("'")
    with open(os.path.join(bdir, "webeoc.board.json")) as f:
        board = json.load(f)["name"]
    base = env["WE_URL"].rstrip("/")
    op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))

    def req(method, url, body=None):
        r = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                   headers={"Content-Type": "application/json"})
        return json.loads(op.open(r, timeout=60).read() or b"null")

    req("POST", base + "/api/rest.svc/sessions", {"username": env["WE_USER"], "password": env["WE_PASSWORD"]})
    boards = req("GET", base + "/api/boards/v2/boards")
    boards = boards if isinstance(boards, list) else boards.get("boards", [])
    uid = next(b.get("boardUid") or b.get("uid") for b in boards if b.get("name") == board)
    for spec in specs:
        kind, name = spec.split(":", 1)
        errs = req("GET", f"{base}/api/boards/v2/boards/{uid}/{kind}/{urllib.parse.quote(name)}").get("viewErrors")
        if errs:
            print(f"{name}\t{json.dumps(errs)[:300]}")
    return 0

if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:  # network, auth, missing file: report, let the caller warn
        print(f"view-errors: couldn't check: {e}", file=sys.stderr)
        sys.exit(2)
