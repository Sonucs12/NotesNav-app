# NotesNav PDF Engine Kit

The original offline NotesNav PDF renderer, packaged from the same verified engine as the Android app. No PDF rendering requests are sent to NotesNav, Vercel, Firebase, or Redis. The archive contains only the publicly distributed engine, its embedded fonts, logo and a local Python adapter. It contains no account settings or credentials.

## Run locally (including compatible AI execution environments)

1. Download and extract [NotesNav-PDF-Engine-Kit.zip](https://github.com/Sonucs12/NotesNav-app/releases/download/pdf-engine-kit-v1/NotesNav-PDF-Engine-Kit.zip) from the official public release. Keep the extracted directory for reuse. If automatic download is unavailable, attach the ZIP to the AI conversation.
2. Use an existing Python 3.10+ environment with Playwright and Chromium. If absent, install once: `python -m pip install -r requirements.txt`, then `python -m playwright install chromium` (or use a locally installed Chromium via `--chromium`). Do not reinstall when already available.
3. Generate NotesNav JSON using the existing prompt and validator tools. Save it to a local file; keep complete embedded SVG/image payloads.
4. Run `python render.py notes.json notes.pdf --mode notes --settings settings.json`. Use `--mode pyq` or `--mode lab` for those document types. The settings file is optional; the defaults match PDF Studio. An explicitly requested PDF should be returned as an actual file attachment only after successful generation.
5. Confirm the output exists, examine warnings, and inspect the rendered PDF. If the browser or file access is unavailable, report the limitation and offer the validated JSON for PDF Studio. Never substitute a different renderer while claiming it is NotesNav.

## Flexible mode (AI chooses the content structure)

Use the MCP tools `get_flexible_prompt` and `validate_flexible` instead of the structured notes prompt. Save a JSON object with `meta` (subject required, code/unit/semester/session/branch/university/title optional) and a `markdown` string. The AI chooses its own headings, paragraphs, lists, tables, math and code. Static SVG diagrams can be written as fenced `svg` blocks, with an optional caption after the language name. The engine keeps its original branded cover, page decoration and promotional page (unless explicitly disabled in settings). Nested lists are flattened; complex Markdown and inline italic styling are not fully supported. SVG input is rendered through the original image pipeline, not guaranteed to remain vector in the PDF.

Run `python render.py sample-flexible.json flexible.pdf --mode flexible`. Older kits do not support this mode; download the current official release.

## Settings

Edit a local copy of settings.json. A JSON meta.session takes priority over the settings session. When both are absent the session badge is omitted (on engines supporting that feature). Settings from another device cannot be read automatically. Keep the JSON and settings local; no network is needed during rendering.

## Version and security

engine/manifest.json records the exact engine revision and SHA-256 of each asset. The adapter verifies these before running; use --revision to require a specific Git commit. Always get the kit from the official release; hashes supplied inside an untrusted archive are not a trust anchor. The original bundled scripts are unchanged. Rendering uses an isolated, offline browser; remote images are not fetched. Existing PDF Studio is the fallback for unsupported environments.

## Updates

The public repository publishes a refreshed kit whenever the app's verified PDF engine pin or the kit code changes. The stable release is a prerelease and is not the Android updater's latest release. The exact engine revision is recorded in the manifest. Keep using an existing verified copy until a newer required revision is published.
