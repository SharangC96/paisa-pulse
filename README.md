<p align="center">
  <img src="docs/images/banner.jpg" alt="Paisa Pulse — Offline-first SMS Expense Tracker for Android & iOS" width="100%" />
</p>

<h1 align="center">Paisa Pulse</h1>

<p align="center">
  <strong>Offline-first Flutter expense tracker</strong> for <strong>Android & iOS</strong> that reads Indian bank, credit card, and UPI SMS messages, smartly auto-tags expenses, excludes self-transfers & investments, and generates weekly/monthly insights — all stored locally on your device.
</p>

<p align="center">
  <a href="https://github.com/SharangC96/paisa-pulse/actions/workflows/android-release.yml">
    <img src="https://github.com/SharangC96/paisa-pulse/actions/workflows/android-release.yml/badge.svg" alt="Build & Publish Android APK" />
  </a>
  <img src="https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white" alt="Flutter 3.50" />
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20iOS-0F766E" alt="Android & iOS" />
  <img src="https://img.shields.io/badge/Storage-Local%20SQLite-059669" alt="Local SQLite" />
</p>

---

## App Preview

<p align="center">
  <img src="docs/images/screens.jpg" alt="Paisa Pulse Home Overview, Insights Analytics, and SMS Hub concept preview" width="100%" />
</p>
<p align="center"><em>Concept UI preview — Home Overview, Weekly/Monthly Insights, and SMS Hub (Android & iOS).</em></p>

## How It Works

<p align="center">
  <img src="docs/images/pipeline.jpg" alt="On-device SMS expense tracker pipeline diagram" width="100%" />
</p>

> **Privacy note:** All parsing, tagging, classification, and analytics run 100% locally on your device using app-sandboxed SQLite (`paisa_pulse.db`) — zero cloud servers, logins, or trackers. (Database-level SQLCipher encryption is not yet enabled.)

## Key Features

1. **SMS Detection (Bank, Credit Card & UPI)**
   - **Android:** Native Kotlin `MethodChannel` + `EventChannel` (`SmsBridge.kt` & `SmsReceiver.kt`) reads `content://sms/inbox` with incremental sync and listens for live incoming transaction SMS broadcasts.
   - **iOS:** Since Apple prohibits third-party apps from reading the SMS inbox directly, Paisa Pulse supports:
     - **Apple Shortcuts Automation** via custom URL scheme: `paisapulse://ingest?sender=Shortcut&body=<URL-encoded message>`
     - **Bulk Paste & Preview SMS Importer** inside the **SMS Hub** tab
   - Automatically skips **OTPs**, **promotional loan/offer spam** (including TRAI `-P` headers, offers containing amounts, and marketing links without settlement proof), **failed/declined alerts**, **bill due reminders**, and **upcoming auto-debit notices**.
   - Deterministic **SHA-256 deduplication fingerprint** prevents duplicate imports when re-scanning, and deleting an SMS transaction stores its fingerprint in `dismissed_fingerprints` so it **never comes back** on re-sync.

2. **Manual Expense & Income Entry**
   - Add, edit, or delete transactions across `Expense`, `Income`, `Self Transfer`, `Investment`, and `Refund`.
   - Live category suggestion as you type the merchant name.
   - Toggle **"Remember rule for future SMS"** to persist custom tagging rules.

3. **Smart Auto-Tagging Engine (Pluggable Classifier Chain)**
   - Runs a prioritized 3-tier pluggable `ClassifierChain` (`LearnedRulesClassifier` → `RuleTaxonomyClassifier` → `NaiveBayesModelClassifier`):
     1. **Your Learned Rules** (`merchant_rules`, highest priority — remembers manual edits)
     2. **Rule Taxonomy** (Food & Dining, Groceries, Transport & Fuel, Shopping, Bills & Utilities, Subscriptions, Health & Wellness, Travel & Stay, Rent & Housing, Entertainment, Education, Personal Care, Gifting)
     3. **Trained On-Device ML Fallback** (`assets/models/txn_classifier_v1.json` — ~183 KB sparse Multinomial Naive Bayes model across 14 categories trained via `ml/train_classifier.py`, zero native dependencies, `< 0.1 ms` inference on Pixel 7 & iOS; abstains when uncertain and can be toggled in **Settings → Smart Classifier Engine**)
   - Contextual behavioral tags (`#upi`, `#credit-card`, `#subscription`, `#delivery`, `#fuel`, `#gifting`, `#weekend`, `#late-night`, `#high-value`, `#small-ticket`, `#ml-tagged`).

4. **Smart Self-Transfer & Investment Exclusion**
   - **Investments** (Zerodha, Groww, Upstox, Angel One, Kuvera, Paytm Money, INDmoney, ICCL, BSE StAR MF, CAMS, KFintech, SIP, Mutual Funds, FD, RD, PPF, NPS, SGB, ETF, Digital Gold) are tracked separately under **Investments** and strictly **excluded from expense totals**.
   - **Self-Transfers** are detected via:
     - Explicit own-account keywords (`self transfer`, `linked account`, etc.)
     - Credit card bill payments (`CRED`, `Cheq`, `credit card bill payment`) to prevent double-counting CC spends + bill payment
     - Your saved **My Accounts** registry (bank last-4 digits, UPI VPAs, holder name aliases)
     - **Cross-account counterpart pair matching** (matches outgoing debit & incoming credit of the same amount across different accounts within 48 hours and links both legs)

5. **Stats — Weekly, Monthly & Interesting Insights**
   - Interactive `fl_chart` visualizations: daily/weekly spend bar chart, category donut chart, payment channel split bars, and 6-month trend.
   - Indian numbering format (`₹1,24,500`).
   - Behavioral insights:
     - Period-over-period delta (`-14% vs last month`)
     - Double-counting prevented & investment ratio
     - Projected month-end spend
     - Weekend vs weekday burn ratio
     - No-spend days & longest streak
     - Small-ticket creep (`< ₹300`) & late-night impulse spending (`10 PM – 4 AM`)
     - Detected recurring subscriptions & top merchants leaderboard

6. **Privacy-First Local SQLite**
   - Everything lives inside local SQLite (`paisa_pulse.db`) on your phone.
   - One-tap **CSV** and **JSON** export, plus **Import JSON Backup** (choose `.json` file or paste JSON) from Settings.

## Download / Publish Android APK (GitHub Actions)

The workflow [`.github/workflows/android-release.yml`](.github/workflows/android-release.yml) runs `flutter analyze` and `flutter test`, then builds **universal** and **split-per-ABI** (`arm64-v8a`, `armeabi-v7a`, `x86_64`) release APKs with `SHA256SUMS.txt`.

- **Every push / PR to `main`:** uploads APKs as a downloadable workflow artifact (`paisa-pulse-android-apks`).
- **Push a version tag (e.g. `v1.0.0`):** automatically creates a **GitHub Release** and attaches all APKs + checksums.
  ```bash
  git tag v1.0.0
  git push origin v1.0.0
  ```
- **Manual run (`workflow_dispatch`):** trigger from **Actions → Build & Publish Android APK → Run workflow**, with optional toggle to publish a GitHub Release.

### Optional Release Signing Secrets

By default, CI builds with the debug signing config so sideloading works immediately. To sign releases with your own keystore, add these repository secrets under **Settings → Secrets and variables → Actions**:

| Secret | Description |
| :--- | :--- |
| `ANDROID_KEYSTORE_BASE64` | Base64-encoded `.jks` keystore file |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password |
| `ANDROID_KEY_ALIAS` | Key alias inside the keystore |
| `ANDROID_KEY_PASSWORD` | Key password |

`android/app/build.gradle.kts` automatically picks up the generated `android/key.properties` when these secrets are present.

## Project Structure

```text
lib/
├── data/
│   └── database_helper.dart          # SQLite schema, dedupe, CRUD, CSV/JSON export
├── models/
│   ├── analytics_models.dart         # Weekly/monthly stats & insight types
│   ├── merchant_rule.dart            # User-learned auto-tag rules
│   ├── raw_sms.dart                  # SMS ingestion & preview models
│   ├── transaction.dart              # ExpenseTransaction & enums
│   └── user_account.dart             # Own bank accounts / VPAs / aliases
├── services/
│   ├── analytics_service.dart        # Stats, trends, recurring & insight engine
│   ├── format_utils.dart             # en_IN currency & date formatting
│   ├── sample_data.dart              # Realistic Indian bank/UPI demo SMS pack
│   ├── smart_tagger.dart             # Rule + taxonomy + contextual tagging
│   ├── sms_bridge.dart               # Android Method/EventChannel & iOS deep link
│   ├── sms_parser.dart               # Bank/CC/UPI SMS parser & spam filter
│   ├── transaction_pipeline.dart     # End-to-end parse -> detect -> tag -> pair
│   └── transfer_investment_detector.dart
├── state/
│   └── app_controller.dart           # ChangeNotifier app store
└── ui/
    ├── screens/                      # Overview, Ledger, Insights, SMS Hub, Settings
    ├── theme/                        # Material 3 light & dark themes
    └── widgets/                      # Badges, tiles, Add/Edit bottom sheet

android/app/src/main/kotlin/com/sharang/paisapulse/paisa_pulse/
├── MainActivity.kt                   # Platform channel registration & permissions
├── SmsBridge.kt                      # Inbox scanner & pending SMS queue
└── SmsReceiver.kt                    # Live incoming SMS BroadcastReceiver

ios/Runner/
├── AppDelegate.swift                 # DeepLinkBridge channel handler
├── SceneDelegate.swift               # Scene URL context forwarding
└── Info.plist                        # paisapulse:// custom URL scheme

docs/images/
├── banner.jpg                        # README hero banner
├── screens.jpg                       # App UI concept showcase
└── pipeline.jpg                      # On-device SMS pipeline diagram

.github/workflows/
└── android-release.yml               # CI + Android APK build & GitHub Release publisher
```

## Getting Started

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

To try all parsing, smart tagging, investment exclusion, and transfer pairing features immediately (on emulator, simulator, or iOS without SMS), open the app and tap **Load Demo SMS**.

## iOS Shortcuts Setup (Auto-Import Bank SMS)

1. Open **Shortcuts** → **Automation** → **+** → **Message**.
2. Set **Message Contains** to keywords like `debited`, `credited`, or `spent`.
3. Select **Run Immediately**.
4. Add action **URL Encode** on *Shortcut Input*.
5. Add action **Open URL** with:
   ```text
   paisapulse://ingest?sender=Shortcut&body=[URL Encoded Text]
   ```

## License

MIT
