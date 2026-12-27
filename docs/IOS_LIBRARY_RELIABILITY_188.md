# Build 188 reliability candidate

Base: exact released Build 187 source d62ae782. No schema migration and no library-file modification.
A stale successful security-scoped bookmark is renewed while its lease is active, and persisted using a compare-and-swap on source ID, enabled status, original path and old bookmark. Temporary failure retains existing indexed rows, with later retries. Manual and automatic scans abort before ingestion if an external grant is missing or resolves to another folder. User-initiated playback revalidates dormant leases; the old scope stays active when reacquisition fails.

## Release gates
- Dart analysis and new tests: stale bookmark renewal, failed write and later retry, relaunch, independent scan/playback lease, temporary loss and reacquisition, moved-provider path safety, no removal of 672 indexed fixture rows.
- Existing tests: library load/index, collection restoration, playback/resume, artwork, queue, iOS folder picker, and Rust backend/cover/scanner.
- Build and inspect unsigned iOS app. Do not install over existing data automatically.
- Device acceptance, with same signing identity and a verified data backup: open/reopen, force quit/relaunch, screen lock and background/resume, device reboot, temporarily unavailable provider and recovery, playback/queue/seek on both first and last track in an existing playlist, artwork and favourites, stats, no duplicate sources, no changed library count or missing files. The user's actual external provider and iOS security-scope behavior cannot be proven by mocked tests or the simulator alone.

If a provider truly revokes the grant, iOS may require the user to select the original folder again. This must not turn into a destructive rescan, duplicate or deletion. A resolved path change is deliberately not treated as the same root except the canonical /private/var alias; explicit safe relocation is separate.
