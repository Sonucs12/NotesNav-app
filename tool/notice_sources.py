"""Public student and recruitment listings. Never follow individual notices."""
import hashlib
import json
import re
from datetime import datetime, timedelta, timezone
from urllib.parse import urljoin, urlsplit, quote

IST = timezone(timedelta(hours=5, minutes=30))
URLS = {
    "sbte": ["https://sbte.bihar.gov.in/api/web/" + name
             for name in ("official_letter", "circular", "news")],
    "gate": ["https://gate2027.iitm.ac.in/notifications"],
    "isro": ["https://www.isro.gov.in/CurrentOpportunities.html"],
    "bhel": ["https://careers.bhel.in/index.jsp"],
    "drdo": ["https://rac.gov.in/"],
    "barc": ["https://www.barc.gov.in/careers/recruitment.html"],
    "scholarships": ["https://scholarships.gov.in/student-announcements"],
}


def digest(text):
    return hashlib.sha256(text.encode()).hexdigest()[:20]


def clean(value):
    return " ".join(value.split())


def date_of(value):
    s = re.sub(r"(?<=\d)\s*(st|nd|rd|th)\b", "", clean(value), flags=re.I)
    s = s.replace(",", "").replace("Sept ", "Sep ")
    if "T" in s and re.match(r"\d{4}-", s):
        return datetime.fromisoformat(s.replace("Z", "+00:00")).astimezone(IST).date().isoformat()
    for fmt in ("%Y-%m-%d", "%d-%m-%Y", "%d/%m/%Y", "%d-%b-%Y", "%d %B %Y",
                "%d %b %Y", "%B %d %Y", "%b %d %Y"):
        try:
            return datetime.strptime(s, fmt).date().isoformat()
        except ValueError:
            pass
    return ""


def text(node):
    return clean(node.get_text(" ", strip=True)) if node else ""


def parse_public(source, url, raw):
    rows = []

    def add(title, href="", date="", key="", kind="Published", detail=""):
        title = clean(title)
        parsed = urlsplit(urljoin(url, href.strip()))
        if not title or not parsed.hostname or parsed.scheme != "https" or parsed.username:
            return
        valid = {urlsplit(url).hostname}
        if source == "sbte":
            valid.add("sbteonline.bihar.gov.in")
        if source == "bhel":
            valid.update(["careers1.bhel.in", "bpl.bhel.com"])
        if parsed.netloc not in valid or "\\" in href:
            return
        link = parsed._replace(path=quote(parsed.path, safe="/%")).geturl()
        identity = key or (link if link != url else title)
        rows.append(dict(id=source + "-" + digest(identity), title=title, url=link, date=date,
                         kind=kind if date else "First seen",
                         revision=digest(json.dumps([title, link, date, detail]))))

    if source == "sbte":
        for row in json.loads(raw)["body"]:
            title = row.get("title") or ""
            desc = row.get("description") or ""
            if desc and not desc.startswith("http") and desc != title:
                title += " · " + desc
            stamp = date_of(row.get("date") or row.get("created_at") or "")
            if row.get("attachment") and stamp:
                add(title, row["attachment"], stamp, url + "/" + str(row["id"]))
    else:
        from bs4 import BeautifulSoup
        doc = BeautifulSoup(raw.decode("utf-8", errors="replace"), "html.parser")
        if source == "gate":
            for tr in doc.select("tr"):
                cells = tr.find_all("td")
                if len(cells) >= 2 and (stamp := date_of(text(cells[0]))):
                    add(text(cells[1]), date=stamp)
        elif source == "isro":
            for node in doc.select(".opendate"):
                post = node.find_previous(class_="post")
                info = node.find_next(class_="Details")
                link = info.find("a", href=True) if info else None
                if post and link and (stamp := date_of(text(node))):
                    add(text(post), link["href"], stamp, kind="Opens",
                        detail=text(node.find_next(class_="closedate")))
        elif source == "barc":
            for tr in doc.select("tr"):
                cells = tr.find_all("td")
                if len(cells) < 4:
                    continue
                link = cells[-1].find("a", href=True)
                if link:
                    title = re.split("Click Here", text(cells[1]), flags=re.I)[0]
                    count = len(rows)
                    add(title, link["href"], detail=text(cells[2]))
                    if len(rows) > count and (deadline := date_of(text(cells[2]))):
                        rows[-1]["deadline"] = deadline
        elif source == "drdo":
            for card in doc.select(".advt-bg"):
                label = text(card)
                match = re.search(r"(.+?Advertisement\s*#\s*\d+)", label)
                updated = re.search(r"Last updated on:\s*([0-9]+ [A-Za-z]+,? \d{4})", label)
                link = next((a for a in card.select("a[href]") if text(a) == "Advertisement"), None)
                if match and link:
                    add(match[1], link["href"], date_of(updated[1]) if updated else "",
                        kind="Updated", detail=label[:600])
            for panel in doc.select("div[id^=offcanvas]"):
                if not re.fullmatch("offcanvas[0-9]+", panel["id"]):
                    continue
                for tr in panel.select("tr"):
                    if tr.find("table"):
                        continue
                    match = re.search(r"(.+?)\s*-\s*(\d+ [A-Za-z]+,? \d{4})$", text(tr))
                    if match and date_of(match[2]):
                        add("Advt " + panel["id"][9:] + " · " + match[1], date=date_of(match[2]))
        elif source == "bhel":
            section = ""
            for a in doc.select("table a[href]"):
                title = text(a)
                href = a["href"]
                if href == "#" and "recruitment" in title.lower():
                    section = title
                elif re.search(r"^Recruitment of |^Engagement of ", title, re.I):
                    section = title
                    add(title, href)
                elif section and re.match(r"^(Detailed Advertisement|Corrigendum)", title, re.I):
                    add(section + " · " + title, href)
        elif source == "scholarships":
            for node in doc.select("li span p"):
                if len(text(node)) > 25:
                    add(text(node))
    if not rows:
        raise ValueError("No recognized public entries")
    return rows


def update(previous, rows, stamp):
    old = {n["id"]: n for n in previous.get("items", [])}
    version = previous.get("version", 0) + 1
    unique = {}
    for row in sorted(rows, key=lambda n: n["date"], reverse=True)[:5]:
        item = dict(row)
        before = old.get(item["id"])
        if not item["date"]:
            item["date"] = (before or {}).get("date", stamp[:10])
        if before and before["revision"] == item["revision"]:
            item = before
        else:
            item.update(version=version, revised=bool(before))
        unique.setdefault(item["id"], item)
    items = sorted(unique.values(), key=lambda n: n["date"], reverse=True)[:5]
    if not items:
        raise ValueError("Empty listing")
    if items == previous.get("items"):
        return previous, []
    changed = [n for n in items if n["version"] == version]
    return {"version": version, "items": items}, changed if old else []
