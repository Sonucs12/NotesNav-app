# Public study resources

The scheduled indexer imports public student-authored PDFs from explicitly reviewed GitHub repositories via the public Git trees API. It does not clone repositories or download their PDFs. Add reviewed repositories and permitted path prefixes to public_resource_sources.json. Check ownership, public access and license first. Author/source attribution stays in results; do not sell or rehost the files.

Drive links are discovered from public general-notes pages when real links are visible in HTML. No search of private Drive folders. Only individual shared files are eligible. The crawler checks robots.txt, follows at most three approved-host redirects and reads at most eight bytes to confirm a PDF signature. No cookies, login or warning bypass. HTML-only links, access-denied files and download-warning pages are not added as verified downloadable PDFs. Resource keys on legitimate public links are retained. A bounded pending queue survives scheduled runs, and previously validated links are periodically rechecked.

## Reviewed submissions

Students can propose a link through a pull request to tool/public_resource_sources.json. The maintainer reviews content ownership, download permission, relevance, and source before setting approved and permission to true. Do not put private share links, personal information, passwords or credentials here.

Each submission uses title, publisher, type (notes/pyq/syllabus/book), tags, url, sourceUrl, approved, and permission. For a LinkedIn post, an authorized post link also requires linkedinLinkAuthorized: true. It remains a web page, never a direct PDF. Prefer an author's separately published public Drive PDF. LinkedIn is never crawled, and no LinkedIn credentials or internal document URLs are used.

The manifest intentionally starts with zero approved student submissions. New approved resources are processed by the existing daily crawler. Existing category tabs and offline downloader are reused. No new backend or API key.
