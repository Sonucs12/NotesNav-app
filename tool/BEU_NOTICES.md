# BEU notices

Open the bell in Profile → Your Dashboard. Enable BEU alerts in Settings → Notifications. Only the five most recent BEU notices are retained, sorted by notice date. AKU entries are excluded. Allow Android notifications. Tapping an alert opens the notice list. Pull down to refresh. Read state is local to the installation. The bundled history starts read.

The BEU public notices workflow checks the university board, latest notices and alerts every five minutes during 08:00–23:00 India time. Delayed and manual runs also respect quiet hours. Scheduler delays and feed caching can extend delivery time. The job commits only changed metadata. It does not host PDFs. Use the workflow's Run workflow button to refresh manually. Keep the feed publicly readable.

Android schedules a network-dependent background check roughly every two hours for subscribers. Battery restrictions can delay it. The app also refreshes on opening the inbox and on resume after 30 minutes.

## Optional faster delivery

Enable the Firebase Cloud Messaging API in the app's Firebase project. Use a dedicated service account with firebasecloudmessaging.messages.create. Store its JSON as the repository Actions secret BEU_FCM_SERVICE_ACCOUNT. Never put it in the app or repository. The workflow sends one beu_notices topic message per changed version. The Android job covers missed pushes. Confirm on a device with notifications allowed by opening an alert and checking that the same version does not notify again.

Run python3 -m unittest discover -s tool -p test_beu_notices.py for crawler checks and flutter test test/beu_notices_test.dart for the app feed checks.
