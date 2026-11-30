# Setup guide

This guide covers three steps: creating your sync server on Google Sheets, putting the app online, and installing it on your phone. It takes about 10–15 minutes and costs nothing.

## How it works

```
 Phone (PWA)                                    Cloud
┌───────────────────────────────┐  online   ┌──────────────────────┐
│ App files stored on the device │ ────────▶ │ Apps Script (API)    │
│ Data in IndexedDB              │ ◀──────── │   ↕                  │
│ → works 100% offline           │ auto-sync │ Google Sheet         │
└───────────────────────────────┘           └──────────────────────┘
```

- Everything you add, edit or delete is saved on the phone immediately, with **no internet needed**.
- When you're **online**, the app pushes your changes to Google Sheets and pulls changes from your other devices. It syncs when the connection comes back, when you open the app, about 3 seconds after each change, and every 5 minutes.
- **On a new phone**, enter the same URL and sync key and all your data comes back.
- If two devices edit the same transaction while offline, **the most recent edit wins**.

The status button in the top-left corner shows the sync state:

| Status | Meaning |
|---|---|
| 💾 Local only | Sync isn't set up; data is only on this device |
| ☁️ Synced | The device and the Sheet match |
| ⏳ N pending / 📴 Offline · N pending | N changes haven't been uploaded yet; they'll be pushed when you're online |
| ⚠️ Sync error | Open Settings to see the error |

Tap the button to sync right away.

---

## Step 1. Create the sync server on Google Sheets

1. Go to https://sheets.new to create a new Sheet, and name it e.g. **"Personal Finance"**.
2. Open **Extensions → Apps Script**. Delete the sample code, paste the entire contents of `apps-script/Code.gs`, and click **Save**.
3. Select the **`setup`** function and click **▶ Run**. When Google asks for permission, choose **Review permissions → your account → Advanced → Go to … (unsafe) → Allow**.
   > The "unsafe" warning appears because you wrote this script yourself and Google hasn't verified it. It only accesses the Sheet it's attached to.
4. In the **Execution log**, **copy your SYNC KEY** (16 characters). If you lose it, run `showSyncKey` to see it again.
5. Choose **Deploy → New deployment → ⚙️ Web app** and set:
   - Execute as: **Me**
   - Who has access: **Anyone**
   > This must be "Anyone" because the app calls the API from outside Google. Your data is still protected: without the **sync key**, nobody can read or write it. Keep the key private, and run `rotateSyncKey` if you think it leaked.
6. Click **Deploy** and **copy the web app URL**. It looks like `https://script.google.com/macros/s/…/exec`.

## Step 2. Put the app online (free, one time)

The app needs an **https** address so Android lets you install it and run it offline. Choose **one** option:

**Option A: GitHub Pages (automatic deploys)**
1. Push this project to a **public** GitHub repository.
2. Go to **Settings → Pages → Build and deployment → Source** and choose **GitHub Actions**.
3. Every push to `main` deploys the app to `https://<username>.github.io/<repo>/`.

**Option B: Netlify Drop (no account setup, about 1 minute)**
1. Run `./scripts/bump-version.sh`.
2. Go to https://app.netlify.com/drop and **drag the whole `web` folder** onto the page.
3. You'll get an address like `https://random-name.netlify.app`. You can rename it under Site settings.

## Step 3. Install on your phone

**Android**
1. Open the app's address in **Chrome**.
2. Tap **⋮ → Install app** (or "Add to Home screen" → Install).

**iPhone**
1. Open the app's address in **Safari**.
2. Tap **Share → Add to Home Screen**.

Then open the app, go to **⚙️ Settings → Google Sheets sync**, paste the **URL** and **sync key**, and tap **Save & connect**. From now on the app works even in airplane mode.

> You can skip Step 1 if you don't need cloud sync. The app works fine with data stored only on the device; in that case, use **Export** regularly to back up.

## Android app: capture bank notifications automatically

1. On your Android phone, open https://github.com/williamdomm/personal-finance-pwa/releases/latest and download **personal-finance.apk**.
2. Open the file and allow installing from this source (Android shows a warning for apps outside Google Play; that's expected).
   - **"Blocked by Play Protect"**: in some countries (e.g. Vietnam, Thailand, India, Singapore) Google blocks downloaded apps that ask for notification access, because scam apps abuse it to read one-time passwords. Either install from a computer with `adb install personal-finance.apk` (USB debugging on; `brew install --cask android-platform-tools` on macOS), or turn off **Play Store → Profile → Play Protect → ⚙ → Scan apps with Play Protect**, install, and **turn it back on**.
3. Open **Finance → Settings → Bank notifications → Enable access**, then turn on **Finance** in the list.
   - **Android 13+:** if the switch is greyed out ("Restricted setting"), go to **Settings → Apps → Finance → ⋮ (top-right) → Allow restricted settings**, confirm, then try again. Android does this for every app installed from a file.
4. Some phones (Xiaomi, Oppo, Vivo, Samsung…) stop background apps to save battery. If notifications stop being captured, set **Battery → No restrictions** for Finance (and on Xiaomi also enable **Autostart**).

New bank notifications appear on the Home screen as **"N new transactions"**. Tap **Review**, check the category and tap **Add** (or **Add all**). Promotions and OTP messages are ignored.

> The web app and the Android app keep separate on-device data. Use Google Sheets sync (same URL + key) to keep them in step.

## Optional: AI for quick add

Short notes such as `phở 45k`, `grab 32k hôm qua` or `lương 25tr` work offline with no setup. For longer sentences (e.g. *"tối qua đi lẩu hết 650k, mình trả một nửa"*):

- **Android app on a supported phone:** open **Settings → AI quick add**. If *Gemini Nano* says *Model not downloaded*, tap **Download on-device model** (over Wi-Fi). After that it works offline.
- **Online AI (any device):**
  1. Create a free API key at https://aistudio.google.com/apikey.
  2. In Apps Script, open **Project Settings (⚙️) → Script properties → Add script property**, and set Name `GEMINI_API_KEY`, Value = your key.
  3. Run the `testGemini` function once to check it works.
  4. **Deploy → Manage deployments → ✏️ → Version: New version → Deploy**, so the web app picks up the new code.
  5. In the app, **Settings → AI quick add → Online** should show **Ready**.

> Google's free tier may use your prompts to improve its models (outside the UK/EU). The app only sends the sentence you typed plus your category and wallet names, never your transaction history.

## Moving to a new phone

- **Online:** install the app as in Step 3, then enter the same URL and sync key. All your data downloads.
- **Offline:** on the old phone choose **Settings → Export**, send the `.json` file to the new phone, then choose **Import**.

---

## Important notes

- **Don't clear Chrome's browsing data** for the app's site while you have unsynced changes, because that deletes the offline data. Make sure the status shows ☁️ Synced first.
- **The Google Sheet is a backup copy.** You can view, filter and build reports on it, but **edits made directly in the Sheet are not pushed back to your phones**. Edit in the app instead.
- The `updatedAt`, `syncedAt` and `Deleted` columns are used for syncing, so don't edit them. Deleted transactions stay in the Sheet with `Deleted = 1`; filter on `Deleted = 0` when building reports.
- **Updating the app:** deploys via GitHub Actions or Netlify + Git are versioned automatically. For manual deploys, run `./scripts/bump-version.sh` first, otherwise phones won't pick up the new version.
- **Updating the server:** after editing `Code.gs`, choose **Deploy → Manage deployments → ✏️ → Version: New version**. The URL stays the same.

## Troubleshooting

- **"Sorry, unable to open the file at this time"** usually happens when you're signed in to **several Google accounts** in Chrome while setting up Apps Script. Use a Chrome profile with only the Sheet owner's account.
- **"The server did not return valid data"**: check that the web app's *Who has access* is set to **Anyone**, and that you copied the URL ending in `/exec`.
- **"Wrong sync key"**: run `showSyncKey` in Apps Script and copy the key again.
