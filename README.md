# ANPR System

An Automatic Number Plate Recognition (ANPR) system designed to detect vehicle license plates in images, extract their text, and let users manage captured plate records through an Android application.

> **Project status:** In development. The Flutter application currently supports camera capture, gallery import, local image storage, and local plate-history management. The Python recognition pipeline and API integration are still being developed.

## Project goals

- Detect vehicle license plates in still images.
- Process plate regions and extract characters using OCR.
- Support Brazilian legacy and Mercosur plate formats.
- Provide a Flutter application for camera capture and gallery import.
- Store plate records and their capture history locally on the device.
- Avoid duplicate plate records while preserving separate detection events.
- Connect the application to a Python API for recognition.

The system identifies text visible on a plate. It does **not** identify vehicle owners, query government registries, or establish legal ownership of a vehicle.

## Main components

| Component | Planned technology | Responsibility | Status |
|---|---|---|---|
| Mobile application | Flutter / Dart | Camera, gallery, user interface, local records | In progress |
| Plate detector | Python / YOLO | Locate plate regions in images | In development |
| Image processing | Python / OpenCV | Crop, correct, and enhance plate images | In development |
| Text recognition | Python / PaddleOCR (initial candidate) | Extract letters and numbers | In development |
| Backend API | Python / FastAPI | Receive images and return recognition results | In development |
| Local persistence | SQLite | Store plates and detection history | Implemented in Flutter |
| Image storage | App-private device storage | Store captured plate images | Implemented in Flutter |

Technology choices for the Python pipeline may change after comparative tests. Any change must be documented in the relevant module README and reviewed by the team.

## Architecture

The intended recognition flow is:

```text
Flutter application
       |
       | image upload (HTTP)
       v
Python API (FastAPI)
       |
       v
Plate detector (YOLO or selected detector)
       |
       v
Image processing (OpenCV)
       |
       v
OCR (PaddleOCR or selected OCR engine)
       |
       v
Plate-format validation
       |
       v
JSON recognition response
       |
       v
Flutter confirmation and local persistence
```

The initial mobile version stores the database and photographs locally. A remote database or cloud image storage is out of scope unless the team explicitly agrees to add synchronization.

## Repository structure

The repository is organized by component. Python folders may be added as their owners deliver the modules.

```text
anpr-system/
├── .github/
│   ├── ISSUE_TEMPLATE/
│   └── PULL_REQUEST_TEMPLATE.md
├── docs/
├── flutter_app/
│   ├── lib/
│   ├── test/
│   ├── pubspec.yaml
│   └── README.md
├── python/
│   ├── detector/              
│   ├── ocr/                  
│   └── api/                  
├── CONTRIBUTING.md
└── README.md
```

## Getting started

### Requirements

- Git
- Flutter SDK on the stable channel
- Android SDK and an Android device or emulator
- Visual Studio Code or another Flutter-compatible IDE

### Run the Flutter application

From the repository root:

```bash
cd flutter_app
flutter pub get
flutter analyze
flutter run
```

For more detailed mobile setup, implemented features, and troubleshooting, see [`flutter_app/README.md`](flutter_app/README.md).

### Python components

The Python environment and setup instructions will be documented in the README files inside `python/detector`, `python/ocr`, and `python/api` when those modules are integrated. Do not install or pin Python dependencies in the repository root until the team has agreed on the backend environment and dependency-management strategy.

## Current Flutter capabilities

- Camera preview and still-image capture.
- Flashlight toggle, when supported by the device.
- Image selection from the device gallery.
- Image preview before processing.
- Local SQLite database with `plates` and `detections` tables.
- Grouping multiple detection events under one plate record.
- App-private storage for captured images.
- Plate search, details, capture history, and deletion.
- Debug-only simulated recognition using the sample plate `ABC1D23`.

The simulated recognition is only for testing the mobile workflow. It is not an OCR result. The real recognition button is not connected to the Python API yet.

## API integration agreement

The mobile and backend developers must agree on the API contract before implementing the production integration. Record the final contract in `docs/api-contract.md` and include:

- Base URL configuration for local development and production.
- Endpoint path and HTTP method.
- Multipart field name used to upload the image.
- Supported image formats and maximum upload size.
- Response fields, data types, and confidence-score range.
- How multiple plate detections are represented.
- Error response format and HTTP status codes.
- Behavior when no plate is detected or when OCR confidence is low.

A proposed endpoint is `POST /v1/recognitions`, but it is **not a finalized contract** until the Flutter and API owners approve it together. Do not hard-code a development machine's LAN IP address in source code.

## Team responsibilities

| Role | Main responsibility | Expected deliverable |
|---|---|---|
| Anna Clara | Plate detection | Tested detector and inference interface |
| Amaya | Image processing and OCR | Processing pipeline, OCR interface, and validation |
| Suzana | Backend and integration | FastAPI service and documented API contract |
| Cayo | Flutter application | Mobile UI, camera, gallery, local database, and API client |

Each contributor should keep their module independently runnable or testable and document setup instructions in that module's README.

## Collaboration standards

All repository-facing text must be written in **English**, including branch names, commit messages, issue titles, pull request titles, documentation, and code comments. Keep names descriptive and consistent.

### Branch strategy

- `main` is the stable integration branch.
- Do not commit directly to `main`.
- Create a short-lived branch for every feature, bug fix, test change, or documentation change.
- Use lowercase kebab-case names.

Branch naming patterns:

```text
feature/<area>-<short-description>
fix/<area>-<short-description>
docs/<short-description>
test/<area>-<short-description>
refactor/<area>-<short-description>
chore/<short-description>
```

Examples:

```text
feature/flutter-camera-gallery
feature/python-plate-detector
feature/api-recognition-endpoint
fix/flutter-camera-lifecycle
docs/api-contract
test/flutter-database
```

Do not include spaces, usernames, dates, or issue descriptions in branch names. Delete merged branches when they are no longer needed.

### Commit messages

Use the [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) format:

```text
<type>(<scope>): <short description>
```

Use these types:

| Type | When to use it |
|---|---|
| `feat` | Add a feature |
| `fix` | Fix a bug |
| `docs` | Add or update documentation |
| `refactor` | Restructure code without changing behavior |
| `test` | Add or update tests |
| `chore` | Maintenance tasks and tooling |
| `perf` | Improve performance |
| `build` | Change build configuration or dependencies |
| `ci` | Change continuous-integration configuration |

Recommended scopes include `flutter`, `detector`, `ocr`, `api`, `database`, `docs`, and `ci`.

Examples:

```text
feat(flutter): add gallery image import
fix(flutter): handle camera initialization failure
test(database): cover duplicate plate detections
docs: document repository contribution standards
refactor(api): separate recognition service from routes
chore: update development dependencies
```

Rules:

- Write the description in English.
- Use the imperative mood (for example, `add`, `fix`, `document`).
- Keep the subject concise and do not end it with a period.
- Keep each commit focused on one logical change.
- Do not include generated files, local databases, private images, model weights, secrets, or machine-specific configuration.

### Issues

Create an issue before starting substantial work. Search existing issues first to avoid duplicates.

Use these title prefixes:

```text
[FEATURE] Add continuous plate scanning
[BUG] Camera preview does not resume
[TASK] Prepare OCR evaluation dataset
[DOCS] Document the API response schema
```

Every issue should include:

- A clear problem or goal.
- The affected component (`flutter`, `detector`, `ocr`, `api`, or `docs`).
- Reproduction steps for bugs, or acceptance criteria for features.
- Expected and actual behavior when reporting a bug.
- Screenshots, logs, or sample data when relevant (remove sensitive information).
- A priority agreed by the team.

Suggested labels:

| Label | Meaning |
|---|---|
| `type: feature` | New functionality |
| `type: bug` | Defect or unexpected behavior |
| `type: task` | Engineering or research task |
| `type: docs` | Documentation work |
| `area: flutter` | Mobile application |
| `area: detector` | Plate detection |
| `area: ocr` | Image processing and OCR |
| `area: api` | Backend API |
| `area: database` | Persistence and storage |
| `priority: high` | Blocks work or breaks a core flow |
| `priority: medium` | Important, but has a workaround |
| `priority: low` | Minor improvement |
| `status: blocked` | Waiting for an external dependency or decision |

### Pull requests

- Open pull requests from a working branch into `main`.
- Use a concise English title with the same prefixes as commits where applicable, such as `feat(flutter): add local plate history`.
- Link the related issue (for example, `Closes #24`).
- Explain what changed and why.
- List the commands and manual tests performed.
- Attach screenshots or a short recording for UI changes.
- Update documentation when behavior, setup, or API contracts change.
- Request at least one teammate to review the changes.
- Resolve review comments and ensure checks pass before merging.
- Prefer squash merging to keep the history focused; retain the Conventional Commit format in the final commit title.

### Code quality and testing

Before opening a Flutter pull request, run:

```bash
cd flutter_app
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

For Python modules, each module owner must document the formatter, linter, test command, and supported Python version in that module's README. The team should standardize these tools when the backend structure is integrated.

Add tests for business logic, especially plate normalization, format validation, duplicate grouping, database insertion, and deletion. Manual device tests are still required for camera permissions, camera lifecycle, flash support, and image selection.

### Definition of done

A change is ready to merge when:

- Its acceptance criteria are met.
- The relevant tests pass.
- Formatting and static analysis pass for the affected module.
- Documentation is updated where necessary.
- No secrets, personal data, local databases, or unapproved images are committed.
- At least one teammate has reviewed and approved the pull request.

## Privacy and data handling

License plate images and capture timestamps may be sensitive depending on context and how they can be associated with individuals. Use only images the team is authorized to process. Keep development datasets controlled, avoid publishing identifiable sample images without permission, restrict access to stored records, and provide a deletion mechanism. Define the project's purpose, retention period, access controls, and legal basis before any real-world deployment. Assess applicable privacy requirements, including Brazil's LGPD, with the responsible institution or project supervisor.

## Security and repository hygiene

Never commit:

- `.env` files, API tokens, passwords, or private keys.
- Real personal data or unapproved license plate photographs.
- Local SQLite database files.
- Temporary build outputs or IDE-specific state.
- Large model weights or datasets unless the team has explicitly approved a versioned storage approach.

Use environment-specific configuration for API base URLs. Keep local development settings out of tracked source files.
