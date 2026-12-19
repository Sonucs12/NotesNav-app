"""SBTE public archive adapter. Unknown controls/metadata fail closed."""
import datetime as dt
import re
import time
import urllib.parse as u
from browser_crawl_engine import StopCrawl, WEEK

FIELDS = ("year", "branch", "semester")
MAX_COMBINATIONS = 6

def clean(value):
    return " ".join(str(value or "").split())[:300]

def field_kind(label):
    label = clean(label).lower()
    matches = []
    if re.search(r"\b(?:exam(?:ination)?\s*year|academic\s*year|session|year)\b",label):
        matches.append("year")
    if re.search(r"\b(?:branch|programme|program|discipline|course)\b",label):
        matches.append("branch")
    if re.search(r"\b(?:semester|sem)\b",label):
        matches.append("semester")
    return matches[0] if len(matches)==1 else None

def year_of(value):
    years = set(re.findall(r"\b20\d{2}\b",str(value)))
    return next(iter(years)) if len(years)==1 else None

def semester_of(value):
    match = re.fullmatch(r"\s*(?:semester\s*|sem\s*)?([1-6])(?:st|nd|rd|th)?(?:\s*(?:semester|sem))?\s*",str(value),re.I)
    return match[1] if match else None

def branch_of(value):
    name = clean(value).lower()
    if re.search(r"\b(?:computer science|computer engineering|cse|computer science & engineering)\b",name):
        return "cse aiml" if re.search(r"artificial intelligence|machine learning|ai\s*/?\s*ml|aiml",name) else "cse"
    for pattern,code in [(r"electrical\s+(?:and|&)\s+electronics","eee"),
                         (r"electronics","ece"),(r"electrical","electrical"),
                         (r"mechanical","mechanical"),(r"civil","civil"),
                         (r"information technology|\bit\b","it")]:
        if re.search(pattern,name):
            return code
    return None

def option_metadata(selected):
    year = year_of(selected.get("year",""))
    branch = branch_of(selected.get("branch",""))
    semester = semester_of(selected.get("semester",""))
    if not all((year,branch,semester)):
        return None
    return year,branch,semester

def combo_key(selected):
    return "|".join(clean(selected[k]).lower() for k in FIELDS)

def due_combo(history, selected, now):
    meta = option_metadata(selected)
    if not meta:
        return False
    year,_,_ = meta
    age = dt.datetime.fromtimestamp(now,dt.timezone.utc).year - int(year)
    interval = WEEK if age <= 1 else 4 * WEEK
    return now - history.get(combo_key(selected),0) >= interval

def paper_rows(source, tables, selected):
    """Only explicit question-paper links and unambiguous academic context."""
    meta = option_metadata(selected)
    if not meta:
        return {}
    year,branch,sem = meta
    rows = {}
    origin = u.urlsplit(source["url"])
    for table in tables:
        headers = [clean(x).lower() for x in table.get("headers",[])]
        subject_columns = [i for i,h in enumerate(headers)
                           if re.fullmatch(r"(?:subject|paper|course)(?:\s+name|\s+title)?",h)]
        if len(subject_columns)!=1:
            continue
        for item in table.get("rows",[]):
            cells = item.get("cells",[])
            if len(cells)!=len(headers):
                continue
            subject = clean(cells[subject_columns[0]])
            if not subject or subject.lower() in ("subject","subject name","n/a","-"):
                continue
            conflict = False
            for i,h in enumerate(headers):
                if i == subject_columns[0]:
                    continue
                kind = field_kind(h)
                if kind == "year" and year_of(cells[i]) != year: conflict = True
                if kind == "semester" and semester_of(cells[i]) != sem: conflict = True
                if kind == "branch" and branch_of(cells[i]) != branch: conflict = True
            if conflict:
                continue
            for link in item.get("links",[]):
                i = link.get("column",-1)
                if not isinstance(i,int) or not 0 <= i < len(headers):
                    continue
                label = clean(headers[i] + " " + str(link.get("label",""))).lower()
                if not re.search(r"\b(?:question\s*paper|previous\s*year\s*question|pyq)\b",label):
                    continue
                if re.search(r"answer|solution|model|sample|mock|paid|premium|locked",label):
                    continue
                try:
                    p = u.urlsplit(u.urljoin(source["url"],link.get("href","")))
                    if (p.scheme!="https" or p.hostname!=origin.hostname or p.port not in (None,443)
                        or p.username or p.password or p.query or
                        not p.path.startswith("/uploads/") or not p.path.lower().endswith(".pdf")):
                        continue
                    url = u.urlunsplit((p.scheme,p.netloc,u.quote(p.path,safe="/%"),"",""))
                except (ValueError,TypeError):
                    continue
                rows[url] = dict(title=clean(f"{subject} — {year} Semester {sem}"),url=url,
                    sourceUrl=source["url"],publisher=source["publisher"],official=True,
                    type="pyq",format="pdf",tags=f"sbte diploma polytechnic {branch} semester{sem} {year}")
    return rows

CONTROL_JS = """els => els.filter(e => e.offsetWidth && e.offsetHeight).map(e => ({
  index: [...document.querySelectorAll('select')].indexOf(e), disabled:e.disabled, selected:e.selectedOptions[0]?.text.trim() || '',
  label: [e.getAttribute('aria-label'), e.name, e.id,
    ...Array.from(e.labels || []).map(l => l.innerText),
    e.getAttribute('aria-labelledby') ? document.getElementById(e.getAttribute('aria-labelledby'))?.innerText : ''].filter(Boolean).join(' '),
  options: [...e.options].filter(o => !o.disabled && o.value && !/^(select|choose|all|--)/i.test(o.text.trim())).map(o=>({value:o.value,label:o.text.trim()}))
}))"""
TABLE_JS = """tables => tables.filter(t=>t.offsetWidth && t.offsetHeight).map(t=>({
 headers:[...(t.tHead?.rows[0]?.cells || t.querySelector('tr')?.cells || [])].map(c=>c.innerText.trim()),
 rows:[...t.querySelectorAll('tr')].filter(r=>r.querySelector('td')).map(r=>({
  cells:[...r.cells].map(c=>c.innerText.trim()),
  links:[...r.cells].flatMap((c,column)=>[...c.querySelectorAll('a[href]')].map(a=>({column,href:a.href,label:a.innerText.trim()+' '+(a.getAttribute('title')||'')+' '+(a.getAttribute('aria-label')||'')})))
 }))
}))"""

def controls(page):
    result = {}
    for item in page.locator("select").evaluate_all(CONTROL_JS):
        kind = field_kind(item["label"])
        if kind:
            if kind in result:
                raise StopCrawl("Ambiguous form control")
            result[kind]=item
    return result

def run(session, source, history, attempts, known_urls, found):
    session.start()
    initial = controls(session.page)
    if set(initial)!=set(FIELDS):
        raise StopCrawl("SBTE native form controls not recognized; inspect public UI before adapting")
    order = sorted(initial,key=lambda k:initial[k]["index"])
    completed = 0
    now = time.time()
    selected = {}
    def visit(depth):
        nonlocal completed
        session.check()
        if completed >= MAX_COMBINATIONS:
            return
        if depth == len(order):
            if not due_combo(history,selected,now):
                return
            actual = controls(session.page)
            if any(k not in actual or actual[k]['selected'] != selected[k] for k in FIELDS):
                raise StopCrawl('Selected filters changed unexpectedly')
            before = session.page.locator("table").evaluate_all(TABLE_JS)
            # Only an unambiguous public search/filter button; never submit login or purchase.
            button = session.page.get_by_role("button",name=re.compile(r"^(search|show|view|filter|go|get (?:question papers|results))$",re.I))
            if button.count()==1 and button.is_visible() and button.is_enabled():
                session.action(lambda:button.click())
            elif button.count()>0:
                raise StopCrawl("Ambiguous search action")
            else:
                # Auto-filter forms may render on selection. Do not attribute stale tables.
                raise StopCrawl("Explicit public search action not recognized")
            after = session.page.locator("table").evaluate_all(TABLE_JS)
            actual = controls(session.page)
            if any(k not in actual or actual[k]['selected'] != selected[k] for k in FIELDS):
                raise StopCrawl('Results no longer match the selected filters')
            completed += 1
            attempts[combo_key(selected)] = now
            if after == before:
                # Cannot establish that the displayed rows correspond to this selection.
                return
            rows = paper_rows(source,after,selected)
            all_valid = bool(rows)
            for url,row in rows.items():
                if url in known_urls or url in found:
                    continue
                if session.validate_pdf(url):
                    found[url]=row
                else:
                    all_valid=False
            if all_valid:
                history[combo_key(selected)]=now
            return
        kind=order[depth]
        control=controls(session.page).get(kind)
        if not control or control['disabled']:
            return
        options=control["options"]
        if kind=="year":
            options=[o for o in options if year_of(o["label"])]
            options.sort(key=lambda o:int(year_of(o["label"])),reverse=True)
        elif kind=="branch":
            options=[o for o in options if branch_of(o["label"])]
            options.sort(key=lambda o:(not branch_of(o["label"]).startswith("cse"),o["label"]))
        else:
            options=[o for o in options if semester_of(o["label"])]
            options.sort(key=lambda o:int(semester_of(o["label"])))
        # Keep the initial recency/CSE ordering for ties; rotate previously
        # attempted prefixes behind unexplored combinations.
        def last_attempt(option):
            prefix = {**selected,kind:option['label']}
            matching = [stamp for key,stamp in attempts.items()
                        if all(key.split('|')[FIELDS.index(k)] == clean(v).lower()
                               for k,v in prefix.items())]
            return max(matching,default=0)
        options.sort(key=last_attempt)
        for option in options:
            if completed >= MAX_COMBINATIONS:
                break
            session.check()
            current=controls(session.page).get(kind)
            if not current or not any(o["value"]==option["value"] for o in current["options"]):
                continue
            locator=session.page.locator("select").nth(current["index"])
            if locator.input_value()!=option["value"]:
                session.action(lambda:locator.select_option(value=option["value"]))
            selected[kind]=option["label"]
            visit(depth+1)
            selected.pop(kind,None)
    visit(0)
    return completed
