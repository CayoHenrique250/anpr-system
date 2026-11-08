# Contributing

Thank you for contributing to the ANPR System. These guidelines keep changes consistent across the Flutter application, Python modules, and documentation.

## 1. Before starting

1. Read the root `README.md` and the README for the module you will change.
2. Search existing GitHub Issues and Pull Requests before creating new work.
3. Create or select an issue for substantial changes.
4. Confirm cross-module contracts with the responsible teammate before changing shared interfaces.

## 2. Create a branch

Start from an up-to-date `main` branch:

```bash
git switch main
git pull origin main
git switch -c feature/<area>-<short-description>
```

Use the branch naming rules in the root README. Do not work directly on `main`.

## 3. Make focused commits

Follow Conventional Commits:

```text
<type>(<scope>): <short description>
```

Examples:

```text
feat(flutter): add plate search
fix(database): preserve detection history on refresh
test(ocr): add blurred plate samples
docs: add local development instructions
```

Do not mix unrelated refactoring, features, and formatting changes in one commit.

## 4. Validate your changes

For Flutter changes:

```bash
cd flutter_app
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

For Python changes, follow the commands documented by the relevant Python module. If the module does not yet document them, add the missing setup and validation instructions as part of the change.

Also perform manual tests when a change affects a physical device, camera lifecycle, image storage, or network communication.

## 5. Open a pull request

1. Push your branch.
2. Open a pull request into `main`.
3. Use an English title.
4. Link the related issue.
5. Complete the pull request template.
6. Include test results and screenshots for user-interface changes.
7. Request a review from at least one teammate.
8. Address review feedback before merging.

Prefer squash merging. The final squash commit should follow Conventional Commits.

## 6. Keep the repository safe

Never commit secrets, `.env` files, API tokens, private keys, local SQLite files, personal data, unapproved photographs, or large model/dataset files without an explicit team decision. Use placeholders in examples and remove sensitive information from logs and screenshots.

## 7. Documentation

Update the relevant README or documentation whenever setup steps, module responsibilities, API contracts, data structures, or user-visible behavior change. Write all repository documentation in English.
