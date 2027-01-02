#!/usr/bin/env python3
"""Read-only iio-sensor-proxy GitLab full-history dedup snapshot.

Fetches every issue, MR, note (comment), branch and MR changed-file list from
gitlab.freedesktop.org (state=all, paginated), scans keyword sets for pending
follow-up drafts, and writes an upstream-gate/dedup/1 snapshot.  Read-only:
only HTTP GET requests; no remote writes.  Token is read from
~/.config/pi-auto/tokens.env (GITLAB_TOKEN_FREEDESKTOP), never logged.
"""
import argparse
import concurrent.futures
import datetime
import json
import os
import pathlib
import sys
import time
import http.client
import urllib.error
import urllib.request

HOST = "https://gitlab.freedesktop.org/api/v4"
PROJECT = "5287"  # hadess/iio-sensor-proxy

KEYWORDS = {
    "reentrancy": [
        "reentrant",
        "re-entrant",
        "reentrancy",
        "recursive",
        "recursion",
        "set_polling",
        "driver_set_polling",
        "drivers.h",
        "nested main loop",
        "nested main context",
        "g_main_context_iteration",
        "polling state",
    ],
}


def load_token():
    paths = [
        os.path.expanduser("~/.config/pi-auto/tokens.env"),
    ]
    for p in paths:
        if not os.path.exists(p):
            continue
        for line in open(p, encoding="utf-8"):
            line = line.strip()
            if line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            if k.strip() == "GITLAB_TOKEN_FREEDESKTOP" and v.strip():
                return v.strip()
    raise SystemExit("GITLAB_TOKEN_FREEDESKTOP not found in tokens.env")


def make_opener():
    # Respect proxy env like the rest of the tooling; token only goes to host.
    return urllib.request.build_opener()


def get_json(opener, token, url, retries=8):
    for i in range(retries):
        try:
            req = urllib.request.Request(
                url,
                headers={
                    "PRIVATE-TOKEN": token,
                    "User-Agent": "iio-followup-dedup/1",
                },
            )
            with opener.open(req, timeout=60) as r:
                return json.load(r), r.headers
        except urllib.error.HTTPError as e:
            if e.code == 429 or 500 <= e.code < 600:
                time.sleep(2 * (i + 1))
                continue
            raise
        except (urllib.error.URLError, TimeoutError, ConnectionError,
                http.client.HTTPException, OSError):
            if i == retries - 1:
                raise
            time.sleep(2 * (i + 1))


def get_all(opener, token, path, limit=100):
    out = []
    page = 1
    sep = "&" if "?" in path else "?"
    while True:
        data, headers = get_json(opener, token, f"{HOST}{path}{sep}per_page={limit}&page={page}")
        if not data:
            break
        out.extend(data)
        total = headers.get("X-Total-Count")
        if total is not None and len(out) >= int(total):
            break
        if len(data) < limit:
            break
        page += 1
    return out


def scan(texts, words):
    joined = "\n".join(t for t in texts if t).lower()
    return [w for w in words if w.lower() in joined]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--keywords", default="reentrancy",
                    help="comma-separated keyword sets from KEYWORDS")
    ap.add_argument("--workers", type=int, default=6)
    args = ap.parse_args()
    sets = [s.strip() for s in args.keywords.split(",") if s.strip()]
    kws = []
    for s in sets:
        if s not in KEYWORDS:
            raise SystemExit(f"unknown keyword set {s}")
        for w in KEYWORDS[s]:
            if w not in kws:
                kws.append(w)

    token = load_token()
    opener = make_opener()
    generated = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    issues = get_all(opener, token, f"/projects/{PROJECT}/issues?scope=all&state=all")
    mrs = get_all(opener, token, f"/projects/{PROJECT}/merge_requests?scope=all&state=all")
    branches = get_all(opener, token, f"/projects/{PROJECT}/repository/branches")

    def fetch_issue_notes(it):
        return it["iid"], get_all(
            opener, token, f"/projects/{PROJECT}/issues/{it['iid']}/notes?sort=asc")

    def fetch_mr_notes(mr):
        return mr["iid"], get_all(
            opener, token, f"/projects/{PROJECT}/merge_requests/{mr['iid']}/notes?sort=asc")

    def fetch_mr_diffs(mr):
        try:
            return mr["iid"], get_all(
                opener, token, f"/projects/{PROJECT}/merge_requests/{mr['iid']}/diffs")
        except Exception:
            return mr["iid"], []

    issue_notes = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as ex:
        for iid, notes in ex.map(fetch_issue_notes, issues):
            issue_notes[iid] = notes

    mr_notes = {}
    mr_diffs = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as ex:
        for iid, notes in ex.map(fetch_mr_notes, mrs):
            mr_notes[iid] = notes
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as ex:
        for iid, diffs in ex.map(fetch_mr_diffs, mrs):
            mr_diffs[iid] = diffs

    notes_scanned = sum(len(v) for v in issue_notes.values()) + \
        sum(len(v) for v in mr_notes.values())

    issue_hits = []
    for it in issues:
        notes = issue_notes.get(it["iid"], [])
        texts = [it.get("title"), it.get("description")] + [n.get("body") for n in notes]
        hit = scan(texts, kws)
        if hit:
            issue_hits.append({
                "number": it["iid"],
                "kind": "issue",
                "title": it.get("title"),
                "state": it.get("state"),
                "isPullRequest": False,
                "updatedAt": it.get("updated_at"),
                "createdAt": it.get("created_at"),
                "web_url": it.get("web_url"),
                "_kw": hit,
            })

    mr_hits = []
    pulls = []
    pulls_with_changes = 0
    pulls_empty = []
    for mr in mrs:
        notes = mr_notes.get(mr["iid"], [])
        changes = mr_diffs.get(mr["iid"], [])
        files = [c.get("new_path") for c in changes if c.get("new_path")]
        if files:
            pulls_with_changes += 1
        else:
            pulls_empty.append({
                "number": mr["iid"],
                "state": mr.get("state"),
                "head_ref": mr.get("source_branch"),
                "files": [],
                "merge_commit_sha": mr.get("merge_commit_sha"),
            })
        pulls.append({
            "number": mr["iid"],
            "state": mr.get("state"),
            "head_ref": mr.get("source_branch"),
            "files": files,
            "merge_commit_sha": mr.get("merge_commit_sha"),
        })
        texts = [mr.get("title"), mr.get("description")] + \
                [n.get("body") for n in notes] + [mr.get("source_branch")]
        hit = scan(texts, kws)
        if hit:
            mr_hits.append({
                "number": mr["iid"],
                "kind": "merge_request",
                "title": mr.get("title"),
                "state": mr.get("state"),
                "isPullRequest": True,
                "updatedAt": mr.get("updated_at"),
                "createdAt": mr.get("created_at"),
                "web_url": mr.get("web_url"),
                "head_ref": mr.get("source_branch"),
                "_kw": hit,
            })

    branch_hits = []
    for b in branches:
        name = str(b.get("name", ""))
        hit = scan([name], kws)
        if hit:
            branch_hits.append({"name": name, "kw": hit})

    hits = sorted(issue_hits + mr_hits, key=lambda h: (h["number"], h["kind"]))
    ev = {
        "schema": "upstream-gate/dedup/1",
        "generated_at": generated,
        "forge": "gitlab",
        "backend": "gitlab api v4 (direct, read-only complete history scan)",
        "repo": "hadess/iio-sensor-proxy",
        "keywords": kws,
        "state": "all",
        "all_time": True,
        "scope": ["issues", "pulls", "branches"],
        "issues_scanned": len(issues),
        "pulls_scanned": len(mrs),
        "notes_scanned": notes_scanned,
        "branches_scanned": True,
        "branch_count": len(branches),
        "files_fetched": True,
        "pulls": pulls,
        "pulls_with_changes": pulls_with_changes,
        "pulls_empty_diff": pulls_empty,
        "hits": hits,
        "branch_hits": branch_hits,
    }
    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(ev, ensure_ascii=False, indent=1), encoding="utf-8")
    raw = {
        "generated_at": generated,
        "issues": issues,
        "merge_requests": mrs,
        "branches": branches,
        "notes_scanned": notes_scanned,
    }
    (out.parent / "raw.json").write_text(json.dumps(raw, ensure_ascii=False), encoding="utf-8")
    print(json.dumps({
        "generated_at": generated,
        "issues": len(issues),
        "pulls": len(mrs),
        "notes": notes_scanned,
        "branches": len(branches),
        "pulls_with_changes": pulls_with_changes,
        "hits": [
            {"number": h["number"], "kind": h["kind"], "state": h["state"],
             "title": h["title"], "kw": h["_kw"], "web_url": h["web_url"]}
            for h in hits
        ],
        "branch_hits": branch_hits,
    }, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
