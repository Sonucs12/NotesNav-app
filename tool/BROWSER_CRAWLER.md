# Weekly browser crawler

The separate workflow runs Sunday at 08:00 IST (02:30 UTC). Pushes only run unit tests. Manual dispatch is available, but a persisted weekly interval prevents repeated public requests. Existing daily crawler and Android app are unchanged. Both publishing workflows share the same concurrency group.

SBTE's public question-paper archive is the first adapter. The public page requires JavaScript; the exact rendered form has not been verified. The adapter recognizes uniquely labeled native select controls for year, branch and semester and a unique explicit search button. It handles cascading options and requires changed result tables with identifiable subject and question-paper columns. Unknown layouts, custom controls, access restrictions, cross-origin endpoints and non-GET forms stop safely; these require an inspected, permitted adapter update, not guessing.

One isolated browser session, one public host, bounded request/action/PDF validation counts, three-minute crawl deadline. No credentials, CAPTCHA solving, unauthorized endpoints, or automatic PDF downloads. Public PDF signatures are checked with a bounded range request and robots policy. Shared host cooldowns respect 403/429 and Retry-After. Recent combinations are checked weekly, older combinations monthly when the budget permits. Results are appended only: duplicates, index size limits and conflicts never replace old rows. The crawler does not remove existing records or modify the app, downloads, search UI or existing daily crawler.

The browser integration needs a real scheduled/manual run to establish whether SBTE exposes the recognized controls and downloadable PDF links. Zero results is a safe outcome, not evidence of comprehensive coverage.

AbhishekInfo Classroom is an additional browser-only source at https://classroom.abhishekinfo.com/#subject. Its rendered layout has not yet been verified. The adapter accepts visible same-origin public links and bounded subject fragment routes, and indexes only PDFs that pass anonymous signature validation. It does not infer hidden endpoints or bypass login, third-party requests, or access restrictions.

The supplied mobile screenshots show exact subject cards and unit Notes buttons with page offsets. The adapter can also follow those visible cards and observe bounded same-origin GET download requests from the Notes buttons. PDF page fragments are stripped for deduplication. The live site still requires a browser run to verify the controls; blob URLs, cross-origin downloads and restricted resources are not indexed.
