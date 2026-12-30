# Lunatech Bulk SMS (iOS Auto-Reminder App)

A responsive native SwiftUI iOS app built from `SMS sender.html` for sending bulk SMS via the **Dialog e-SMS API** (`VcareINVEST`), with scheduled one-time and recurring reminders (**Once**, **Every Day**, **Every Week**, **Every Month**, **Every Year**).

## Features

- **Send SMS (Bulk)**: Same fields & workflow as `SMS sender.html` — locked Sender Mask (`VcareINVEST`), comma-separated recipient numbers, message content, **Send All Messages**, and live status log.
- **Scheduled Auto-Reminders**: Create, edit, enable/disable, and delete SMS reminders with Date, Time, and Recurrence (`Once`, `Daily`, `Weekly`, `Monthly`, `Yearly`).
- **Actionable Notifications**: Fires a local notification at the scheduled time with a **Send SMS Now** button.
- **Auto-Dispatch**: Automatically sends due/overdue reminders via Dialog e-SMS when you tap the notification, open the app, or when iOS triggers a background refresh (`BGAppRefreshTask`), then advances repeating schedules.
- **Responsive UI**: Adapts cleanly to all iPhone sizes (SE to Pro Max) and iPad (portrait & landscape) with Dark/Light Mode and Dynamic Type support.
- **Secure API Key Storage**: Stored in the iOS Keychain (never hardcoded in git).

## Building Without a Mac (GitHub Actions)

Every push to `main` triggers `.github/workflows/ios-build.yml` on `macos-latest`:

1. Installs `xcodegen`
2. Generates `LunatechSMS.xcodeproj` from `project.yml`
3. Builds the unsigned Release iOS app
4. Packages and uploads `LunatechSMS-iOS-IPA` (`LunatechSMS.ipa`) as a downloadable artifact

To download:
1. Open the **Actions** tab in your GitHub repository.
2. Click the latest **Build iOS App** run.
3. Download **LunatechSMS-iOS-IPA** and unzip to get `LunatechSMS.ipa`.
4. Install on your iPhone using **Sideloadly**, **AltStore**, or **TrollStore**.

## Configuring the Dialog e-SMS API Key

- **Option A (recommended)**: Open the **Settings** tab inside the app on your iPhone, paste your `esmsqk` API key, and tap **Save Credentials**. It is saved in the iOS Keychain.
- **Option B (pre-fill at build time)**: In GitHub → **Settings** → **Secrets and variables** → **Actions**, add a repository secret named `ESMS_API_KEY` with your `esmsqk` value.

## Note on iOS Background Execution

Apple does not allow third-party apps to run exact silent timers when fully closed. At the scheduled time, this app delivers a local notification with a **Send SMS Now** button; tapping it (or opening the app / iOS background refresh) dispatches the SMS immediately via Dialog e-SMS.
