# iOS Files folder picker: Build 186 diagnostic candidate

Build 184 freezes after the system picker opens and before selection on a clean iPhone install with both signers. Build 185 waits until Flutter's option sheet finishes dismissing; its tests passed, but the same device freeze persisted. The same folder opens normally in standalone Files. This narrows the symptom to the embedded picker or its setup; it does not yet distinguish Mornye, UIKit, or File Provider behavior.

## Controlled change

Keep the Build 185 timing change. Remove only the explicit initial Documents URL from UIKit's directory picker, returning to UIKit's default starting location. Preserve opening in place, all security-scoped bookmark behavior, the shared Flutter engine, scene lifecycle, File Sharing, artwork and playback. No app files, backups or library content are modified. The previously addressed Recents symptom can return with this variant; Recents is not a folder, so tap Browse to select a folder if it is shown.

## Verification

Repeat the existing automated regressions and unsigned IPA integrity checks. CI cannot verify the physical iPhone hang. On the device, confirm whether the picker responds to Browse, Cancel, reopen and a disposable local folder before importing real music. If the freeze remains, do not try another blind code change: capture an on-device hang report for the app or native Files service, or do a same-device control with stock 5.5.5 / Build 182 if one is already available. Inspect the active call stack before proposing a fix.
