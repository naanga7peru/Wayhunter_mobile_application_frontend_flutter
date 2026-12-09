# Flutter Final Regression Report

## Baseline

- Initial full test count: 536
- Initial passed: 326
- Initial failed: 210
- Initial analyzer: zero issues
- Baseline log: `flutter-test-baseline.log`

## Profile Navigation Correction

Updated `test/foundation/app_navigation_test.dart` to match the redesigned Profile UI.
The test now verifies:

- Wallet is reachable from the `View Wallet` control and Back returns to My Profile.
- The redesigned Profile remains in the compact navigation shell.
- Invalid route handling remains covered.

Focused navigation suite result: 7/7 passed.

## Final Validation

- Final full test count: 536
- Final passed: 327
- Final failed: 209
- Final analyzer: zero issues
- Final log: `flutter-test-final.log`

## Remaining Failure Areas

The full suite still contains 209 failures across modules, with repeated clusters in:

- Active Trip lifecycle and manual recovery.
- AI Trip Planning.
- Friends and notification/profile shortcuts.
- Home dashboard and profile fixtures.
- Settings and startup auth gate behavior.
- Suggested trips and Traveller discovery.
- Trip planning.
- Game capture/play/screens.
- Hunter screens.
- UI preview and leaderboard navigation.
- Wallet/person2 layout and responsive behavior.

The remaining failures require focused per-module fixture and implementation investigation rather than a single shared UI change.

## Verification Limits

- Native Mapbox, GPS, camera, live weather, Gemini AI, authenticated media, and live backend behavior require emulator/device verification.
- No backend or Angular files were modified.
- No Git operations were performed.
- No SQL migrations or database operations were performed.
- No APK build or application restart was performed.
