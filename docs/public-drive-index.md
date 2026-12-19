# Public Google Drive folders

The app already accepts searches such as `site:drive.google.com BEU electrical machine PYQ` or `BEU electrical Google Drive` without changing the interface. The scope applies to indexed results, not Google's entire index.

To enable folder listing:
1. Enable Google Drive API v3 in a Google Cloud project. Create an API key restricted to Drive API and store it in GitHub Actions secret `DRIVE_API_KEY`. Never put the key in the app or public config.
2. Add an owner-authorized, publicly shared educational folder to `tool/public_resource_sources.json` under `driveFolders`, using this object structure (replace URL and metadata):
   `{"approved":true,"permission":true,"url":"https://drive.google.com/drive/folders/YOUR_FOLDER_ID","publisher":"College","type":"pyq","tags":"beu electrical semester3"}`
3. The scheduled crawler lists metadata recursively, checks download permission and validates direct PDF signatures. Otherwise it indexes the public file page. No private Drive authorization or file copying. Folder scans are bounded and report changes via the existing index monitor. Revoke approval by removing the entry.

The Drive API supports known public folders, not global public file search. No API key or approved folder is assumed; existing file-link discovery remains active without a key.
