# SafeRoute

SafeRoute is a Flutter safety app built around route awareness, emergency response, and community reporting. It combines maps, location services, Firebase-backed data, and background monitoring tools to help users travel with more context and faster access to help when something goes wrong.

## Short project blurb

SafeRoute is a mobile safety companion that combines route guidance, emergency SOS features, disaster alerts, and community-sourced safety signals in one Flutter app.

## Core features

- route viewing with Google Maps and directions support
- community safety ratings for locations
- safe checkpoint discovery
- emergency contact flows
- SOS support through device actions and background monitoring
- disaster alert awareness using GDACS data
- Firebase-backed auth, storage, and Firestore data

## Stack

- Flutter
- Dart
- Firebase Auth
- Cloud Firestore
- Firebase Storage
- Google Maps Platform
- OpenWeatherMap

## Local setup

```bash
flutter pub get
flutter run
```

## Local secrets and config

This repository has been cleaned so that service keys and generated runtime config are no longer meant to live in tracked source.

### Google Maps and OpenWeather keys

The app reads its local API keys from:

- `lib/core/constants/api_keys.local.dart`
- `web/google_maps_api.local.js`
- `android/local.properties`

Tracked example file:

- `lib/core/constants/api_keys.example.dart`

Android local property needed for native maps:

```properties
GOOGLE_MAPS_API_KEY=your_google_maps_key
```

### Firebase config

Firebase runtime config is expected from local machine files, not from tracked source.

Local-only files:

- `lib/firebase_options.local.dart`
- `android/app/google-services.json`

If you need to regenerate them, use FlutterFire or download the platform config from the Firebase project tied to this app.

## Repo cleanup notes

The following were intentionally removed from version control:

- hardcoded Google Maps key usage in tracked source
- hardcoded OpenWeather key usage in tracked source
- tracked `google-services.json`
- generated APK output
- temporary browser run logs
- build logs and error dumps
- headless browser profile folders
- transient build output

## Project structure

```text
lib/
|-- core/
|   |-- constants/
|   |-- services/
|   `-- theme/
|-- features/
|-- router/
|-- firebase_options.dart
`-- main.dart
```

## Notes

- This repo is set up for local development, not turnkey public deployment.
- Firebase client config and API files now live outside tracked source where practical.
- If you clone this repo onto a new machine, you will need to recreate the local config files before the app can run fully.

## License

MIT License. See [LICENSE](./LICENSE).
