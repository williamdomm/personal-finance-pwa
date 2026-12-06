# Setup guide

Install the Android app, optionally sign in with Google, and (if you want) let it read bank notifications. It takes about 5 minutes and costs nothing.

## How it works

```
┌──────────────────────────────┐              ┌─────────────────────────────┐
│ Android app                  │   optional   │ Firebase (Google)           │
│ data stored on the phone     │ ───────────▶ │ your data under your account│
│ → works 100% offline         │  auto-sync   │ groups shared with friends  │
└──────────────────────────────┘              └─────────────────────────────┘
```

- **Without an account** (guest mode) everything stays on your phone and every feature except cloud sync, groups and online AI works.
- **After signing in with Google**, the app backs up your data to your account and keeps your devices in sync. It syncs on its own: when you open the app, a few seconds after each change, and when the connection comes back. Nobody else can read your personal data.
- Features that need the internet (sign-in, groups & split bills, online AI) say so when you are offline; everything else keeps working.

## Step 1. Install the Android app

1. On your Android phone, open https://github.com/williamdomm/personal-finance-pwa/releases/latest and download **personal-finance.apk**.
2. Open the file and allow installing from this source (Android warns about apps outside Google Play; that's expected).
   - **"Blocked by Play Protect"**: in some countries (e.g. Vietnam, Thailand, India, Singapore) Google blocks downloaded apps that ask for notification access, because scam apps abuse it to read one-time passwords. Either install from a computer with `adb install personal-finance.apk` (USB debugging on; `brew install --cask android-platform-tools` on macOS), or turn off **Play Store → Profile → Play Protect → ⚙ → Scan apps with Play Protect**, install, and **turn it back on**.

iPhone: not available yet.

## Step 2 (optional). Sign in with Google

Open **Settings → Account & sync → Sign in with Google** and pick your account.

- The data already on the phone is kept and uploaded to your account.
- On another phone, sign in with the same account and everything downloads.
- **Sign out** asks whether to keep the data on this phone (you continue as a guest) or remove it from this phone (it stays safe in your account).

## Step 3 (optional). Capture bank notifications automatically

1. Open **Settings → Bank notifications → Enable access**, then turn on **Finance** in the list.
   - **Android 13+:** if the switch is greyed out ("Restricted setting"), go to **Settings → Apps → Finance → ⋮ (top-right) → Allow restricted settings**, confirm, then try again. Android does this for every app installed from a file.
2. Some phones (Xiaomi, Oppo, Vivo, Samsung…) stop background apps to save battery. If notifications stop being captured, set **Battery → No restrictions** for Finance (and on Xiaomi also enable **Autostart**).

New bank notifications appear on the Home screen as **"N new transactions"**. Tap **Review**, check the category and tap **Add** (or **Add all**). Promotions and OTP messages are ignored.

## Groups & split bills

Needs sign-in and an internet connection. On Home, tap **Groups & split bills**:

- **Create group**, then **Invite** to share the 6-character code; friends tap **Join with code**.
- **Add expense**: who paid, who shares it, and how (equally, by shares or exact amounts). Everyone in the group sees it right away.
- The group shows what you are owed or owe, and **suggested payments**; tap **Paid** when you settle up.

## AI for quick add

Short notes such as `phở 45k`, `grab 32k hôm qua` or `lương 25tr` work offline with no setup. For longer sentences (e.g. *"tối qua đi lẩu hết 650k, mình trả một nửa"*):

1. **Gemini Nano on the phone** (supported phones): open **Settings → AI quick add**; if it says *Model not downloaded*, tap **Download on-device model** (over Wi-Fi). After that it works offline.
2. **Online AI**: if the phone can't handle the sentence and you are signed in, the app asks the server (up to 50 times a day). Only the sentence and your category / wallet names are sent, never your transaction history.

## Moving from the old version (v1)

On the old app choose **Settings → Manual backup → Export**, then in the new app choose **Settings → Backup → Import** and pick the file.

## Backup without an account

**Settings → Backup → Export** saves everything to a `.json` file (share it to Drive, Files…); **Import** restores it. Newer records on the phone are kept.
