# ANPR Mobile

The Flutter application for the ANPR System. It allows a user to capture or import vehicle images and manage locally stored license-plate records and their detection history.

> **Status:** The mobile capture and local-management workflow is implemented. The Python recognition API is not integrated yet. The debug-only `ABC1D23` simulation is for workflow testing and must not be treated as a real recognition result.

## Features

### Implemented

- Android camera preview using the rear camera when available.
- Still-image capture.
- Flashlight toggle when supported by the device.
- Image import from the gallery.
- Image preview before recognition.
- Local SQLite database.
- One plate record per normalized plate value.
- Multiple detection records associated with the same plate.
- Private app-storage folders for captured images.
- Plate search and detection count.
- Plate details and capture history.
- Plate deletion, including related database records and stored image files.
- Debug-only simulated recognition for testing the local workflow.

### Not implemented yet

- Real OCR or plate detection inside the mobile application.
- Connection to the Python FastAPI backend.
- Automatic continuous scanning from camera frames.
- Manual correction and confirmation of OCR output.
- Production API error handling, retry, and timeout policy.
- Automated widget and integration test coverage for all screens.

## Technology stack

- Flutter and Dart
- `camera` — camera preview and image capture
- `image_picker` — gallery image selection
- `path_provider` — app-private storage directories
- `sqflite` — local SQLite database
- `path` — filesystem path handling
- `http` — planned HTTP communication with the Python API

Run `flutter pub get` to install the dependency versions recorded in `pubspec.lock`.

## Requirements

- Flutter SDK on the stable channel
- Dart SDK provided by Flutter
- Android SDK and platform tools
- Android device with USB debugging or an Android emulator
- Git

The project is currently configured for Android. Other platforms are not part of the initial delivery target.

## Setup

From the repository root:

```bash
cd flutter_app
flutter pub get
```

Check the local development environment:

```bash
flutter doctor -v
flutter devices
```

Run static analysis:

```bash
flutter analyze
```

Run the application on a connected device or emulator:

```bash
flutter run
```

Run tests:

```bash
flutter test
```

Format the Dart source code:

```bash
dart format lib
```

Before opening a pull request, verify formatting without changing files and run the analyzer and tests:

```bash
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

## Project structure

```text
flutter_app/
├── android/
├── lib/
│   ├── main.dart
│   ├── models/
│   │   ├── detection.dart
│   │   └── plate.dart
│   ├── screens/
│   │   ├── camera_screen.dart
│   │   ├── home_screen.dart
│   │   ├── image_review_screen.dart
│   │   ├── plate_details_screen.dart
│   │   └── plates_screen.dart
│   ├── services/
│   │   ├── database_service.dart
│   │   ├── image_storage_service.dart
│   │   └── plate_repository.dart
│   └── widgets/
│       └── camera_overlay.dart
├── test/
├── pubspec.yaml
├── pubspec.lock
└── README.md
```

## Application flow

```text
Home
 ├── Open camera
 │    └── Capture image
 │         └── Image preview
 │              └── Recognition (API integration pending)
 │
 └── Import image
      └── Image preview
           └── Recognition (API integration pending)

Plates
 ├── Search saved plates
 ├── Open plate details
 │    └── Browse detection history
 └── Delete plate and associated detections/images
```

## Local data model

The application uses two SQLite tables.

### `plates`

| Column | Type | Description |
|---|---|---|
| `id` | INTEGER | Primary key |
| `plate` | TEXT | Normalized plate text; unique |
| `first_seen` | TEXT | Timestamp of the first stored detection |
| `last_seen` | TEXT | Timestamp of the latest stored detection |

### `detections`

| Column | Type | Description |
|---|---|---|
| `id` | INTEGER | Primary key |
| `plate_id` | INTEGER | Foreign key to `plates.id` |
| `image_path` | TEXT | Path to the stored image |
| `confidence` | REAL | Recognition confidence between `0.0` and `1.0` |
| `source` | TEXT | Capture source, currently `Camera` or `Galeria` |
| `captured_at` | TEXT | Detection timestamp |

A plate can have many detection records. The number of detections and the latest image are queried from the `detections` table; they are not duplicated as stored columns in `plates`.

Images are stored in the application's private documents directory under:

```text
<application-documents>/anpr/plates/<PLATE>/<PLATE>_<timestamp>.<extension>
```

The database stores image paths, not image bytes. Deleting a plate removes its database record, related detections, and the associated image files. If the operating system removes app-private files or the application is uninstalled, local records and images may be lost.

## Plate format validation

The current validation accepts the structure used by Brazilian legacy and Mercosur plates:

- Legacy example: `ABC1234`
- Mercosur example: `ABC1D23`

The current regular expression is a structural check only. It does not verify that a plate is registered, legally valid, or associated with a specific vehicle. OCR results must be confirmed when confidence is low or the characters are ambiguous.

## Debug-only recognition simulation

While the backend is under development, the image review screen provides a debug-only action that registers the sample plate `ABC1D23` with a sample confidence value. This is only a test fixture for verifying:

- Image persistence.
- SQLite insertion.
- Duplicate plate grouping.
- Detection history.
- Plate deletion.

Do not use this simulation as a real recognition feature. Remove or replace it when the API integration is completed.

## Camera and image handling

- Camera access can be denied by the user or unavailable on a device. The application should show a useful error and allow retry.
- Flashlight support depends on the camera hardware.
- Camera resources must be released when the application becomes inactive and reinitialized when it resumes.
- Images returned by the gallery picker may be temporary cache files. Copy an image to the app's persistent storage only after the recognition result has been accepted for saving.
- Test camera and gallery behavior on a physical Android device, not only an emulator.

See the official package documentation:

- [`camera`](https://pub.dev/packages/camera)
- [`image_picker`](https://pub.dev/packages/image_picker)
- [`path_provider`](https://pub.dev/packages/path_provider)
- [`sqflite`](https://pub.dev/packages/sqflite)

## Backend integration

The API client is not connected yet. Before implementing it, coordinate with the backend owner and document the approved contract in the repository's `docs/api-contract.md`.

The contract must specify the endpoint, HTTP method, multipart field name, accepted image formats, response schema, confidence range, multiple-detection behavior, error format, and local-development base URL.

Do not hard-code a teammate's computer IP address or production URL. Use a centralized configuration value for the API base URL, with separate local and production settings when required.

## Troubleshooting

### Flutter reports dependency issues

```bash
flutter clean
flutter pub get
```

### No Android device is listed

```bash
flutter devices
flutter doctor -v
```

Check USB debugging, the device authorization prompt, USB drivers, and Android SDK platform tools.

### Camera cannot be initialized

- Confirm that the device has a working camera.
- Check whether camera access was denied in Android settings.
- Close other applications that may be using the camera.
- Reopen the app and retry.
- Test on a physical device if using an emulator.

### Analyzer reports formatting or static-analysis issues

```bash
dart format lib
flutter analyze
```

## Development conventions

Follow the repository-wide standards in [`../README.md`](../README.md) and [`../CONTRIBUTING.md`](../CONTRIBUTING.md).

For Flutter changes:

- Use English for file names, identifiers, comments, commit messages, and documentation.
- Keep screens focused on presentation and user interaction.
- Put database, filesystem, and HTTP operations in services/repositories.
- Keep data structures in `models/`.
- Avoid duplicating database or file-storage logic inside widgets.
- Add tests for validation, persistence, duplicate grouping, and deletion behavior.
- Run formatting, `flutter analyze`, and `flutter test` before opening a pull request.

## Privacy

Plate images and timestamps must be handled carefully. Use only images the project is authorized to process. Do not commit real plate photographs, local database files, or identifiable sample data to Git. Keep stored images in app-private storage and provide a deletion path. Review the project's privacy and data-retention requirements before any real-world deployment.
## Recognition API and plate overlay

The Flutter client sends JPEG, PNG, or WebP images to `POST /v1/recognitions` using the multipart field `image`. The API returns normalized `bbox` coordinates for each detected plate. The app draws a green rectangle only when a detection with valid bounding-box coordinates is returned; there is no permanent centered green frame. In continuous mode, the overlay represents the most recently analyzed camera capture, so it can lag behind the live preview while the request is processed.

For local Android testing, start the API on the computer with `--host 0.0.0.0`, then run Flutter with `--dart-define=API_BASE_URL=http://<COMPUTER-IP>:8000`. Keep the phone and computer on the same trusted Wi-Fi network.
