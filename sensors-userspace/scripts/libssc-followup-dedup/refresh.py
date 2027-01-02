#!/usr/bin/env python3
"""Read-only libssc upstream dedup snapshot refresh (Codeberg/Forgejo API).

Fetches all issues, PRs, comments and branches (state=all, paginated) and
scans the C (duplicate close/report_id) and D (sync-wait busy spin) keyword
sets from drafts/libssc-followup-plan-20261229/dedup-and-gate-plan.md.
No writes to the remote; no token needed for public read."""
import argparse
import datetime
import json
import pathlib
import sys
import time
import urllib.error
import urllib.request

KEYWORDS = {
    "C": [
        "has no handler with id",
        "g_clear_signal_handler",
        "report_id",
        "second close",
        "double close",
        "close retry",
        "stale handler",
        "fatal-criticals",
    ],
    "D": [
        "busy",
        "busy-spin",
        "busy loop",
        "g_main_context_iteration",
        "ssc_common_wait_sync_context",
        "sync wait",
        "100% cpu",
        "ppoll",
        "spin",
    ],
}


def fetch_json(opener, url, retries=4):
    for i in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "libssc-dedup-refresh/1"})
            with opener.open(req, timeout=30) as r:
                return json.load(r), r.headers
        except (urllib.error.URLError, TimeoutError) as e:
            if i == retries - 1:
                raise
            time.sleep(2 * (i + 1))


def fetch_all(opener, base, path, limit=50):
    out = []
    page = 1
    while True:
        sep = "&" if "?" in path else "?"
        data, headers = fetch_json(opener, f"{base}{path}{sep}limit={limit}&page={page}")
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


def match_keywords(text, words):
    low = text.lower()
    return [w for w in words if w.lower() in low]


def item_record(kind, x):
    body = x.get("body") or ""
    title = x.get("title") or ""
    return {
        "kind": kind,
        "number": x.get("number"),
        "title": title,
        "state": x.get("state"),
        "created_at": x.get("created_at"),
        "updated_at": x.get("updated_at"),
        "url": x.get("html_url") or x.get("url"),
        "body": body,
        "matched": {
            group: match_keywords(title + "\n" + body, words)
            for group, words in KEYWORDS.items()
        },
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default="DylanVanAssche/libssc")
    ap.add_argument("--out", required=True, help="output directory for raw.json + dedup.json")
    args = ap.parse_args()
    outdir = pathlib.Path(args.out)
    outdir.mkdir(parents=True, exist_ok=True)
    base = f"https://codeberg.org/api/v1/repos/{args.repo}"
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))

    commits, _ = fetch_json(opener, f"{base}/commits?limit=1&sha=main")
    head = commits[0]["sha"] if commits else None
    branches = fetch_all(opener, base, "/branches")
    raw_issues = fetch_all(opener, base, "/issues?state=all")
    raw_pulls = fetch_all(opener, base, "/pulls?state=all")
    raw_comments = fetch_all(opener, base, "/issues/comments")

    # Forgejo's /issues endpoint also returns PRs; keep them out of issues.
    issues = [x for x in raw_issues if not x.get("pull_request")]
    pull_numbers = {x["number"] for x in raw_pulls}
    issues = [x for x in issues if x["number"] not in pull_numbers]

    records = [item_record("issue", x) for x in issues]
    records += [item_record("pull", x) for x in raw_pulls]

    comment_hits = {g: [] for g in KEYWORDS}
    for c in raw_comments:
        body = c.get("body") or ""
        matched = {g: match_keywords(body, words) for g, words in KEYWORDS.items()}
        if not any(matched.values()):
            continue
        parent_url = c.get("pull_request_url") or c.get("issue_url") or ""
        try:
            parent_number = int(parent_url.rstrip("/").split("/")[-1])
        except ValueError:
            parent_number = None
        for g, words in matched.items():
            if words:
                comment_hits[g].append({
                    "comment_id": c.get("id"),
                    "parent_number": parent_number,
                    "parent_url": parent_url,
                    "created_at": c.get("created_at"),
                    "html_url": c.get("html_url"),
                    "matched": words,
                    "body_excerpt": body[:300],
                })

    hits = {g: [] for g in KEYWORDS}
    for r in records:
        for g in KEYWORDS:
            if r["matched"][g]:
                hits[g].append({
                    "kind": r["kind"],
                    "number": r["number"],
                    "title": r["title"],
                    "state": r["state"],
                    "created_at": r["created_at"],
                    "updated_at": r["updated_at"],
                    "url": r["url"],
                    "matched": r["matched"][g],
                })
    for g in KEYWORDS:
        hits[g].sort(key=lambda h: h["number"] or 0, reverse=True)

    branch_names = [b["name"] for b in branches]
    branch_hits = {
        g: [n for n in branch_names if match_keywords(n, words)]
        for g, words in KEYWORDS.items()
    }
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    summary = {
        "schema": "libssc-dedup/2",
        "generated_at": now,
        "repo": args.repo,
        "head": head,
        "scope": {
            "issues_total": len(raw_issues),
            "issues_only": len(issues),
            "pulls_total": len(raw_pulls),
            "comments_total": len(raw_comments),
            "branches": [{"name": b["name"], "sha": b["commit"]["id"]} for b in branches],
            "state": "all",
        },
        "keywords": KEYWORDS,
        "hits": hits,
        "comment_hits": comment_hits,
        "branch_hits": branch_hits,
        "method": ("live Codeberg/Forgejo API, no proxy; paginated limit=50 state=all; "
                   "title+body scan for issues and pulls, body scan for all issue/PR comments, "
                   "branch name scan; case-insensitive substring"),
    }
    raw = {
        "generated_at": now,
        "head": head,
        "issues_raw": raw_issues,
        "issues": issues,
        "pulls": raw_pulls,
        "comments": raw_comments,
        "branches": branches,
    }
    (outdir / "dedup.json").write_text(json.dumps(summary, ensure_ascii=False, indent=1) + "\n")
    (outdir / "raw.json").write_text(json.dumps(raw, ensure_ascii=False, indent=1) + "\n")

    print(f"generated_at={now} head={head}")
    print(f"issues_raw={len(raw_issues)} issues_only={len(issues)} pulls={len(raw_pulls)} "
          f"comments={len(raw_comments)} branches={branch_names}")
    for g in KEYWORDS:
        nums = [h["number"] for h in hits[g]]
        print(f"{g} item_hits({len(hits[g])})={nums} comment_hits={len(comment_hits[g])} "
              f"branch_hits={branch_hits[g]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
