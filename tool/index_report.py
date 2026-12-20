"""Read-only crawl telemetry; no PDF bytes or user information."""
import collections
import json
import pathlib
import subprocess
import sys
import time
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parents[1]
INDEX = ROOT / "assets/education_search/index.json"
REPORT = ROOT / "assets/education_search/report.json"

def host(url):
    return urllib.parse.urlsplit(url).hostname or "Unknown"

def make_report(before, after, state, browser, previous, now, kind, configured):
    old = {r["url"]: r for r in before}
    new = {r["url"]: r for r in after}
    added = [r for url, r in new.items() if url not in old]
    removed = [r for url, r in old.items() if url not in new]
    def metadata(row):
        return {k: v for k, v in row.items() if k != "checkedAt"}
    updated = [r for url, r in new.items() if url in old and metadata(r) != metadata(old[url])]
    # Store one run of details separately so history stays count-only.
    changes = {}
    for key, rows in (("added", added), ("updated", updated), ("removed", removed)):
        changes[key] = []
        remaining = 384 * 1024
        for row in rows:
            item = {k: row[k] for k in ("url", "title", "publisher", "format") if k in row}
            if key == "updated":
                prior = metadata(old[row["url"]])
                current_row = metadata(row)
                item["diff"] = {k: [prior.get(k), current_row.get(k)]
                    for k in sorted(prior.keys() | current_row.keys())
                    if prior.get(k) != current_row.get(k) or (k in prior) != (k in current_row)}
            remaining -= len(json.dumps(item, ensure_ascii=False).encode("utf-8")) + 1
            if remaining < 0:
                break
            changes[key].append(item)
    counts = collections.Counter(host(r.get("sourceUrl") or r["url"]) for r in after)
    deltas = collections.Counter(host(r.get("sourceUrl") or r["url"]) for r in added)
    source_hosts = collections.defaultdict(list)
    for key, status in state.get("sources", {}).items():
        _, _, url = key.partition("|")
        if url:
            source_hosts[host(url)].append(status)
    blocks = state.get("hosts", {})
    hosts = []
    for name in sorted(set(counts) | set(source_hosts) | set(blocks) | {host(s["url"]) for s in configured}):
        records = source_hosts[name]
        block = blocks.get(name, {})
        hosts.append(dict(host=name, total=counts[name], added=deltas[name],
            checked=max((r.get("lastCrawled", 0) for r in records), default=0),
            nextCrawl=min((r.get("nextCrawl", 0) for r in records if r.get("nextCrawl")), default=0),
            failures=sum(1 for r in records if r.get("failureCount", 0) > 0),
            status=block.get("status") if block.get("until", 0) > now else None,
            blockedUntil=block.get("until", 0) if block.get("until", 0) > now else 0))
    current = dict(at=now, kind=kind, total=len(after), added=len(added),
        updated=len(updated), removed=len(removed))
    recent = {r["url"]: r for r in previous.get("recent", []) if r["url"] in new}
    for r in updated:
        if r["url"] in recent:
            recent[r["url"]] = dict(r, indexedAt=recent[r["url"]]["indexedAt"])
    for r in added:
        recent[r["url"]] = dict(r, indexedAt=now)
    recent = sorted(recent.values(), key=lambda r: (r.get("indexedAt", 0), r["url"]), reverse=True)
    return dict(version=1, latest=current, changes=changes,
        history=[current, *previous.get("history", [])][:30],
        formats=dict(collections.Counter(r["format"] for r in after)),
        hosts=hosts, recent=recent[:500], recentLimit=500,
        browser=[dict(url=url, lastAttempt=r.get("lastAttempt", 0), status=r.get("status", "unknown"))
            for url,r in browser.get("sources", {}).items()])

def load(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}

def main():
    before = json.loads(subprocess.check_output(
        ["git", "show", "HEAD:assets/education_search/index.json"], cwd=ROOT))
    after = load(INDEX)
    if not isinstance(after.get("resources"), list) or not after["resources"]:
        raise ValueError("Cannot publish report for invalid index")
    report = make_report(before["resources"], after["resources"],
        load(ROOT/"tool/education_crawl_state.json"), load(ROOT/"tool/browser_crawl_state.json"),
        load(REPORT), int(time.time()), sys.argv[1],
        load(ROOT/"tool/education_search_sources.json"))
    REPORT.write_text(json.dumps(report, ensure_ascii=False, separators=(",", ":"))+"\n", encoding="utf-8")
    print("Index report:", report["latest"], flush=True)

if __name__ == "__main__":
    main()
