# iOS Files folder picker: Build 185 diagnostic candidate

## Observed on iPhone

On a clean installation of 5.5.5 Build 184, the system Files chooser opens but stops responding before a folder is selected. Feather and Signulous both reproduced it. This timing rules out scan startup and the app's post-selection bookmark callback for this report. It does not identify which process or thread is stuck.

## Source comparison

- Build 182 (5.5.0, c72c1b05) and Build 184 (5.5.5, 4bbed899) use the same native UIDocumentPicker, foreground-scene window lookup, shared Flutter engine, scene delegate, and native selection/cancel callbacks. Neither changed File Sharing or opening documents in place.
- Both versions carry upstream 4b3f05b0, which opens on the app's Documents folder rather than returning to Recents. That is an older symptom (Open button did nothing), not the observed freeze. Keep its fix.
- The Builds use the same Xcode 27.1 but Flutter went from 3.50.1 to 3.50.3. Several UI and native dependencies changed. The app uses its own Flutter method channel for directory selection, not the file_picker Dart package for this entry point; its version bump is not direct evidence.
- There is a timing gap we can demonstrate without personal data or a real phone: Library's option-sheet result is delivered as soon as the route pops, before the route finishes exiting. Setup and Files settings used an elapsed-time estimate (250 ms) instead of waiting for route removal. An older upstream fix, 95e755e5, explicitly addressed overlap when opening the picker from a sheet. This is a candidate, not proof of the device freeze.

## Single-change experiment

Wait for the actual route dismissal before invoking the same Files picker from Library, setup, or Files settings. Keep the picker starting location and all of its access behavior. Artwork, playback, library scanning, entitlements, and backup data are unchanged. The regression in test/ios_library_folder_sheet_test.dart verifies the bridge is not called during dismissal, then checks the returned bookmark; it also covers cancel, errors, and the app Documents bypass.

## Verification

1. Run the focused regression in both themes and the existing 184 artwork/playback/storage checks, then verify the unsigned IPA.
2. On the same iOS version and signer, compare the first opening of Files in 182, 184, and 185; use an empty scratch folder, then cancel and reopen. No library restore or edits are required. Try from Library and from setup/Files settings as applicable.
3. If 185 still hangs before touch input works, get a device hang sample/sysdiagnose timestamp for Runner and Files/File Provider and compare stock 5.5.5 to 184 on the same OS. Do not reset Files providers or revert the Flutter pin blindly. Compare presenting a self-contained local picker without initial directory only as a separate experiment, since removing that hint can revive the Recents issue.
