# Weekly Check-In (`checkin_track`)

Cross-platform **Android & iOS** Flutter application for couples' weekly check-ins, featuring platform-adaptive UI (Cupertino on iOS, Material 3 on Android), two-device pair sync via Supabase, and native Home Screen Widgets showing the current user's **Weekly Focus** and **Tasks** (`0–10` completion ratings).

## Features
- **Four Weekly Check-In Pillars**:
  1. **Gratitude** towards each other
  2. **Weekly Focus** (non-task intention, `0–10` completion rating + completion toggle)
  3. **Weekly Tasks** (per-partner checklist, each with `0–10` completion rating + completion toggle)
  4. **Something Fun Together** (shared couple activity + completion toggle)
- **Home Screen Widgets**:
  - Displays **only the current device owner's Weekly Focus and Tasks** (falling back to the latest recorded week on Monday morning until the new week's check-in is published).
  - **Android**: Native Kotlin `CheckInWidgetProvider` (`AppWidgetProvider` + `RemoteViews`).
  - **iOS**: Native SwiftUI `WidgetKit` extension (`systemMedium` & `systemLarge`) backed by App Group `group.com.checkintrack.app`.
- **Offline-First + Optional Supabase Pair Sync**:
  - Works out of the box locally via `SharedPreferences`.
  - When Supabase credentials are supplied, supports anonymous sign-in + 6-character pair code (`spaces` + `weekly_checkins` Realtime sync).

## Running the App

### Local Offline-First Mode
```bash
flutter pub get
flutter run
```

### With Two-Device Supabase Cloud Sync
1. Run [`supabase/schema.sql`](supabase/schema.sql) in your Supabase SQL Editor, and enable **Anonymous Sign-Ins** under **Authentication → Providers** in the Supabase dashboard.
2. Launch or build with `--dart-define`:
```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_SUPABASE_PUBLISHABLE_KEY
```

## Native Home Screen Widget Setup

### Android
Already wired in [`AndroidManifest.xml`](android/app/src/main/AndroidManifest.xml) via [`CheckInWidgetProvider.kt`](android/app/src/main/kotlin/com/checkintrack/checkin_track/CheckInWidgetProvider.kt) and [`checkin_widget.xml`](android/app/src/main/res/layout/checkin_widget.xml). Long-press the Android home screen → **Widgets** → **Weekly Check-In** (or tap **Pin Widget** in-app on Android 8.0+).

### iOS (macOS / Xcode)
[`Runner.xcodeproj`](ios/Runner.xcodeproj/project.pbxproj) already includes the `CheckInWidgetExtension` target, `Embed App Extensions` build phase, and `group.com.checkintrack.app` App Group entitlements ([`Runner.entitlements`](ios/Runner/Runner.entitlements) and [`CheckInWidget.entitlements`](ios/CheckInWidget/CheckInWidget.entitlements)):
1. Open `ios/Runner.xcworkspace` in Xcode on macOS.
2. Select your Apple Developer Team under **Signing & Capabilities** for both `Runner` and `CheckInWidgetExtension`.
3. Build & run (`flutter run` or Xcode); long-press the iOS Home Screen → **+** → **Weekly Check-In**.

## Verification
```bash
flutter analyze
flutter test
```
