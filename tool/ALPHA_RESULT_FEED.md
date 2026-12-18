# Alpha Result integration

The public navigation is discovered from the PYQ landing page and sitemap (including bounded sitemap indexes). Existing collection links remain useful when discovery is unavailable. No branch or subject code is used to construct a PDF filename.

Alpha Result's homepage describes login as required for PYQs. Its unauthenticated semester page did not expose individual paper records during inspection. Direct integration therefore requires an explicitly publisher-authorized public feed.

After the publisher supplies a stable, public HTTPS JSON feed hosted on www.alpharesult.in, configure the repository Actions variable ALPHA_RESULT_PUBLIC_FEED with the exact URL. If authorized PDF files are served by a separate host, configure ALPHA_RESULT_PDF_HOSTS as a comma-separated list of exact HTTPS hostnames. Do not put login tokens, cookies, credentials or private URLs into the index.

The agreed export schema is version 1 with a papers array. Every record has public (true), branch (name or abbreviation), semester (integer 1–8), subject (actual title), subjectCode (string), year (integer), sourceUrl (actual branch-semester Alpha Result page), pdfUrl (actual stable public HTTPS PDF URL without access tokens), and optional examType. The publisher must authorize direct access. The adapter does not guess an endpoint or subject code; it indexes records as supplied and checks robots rules. It stores links and metadata, not PDF copies.

Until a feed is configured, only public collection links are indexed. If the feed is unavailable, existing records remain. A successful full feed refresh replaces the previous direct Alpha Result entries.
