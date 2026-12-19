"""Read public college question-paper listings with explicit academic context."""
import html.parser
import re
import urllib.parse as u

def clean(value):
    return " ".join(value.split())[:300]

class Archive(html.parser.HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.rows = []
        self.cells = None
        self.cell = None
        self.row_links = []
        self.href = None
        self.label = []
        self.context = ""
        self.block = None
        self.text = []
        self.group_links = []

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "tr":
            self.cells, self.row_links = [], []
        if tag == "td" and self.cells is not None:
            self.cell = []
        if tag in ("p","h2","h3","h4","h5","h6","strong") and self.block is None:
            self.block, self.text = tag, []
        if tag == "a":
            self.href = attrs.get("href")
            self.label = []

    def handle_data(self, text):
        if self.cell is not None:
            self.cell.append(text)
        if self.block is not None:
            self.text.append(text)
        if self.href is not None:
            self.label.append(text)

    def handle_endtag(self, tag):
        if tag == "a" and self.href is not None:
            label = clean(" ".join(self.label))
            if self.cells is not None:
                self.row_links.append(self.href)
            self.group_links.append((self.href, label, self.context))
            self.href = None
        if tag == "td" and self.cell is not None:
            self.cells.append(clean(" ".join(self.cell)))
            self.cell = None
        if tag == "tr" and self.cells is not None:
            self.rows.append((self.cells, self.row_links))
            self.cells = None
        if tag == self.block:
            text = clean(" ".join(self.text))
            if re.match(r"^(?:BEU|AKU)\s+Question\b", text, re.I):
                self.context = text
            self.block = None

BRANCHES = [
    (r"computer science|\bcse\b", "cse"),
    (r"electrical and electronics", "eee"),
    (r"electronics", "ece"),
    (r"electrical", "electrical"),
    (r"mechanical", "mechanical"),
    (r"civil", "civil"),
]

def branch(value):
    return next((code for pattern,code in BRANCHES if re.search(pattern,value,re.I)), "")

def extract(source, body, canonical, allowed, resource):
    parser = Archive()
    parser.feed(body)
    found = {}
    root = source["url"]
    def add(href,title,tags):
        link = canonical(root, href)
        if not allowed(source,link) or not link or u.urlsplit(link).query or not u.urlsplit(link).path.lower().endswith(".pdf"):
            return
        row = resource(source,link,root,title,"pdf")
        row["tags"] = clean(source["tags"] + " " + tags)
        found[link] = row
    if source["collegePapers"] == "kaimur":
        for cells,links in parser.rows:
            if len(cells) < 4 or not re.fullmatch(r"20\d{2}", cells[0]):
                continue
            year, name, semester, subject = cells[:4]
            sem = re.fullmatch(r"Semester\s+([1-6])",semester,re.I)
            code = branch(name)
            if not sem or not code or not subject:
                continue
            for href in links:
                add(href, f"{subject} — {year} Semester {sem[1]}", f"{code} semester{sem[1]} {year}")
    elif source["collegePapers"] == "lnjpit":
        aliases = {"AI":"Artificial Intelligence","DBMS":"Database Management Systems",
                   "SE":"Software Engineering","FLAT":"Formal Language Automata Theory",
                   "OS":"Operating System","COA":"Computer Organization and Architecture",
                   "DAA":"Design and Analysis of Algorithms","DM":"Discrete Mathematics",
                   "DE":"Digital Electronics","PSD":"Professional Skill Development"}
        for href,label,context in parser.group_links:
            if not label or not context or not re.match(r"^CSE(?:_|[\s-])",label,re.I):
                continue
            sem = re.search(r"\b([1-8])(?:st|nd|rd|th)\s+Semester",context,re.I)
            years = set(re.findall(r"\b20\d{2}\b",context))
            if not sem or len(years)!=1:
                continue
            year = next(iter(years))
            # Upload directory dates are not exam dates; check only filename and label.
            filename = u.unquote(u.urlsplit(href).path.rsplit("/",1)[-1])
            explicit = set(re.findall(r"(?<!\d)20\d{2}(?!\d)",label+" "+filename))
            # The college has mismatched labels and years. Never guess an exam year.
            if explicit and explicit != {year}:
                continue
            # Exclude practice material and files with no year corroboration.
            if not explicit or re.search(r"solution|weekly|test|gate",label,re.I):
                continue
            subject = re.sub(r"^CSE[_\s-]+","",label,flags=re.I).strip()
            short = re.match(r"([A-Z]+)\(",subject)
            if short and short[1] in aliases:
                subject = aliases[short[1]] + " " + subject
            university = "beu" if context.upper().startswith("BEU") else "aku"
            add(href,f"{subject} — {year} Semester {sem[1]}",f"{university} semester{sem[1]} {year}")
    return found
