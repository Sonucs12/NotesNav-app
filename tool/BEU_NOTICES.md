# Official notices

Profile → Your Dashboard opens the notice inbox. Settings → Notifications has one opt-in switch per source. The app keeps the existing BEU preference. The new subscriptions start disabled. Android notification permission is required for alerts.

One public JSON feed contains BEU, SBTE Bihar, GATE 2027, ISRO, BHEL, DRDO RAC, BARC and National Scholarship Portal student announcements. Each source retains up to five entries. Listings without published dates use the first date seen by the crawler. Opening dates and application deadlines are labelled separately. GATE, DRDO status rows and scholarship announcements can link to a shared official listing. Update the GATE host in the parser and app allowlist for a new organizing institute.

The GitHub workflow runs between 08:00 and 23:00 IST. BEU has 180 scheduled checks a day. The other sources share 15 of these runs. Each extended check fetches three SBTE endpoints and six other pages. This gives 675 planned HTTP requests per day before retries and redirects. Delays, manual runs or an unavailable site can change that number. Public pages can change structure. A failed source retains its last valid data. No student records or authenticated pages are accessed.

Profile → Administration → Notice crawler reads the local feed. The report shows the source check recorded at a change in notices or health, including the number of attempted requests for that check. Unchanged successful checks leave the file alone. The displayed schedule is an estimate, not metered GitHub usage. No Firestore or billing API is called.

## Delivery

Android uses one network-dependent job roughly every two hours for all selected sources. Open the inbox to refresh. A successful topic push and a later background check for the same source version produce one alert. First imports and health-only changes are silent.

For faster delivery, enable Firebase Cloud Messaging API in the existing Firebase project. Use a dedicated service account with cloudmessaging.messages.create and store the JSON as the Actions secret BEU_FCM_SERVICE_ACCOUNT. Never put credentials in the app or repository. The workflow sends a data message per changed source to its own topic, such as gate_notices. Notification taps open the shared inbox.

Install beautifulsoup4==4.14.3 and run python3 -m unittest discover -s tool -p 'test_*notice*.py' and flutter test test/beu_notices_test.dart. Run the workflow manually during the daytime window to check all sources.
