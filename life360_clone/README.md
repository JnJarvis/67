# life360_clone

Two-person Life360-style demo app for Android and Windows.

## Run

```bash
flutter pub get
flutter run
```

## Build

```bash
flutter build apk --release
flutter build windows --release
```

## Relay sync

The app can push and pull state from the optional relay server in [../backend](../backend).
If you need a public URL, start the relay locally and expose port 8080 with ngrok.

## Release

The repository root contains a GitHub Actions workflow that builds Android and Windows release artifacts on tag pushes.
