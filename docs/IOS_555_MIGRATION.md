# Mornye 5.5.5 custom iOS test build 184

- Official base: [v5.5.5](https://github.com/mornyeapp/Mornye/releases/tag/v5.5.5), commit `e01686b8fe5e2bb1d50d3710b1934c5474de58a0`.
- Tested fallback: `fix/v5.5.0-migration` at `c72c1b057e051f6cfc414e095294033a4df0890a`; [original Build 182 artifact](https://github.com/ralphistic/Mornye/actions/runs/46729638578/artifacts/15541904636). No changes to that branch, artifact, or the default branch.
- Build 184 identifies the custom candidate separately from official Build 183. The artifact is an unsigned arm64 iPhone IPA, not a release. Discord SDK remains disabled, as in 182.

| Area | Retained or adapted | Upstream stays in place |
| --- | --- | --- |
| Artwork identity and color | iOS sRGB conversion for derived images; local FLAC content fingerprint and embedded-cover priority; verified disk and decoded caches; file-backed background handoffs; keep the previous cover while a new embedded cover is pending | Explicit per-track artwork overrides, animated artwork, cover landing/drag, cover-store sharing, album paging, and terminal missing-cover handling |
| Playback | iOS interruption ordering and focus recovery, bounded local-song stall recovery, background checkpoints, exact session/queue restore, separate shuffle/repeat persistence | Official CUE, live/spoken-media, AutoMix and gapless paths; upstream SQL encoding detection and native TEXT binding with a safe write fallback if the probe fails |
| Library | Relink restored local collections after scans, bounded preview cache, iOS status-bar tap-to-scroll | Upstream folder picker, scan/index scheduling and pagination |
| Files | Verify `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` both in the built app | Both flags already enabled in upstream; no duplicate plist patch |

The migration workflow gates Xcode archiving on Dart analysis and focused playback, artwork, paging, persistence, and Rust regressions. Packaging validates the native backend/architecture, version/build number, File Sharing, extension, absence of a provisioning profile, and ZIP integrity, and writes a SHA-256 checksum.

## iPhone acceptance (not implied by CI)

Sign with a **different** bundle ID in Feather if keeping Build 182 installed. Do not uninstall Build 182 or replace its app container to test Build 184. Import a small copy of the music library into the test app.

1. Rapidly skip both directions across different albums with embedded FLAC covers (mini player, full player and Lock Screen). Look for the wrong cover or even one grey frame. Check a track with no cover separately.
2. Play through multiple transitions with the screen locked; interrupt and resume. Pause, seek, set shuffle/repeat, then relaunch and check the same track, position and modes.
3. Confirm the test app appears in Files and can import/open a local folder. Compare the same covers and colors against Build 182.
