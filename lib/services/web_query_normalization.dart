part of 'web_resource_search.dart';

final _stopWords = {'a','an','the','for','of','in','on','from','and','please','find','get','give','me',
  'download','view','show','latest','free','original','actual','paper','papers','resource','resources','all'};

final Map<String, String> _normalizedQueries = <String, String>{};

/// Normalising runs ~40 regexes, and ranking calls it once per result row,
/// so the last few thousand answers are kept.
String normalizeWebQuery(String value) {
  final cached = _normalizedQueries[value];
  if (cached != null) return cached;
  final next = _normalizeWebQuery(value);
  if (_normalizedQueries.length >= 4000) _normalizedQueries.clear();
  return _normalizedQueries[value] = next;
}

String _normalizeWebQuery(String value) => value.toLowerCase()
  .replaceAll(RegExp(r'\bsite:\s*(?:https?://)?(?:www\.)?drive\.google\.com/?(?=\s|$)'), ' drivesite ')
  .replaceAll(RegExp(r'\bsite:\s*(?:https?://)?drive\.usercontent\.google\.com/?(?=\s|$)'), ' drivesite ')
  .replaceAll(RegExp(r'\bgoogle\s+drive\b'), ' drivesite ')
  .replaceAll(RegExp(r'\b(?:issro|indian space research organisation|indian space research organization)\b'), 'isro')
  .replaceAll(RegExp(r'\b(?:wiplp|wipro integrated learning program(?:me)?)\b'), 'wilp')
  .replaceAll(RegExp(r'\b(?:rrb[\s-]*je|railway recruitment board junior engineer)\b'), 'rrbje')
  .replaceAll(RegExp(r'\b(?:ssc[\s-]*je|staff selection commission junior engineer)\b'), 'sscje')
  .replaceAll(RegExp(r'\b(?:engineering services examination|ies)\b'), 'ese')
  .replaceAll(RegExp(r'\bb\s*\.?\s*c\s*\.?\s*punmi[ay]a?\b'), 'bcpunmia')
  .replaceAll(RegExp(r'\bm\s*\.?\s*s\s*\.?\s*shetty\b'), 'msshetty')
  .replaceAll(RegExp(r'\bp\s*\.?\s*s\s*\.?\s*bimbhra\b'), 'psbimbhra')
  .replaceAll(RegExp(r'\br\s*\.?\s*s\s*\.?\s*aggarwal\b'), 'rsaggarwal')
  .replaceAll(RegExp(r'\bn\s*\.?\s*p\s*\.?\s*bali\b|\bnpbali\b'), 'npbali')
  .replaceAll(RegExp(r'\bmanish\s+goyal\b'), 'manishgoyal')
  .replaceAll(RegExp(r'\br\s*\.?\s*s\s*\.?\s*(?:khurmi|kurmi|krumi)\b'), 'rskhurmi')
  .replaceAll(RegExp(r'\bb\s*\.?\s*s\s*\.?\s*grewal\b'), 'bsgrewal')
  .replaceAll(RegExp(r'\bv\s*\.?\s*k\s*\.?\s*mehta\b'), 'vkmehta')
  .replaceAll(RegExp(r'\bb\s*\.?\s*l\s*\.?\s*theraja\b'), 'bltheraja')
  .replaceAll(RegExp(r'\br\s*\.?\s*k\s*\.?\s*bansal\b'), 'rkbansal')
  .replaceAll(RegExp(r'\bj\s*\.?\s*k\s*\.?\s*gupta\b'), 'jkgupta')
  .replaceAll(RegExp(r'\ba\s*\.?\s*k\s*\.?\s*theraja\b'), 'aktheraja')
  .replaceAll(RegExp(r'\b(?:s\s*\.?\s*chand|schand)\b'), 'schand')
  .replaceAll(RegExp(r'\b(?:engg|eng)\b'), 'engineering')
  .replaceAll(RegExp(r'\b(?:data structures?\s*(?:and|&)\s*algorithms?|dsa)\b'), 'dsa')
  .replaceAll(RegExp(r'\bartificial intelligence and machine learning\b'), 'aiml')
  .replaceAll(RegExp(r'\bmachine learning\b'), 'ml')
  .replaceAll(RegExp(r'\bengineering (?:drawing|graphics)\b'), 'engineering graphics')
  .replaceAll(RegExp(r'\bmath(?:s)?\b'), 'mathematics')
  .replaceAllMapped(RegExp(r'\belectrical(?:[\s_-]+|x)machines?(?:(?:[\s_-]+|x)(iii|ii|i|[123])\b)?\b'), (m) {
    final part = m[1];
    return 'electrical machine' + (part == null ? '' : ' ' + (part == 'i' ? '1' : part == 'ii' ? '2' : part == 'iii' ? '3' : part));
  })
  .replaceAll(RegExp(r'\bmech\b'), 'mechanical')
  .replaceAll(RegExp(r'\bc\+\+|\bcplusplus\b'), 'cpp')
  .replaceAll(RegExp(r'\bc#'), 'csharp')
  .replaceAll(RegExp(r'\bnext[. ]?js\b'), 'nextjs')
  .replaceAll(RegExp(r'\bnode[. ]?js\b'), 'nodejs')
  .replaceAll(RegExp(r'\btextbooks?\b|\bbooks\b'), 'book')
  .replaceAllMapped(RegExp(r'\b(engineering\s+)?(math(?:s|ematics)?|physics)\s*(?:[- ]\s*)?(iii|ii|i)\b'), (m) => (m[1] ?? '') + m[2]! + ' ' + (m[3] == 'iii' ? '3' : m[3] == 'ii' ? '2' : '1'))
  .replaceAll(RegExp(r'\bmaths?\b'), 'mathematics')
  .replaceAll(RegExp(r'\boperating systems?\b'), 'os')
  .replaceAll(RegExp(r'\bcomputer organization\s*(?:and|&)\s*architecture\b'), 'coa')
  .replaceAll(RegExp(r'\bcomputer organisation\s*(?:and|&)\s*architecture\b'), 'coa')
  .replaceAll(RegExp(r'\binternet\s+of\s+things\b|\bi\s*\.\s*o\s*\.\s*t\b'), 'iot')
  .replaceAll(RegExp(r'\bdatabase management systems?\b'), 'dbms')
  .replaceAll(RegExp(r'[_-]+'), ' ')
  .replaceAll(RegExp(r'\b(pd|pdfs)\b'), 'pdf')
  .replaceAll(RegExp(r'\b(appitude|aptitute|aptiude|aptitud|apptitude)\b'), 'aptitude')
  .replaceAll(RegExp(r'\b(sllabus|syllbus|syllbas|sylabus|syllubus|syllabuss)\b'), 'syllabus')
  .replaceAll(RegExp(r'\b(artifical|artficial)\b'), 'artificial')
  .replaceAll(RegExp(r'\b(inteligence|intelligance)\b'), 'intelligence')
  .replaceAll(RegExp(r'\b(previous paper|old question papers?)\b'), 'pyq')
  .replaceAll(RegExp(r'\b(general aptitude|ga)\b'), 'aptitude')
  .replaceAll(RegExp(r'\bartificial neural networks?\b'), 'ann')
  .replaceAllMapped(RegExp(r'\bgate(\d{4})\b'), (m) => 'gate ' + m[1]!)
  .replaceAll(RegExp(r'\bbihar\s+engineering\s+university\b'), 'beu')
  .replaceAll(RegExp(r'\bstate\s+board\s+of\s+technical\s+education(?:\s*,?\s+bihar)?\b'), 'sbte')
  .replaceAll(RegExp(r'\baryabhat{1,2}a\s+knowledge\s+university\b'), 'aku')
  .replaceAll(RegExp(r'\bgraduate\s+aptitude\s+test\s+in\s+engineering\b'), 'gate')
  .replaceAllMapped(RegExp(r'\b(beu|aku|sbte)\s+bihar\b'), (m) => m[1]!)
  .replaceAll(RegExp(r'computer science(?:\s*(?:and|&)\s*(?:engineering|information technology))?'), 'cse')
  .replaceAll(RegExp(r'\bcs\b'), 'cse')
  .replaceAll(RegExp(r'\belectrical and electronics engineering\b'), 'eee')
  .replaceAll(RegExp(r'\belectronics and communication engineering\b'), 'ece')
  .replaceAll(RegExp(r'\bce\b'), 'civil')
  .replaceAll(RegExp(r'\bee\b'), 'electrical')
  .replaceAllMapped(RegExp(r'\b(first|second|third|fourth|fifth|sixth|seventh|eighth)\s+sem(?:ester)?\b'), (m) =>
    'semester' + (const ['first','second','third','fourth','fifth','sixth','seventh','eighth'].indexOf(m[1]!) + 1).toString())
  .replaceAllMapped(RegExp(r'\bsem(?:ester)?\s+(viii|vii|vi|iv|iii|ii|v|i)\b'), (m) =>
    'semester' + (const ['i','ii','iii','iv','v','vi','vii','viii'].indexOf(m[1]!) + 1).toString())
  .replaceAll(RegExp(r'\b1st and 2nd semester\b'), 'semester1 semester2')
  .replaceAll(RegExp(r'\bartificial intelligence and machine learning\b'), 'aiml')
  .replaceAll(RegExp(r'\bartificial intelligence\b'), 'ai')
  .replaceAll(RegExp(r'previous year(?:s)?(?: question)?(?: papers?)?|question papers?|pyqs?'), 'pyq')
  .replaceAll(RegExp(r'\b(?:curriculum|syllabi|syllabuses)\b'), 'syllabus')
  .replaceAll(RegExp(r'\b(?:study\s+materials?|lecture\s+notes?|notes?)\b'), 'notes')
  .replaceAll(RegExp(r'\b(?:artificial intelligence and machine learning|ai\s*[/&]\s*ml|ai\s+ml)\b'), 'aiml')
  .replaceAll(RegExp(r'\binformation technology\b'), 'it')
  .replaceAll(RegExp(r'\bb[. ]?tech\b'), 'btech')
  .replaceAllMapped(RegExp(r'\b([1-8])(?:st|nd|rd|th)?\s*sem(?:ester)?\b'), (m) => 'semester' + m[1]!)
  .replaceAllMapped(RegExp(r'\bsem(?:ester)?\s*([1-8])(?:st|nd|rd|th)?\b'), (m) => 'semester' + m[1]!)
  .replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

Set<String> _tokens(String text) => normalizeWebQuery(text).split(' ')
    .where((word) => word.isNotEmpty && !_stopWords.contains(word)).toSet();

const _competitiveDomains = {'isro','barc','hpcl','rrbje','sscje','drdo','bhel','ese','wipro','wilp','tcs','nqt','ceptam','oces','dgfs'};
const _domains = {'gate','beu','sbte','aku', ..._competitiveDomains};
const _categories = {'syllabus','pyq','notes','book','notification'};
const _branches = {'cse','ece','eee','civil','mechanical','electrical','aiml','it'};
const _bookAuthors = {'npbali','manishgoyal','rskhurmi','bsgrewal','vkmehta','bltheraja','rkbansal','jkgupta','aktheraja','cormen','silberschatz','korth','sudarshan','norvig','goodfellow','bengio','courville','alpaydin','downey','laaksonen','morin','karumanchi','lipschutz','forouzan','tanenbaum','galvin','weiss','navathe','balagurusamy','kanetkar','hkdass','bcpunmia','msshetty','psbimbhra','rsaggarwal','ogata','boylestad','nashelsky','fiore','udoeyo','tgsitharam','ramamurthy'};
bool _year(String word) => RegExp(r'^(19|20)\d{2}$').hasMatch(word);
bool _semester(String word) => RegExp(r'^semester[1-8]$').hasMatch(word);

int _distance(String a, String b) {
  var previous = List<int>.generate(b.length + 1, (i) => i);
  List<int>? before;
  for (var i = 1; i <= a.length; i++) {
    final current = <int>[i];
    for (var j = 1; j <= b.length; j++) {
      var cost = math.min(math.min(current[j-1]+1, previous[j]+1),
        previous[j-1] + (a[i-1] == b[j-1] ? 0 : 1));
      if (i > 1 && j > 1 && a[i-1] == b[j-2] && a[i-2] == b[j-1]) {
        cost = math.min(cost, before![j-2]+1);
      }
      current.add(cost);
    }
    before = previous;
    previous = current;
  }
  return previous.last;
}
