"""Scheduled browser indexer; weekly SBTE and monthly Classroom, additive only."""
import datetime as dt
import json
import pathlib
import sys
import time
import urllib.parse as u
import os
from browser_crawl_engine import PublicBrowser, StopCrawl, WEEK
from crawl_education_search import INDEX, STATE, MAX_ITEMS, MAX_INDEX
import crawl_policy as policy
import sbte_browser_adapter as sbte
import classroom_browser_adapter as classroom

ROOT=pathlib.Path(__file__).resolve().parents[1]
BROWSER_STATE=ROOT/"tool/browser_crawl_state.json"
SOURCES=[
    {"url":"https://sbte.bihar.gov.in/question-answer-key","publisher":"SBTE Bihar","adapter":"sbte"},
    {"url":"https://classroom.abhishekinfo.com/#subject","publisher":"AbhishekInfo Classroom","adapter":"classroom"},
]

def read_browser_state(path):
    try:
        data=json.loads(path.read_text(encoding="utf-8"))
        if data.get("version")==1 and isinstance(data.get("sources"),dict):
            return data
    except (OSError,ValueError,AttributeError):
        pass
    return {"version":1,"sources":{}}

def cadence_due(source, last, now):
    if source["adapter"] == "classroom":
        # Calendar-month cadence, including February; no weekly recrawl.
        return not last or dt.datetime.fromtimestamp(last, dt.timezone.utc).strftime("%Y-%m") != dt.datetime.fromtimestamp(now, dt.timezone.utc).strftime("%Y-%m")
    return now - last >= WEEK - 3600

def due_sources(state, shared, now, selection="all"):
    return [source for source in SOURCES
            if selection in ("all", source["adapter"])
            and cadence_due(source, state["sources"].get(source["url"], {}).get("lastAttempt", 0), now)
            and policy.blocked_until(shared, u.urlsplit(source["url"]).hostname) <= now]

def preflight():
    due = due_sources(read_browser_state(BROWSER_STATE), policy.read_state(STATE), time.time(), os.environ.get("BROWSER_SOURCE", "all"))
    print("Due browser sources:", len(due))
    output = os.environ.get("GITHUB_OUTPUT")
    if output:
        with open(output, "a", encoding="utf-8") as stream:
            stream.write("due=" + ("true" if due else "false") + "\n")

def atomic_write(path,content):
    tmp=path.with_suffix(path.suffix+".tmp")
    tmp.write_text(content,encoding="utf-8")
    os.replace(tmp,path)

def merge_index(data, additions, max_items=MAX_ITEMS, max_bytes=MAX_INDEX):
    if data.get("version")!=1 or not isinstance(data.get("resources"),list) or not data["resources"]:
        raise ValueError("Existing index invalid; refusing replacement")
    rows=list(data["resources"])
    known={row["url"] for row in rows}
    def encode(items):
        return json.dumps({**data,"resources":items},ensure_ascii=False,separators=(",",":"))+"\n"
    inserted=0
    for url,row in additions.items():
        if url in known or len(rows)>=max_items:
            continue
        candidate=rows+[row]
        if len(encode(candidate).encode("utf-8"))>max_bytes:
            break
        rows.append(row)
        known.add(url)
        inserted+=1
    return encode(rows),inserted

def main():
    state=read_browser_state(BROWSER_STATE)
    shared=policy.read_state(STATE)
    now=time.time()
    due=due_sources(state, shared, now, os.environ.get("BROWSER_SOURCE", "all"))
    if not due:
        print('No browser sources due; skipping Chromium startup')
        return
    from playwright.sync_api import sync_playwright, Error
    data=json.loads(INDEX.read_text(encoding="utf-8"))
    # Validate before doing any network work.
    merge_index(data,{})
    known={r["url"] for r in data["resources"]}
    original_hosts=json.dumps(shared["hosts"],sort_keys=True)
    additions={}
    with sync_playwright() as p:
        browser=p.chromium.launch(headless=True)
        try:
            for source in due:
                record=state["sources"].setdefault(source["url"],{"lastAttempt":0,"combinations":{}})
                if policy.blocked_until(shared,u.urlsplit(source["url"]).hostname)>now:
                    print("Host in cooldown:",source["publisher"])
                    continue
                record["lastAttempt"]=now
                session=None
                found={}
                try:
                    session=PublicBrowser(browser,source,shared,time.monotonic()+180)
                    if source["adapter"]=="sbte":
                        count=sbte.run(session,source,record["combinations"],record.setdefault("attempts",{}),known,found)
                    else:
                        count=classroom.run(session,source,known,found)
                    record["status"]="completed"
                    print(source["publisher"],"pages/combinations:",count,"verified new PDFs:",len(found))
                except (StopCrawl,Error,OSError) as exc:
                    record["status"]="stopped"
                    print(source["publisher"],"stopped:",str(exc)[:300])
                finally:
                    if session:
                        session.close()
                # Only individually validated PDFs are eligible, even if later work stops.
                additions.update(found)
                record["combinations"]=dict(sorted(record["combinations"].items(),key=lambda item:item[1],reverse=True)[:1000])
                record["attempts"]=dict(sorted(record.get("attempts",{}).items(),key=lambda item:item[1],reverse=True)[:1000])
        finally:
            browser.close()
    encoded,count=merge_index(data,additions)
    if count:
        atomic_write(INDEX,encoded)
    # Share host cooldowns with the existing crawler without rewriting its page state.
    if json.dumps(shared["hosts"],sort_keys=True)!=original_hosts:
        atomic_write(STATE,json.dumps(shared,separators=(",",":"),sort_keys=True)+"\n")
    atomic_write(BROWSER_STATE,json.dumps(state,separators=(",",":"),sort_keys=True)+"\n")
    print("Added",count,"PDFs; all prior index entries preserved")

if __name__=="__main__":
    preflight() if "--check-due" in sys.argv else main()
