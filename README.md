# Chronotrix

Local-first Android companion for Mind Extension. The phone is the source of truth: a tap is saved in SQLite and the sticky notification updates immediately. Mind Extension is updated afterwards, including after the phone was offline.

## First launch

1. Install Flutter (this machine has it at `C:\Users\maraf\sdk\flutter`) and Android Studio, then open this folder.
2. Plug in the phone with USB debugging on and run `flutter run --release`.
3. Allow notifications when asked.
4. Open settings (the sliders icon) and enter:
   - Mind Extension URL, the site root, such as `https://your-app.vercel.app`
   - `ACTIVITY_API_KEY`
5. Tap **Test connection**, then **Save**.
6. Tap **Don't let Android stop Chronotrix** and accept the system dialog. On some phones you also need Battery → Unrestricted for Chronotrix.

The notification has **Switch** (opens the picker) and **Free** (records Free without opening the app). It comes back after a reboot.

## What sync does today

Mind Extension currently accepts `POST /api/activity/toggle` with `{ state }` and ignores `timestamp` / `eventId`. Chronotrix still sends those fields, and it tries `POST /api/activity/sync` first. Until that route exists, an offline switch is stored on the phone with the real tap time, and the server records it when the phone is back online.
