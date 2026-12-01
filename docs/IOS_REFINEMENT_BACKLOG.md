# iOS refinement backlog

Updated 2026-11-29. Read this record before subsequent iOS performance work; update it with evidence and user acceptance rather than deleting deferred items.

## Deferred: seamless song-details artwork
- User observes a lower-resolution cover immediately on entering song details, followed by a sharper cover. Build 176 intentionally uses progressive artwork loading to avoid blocking navigation. User finds the transition not terribly distracting; keep current behavior for now.
- Desired refinement: Spotify-like immediate sharp artwork, ideally by the end of the navigation animation, without visible sharpening, placeholders, delayed navigation or stutter. Spotify's internal implementation is not verified; this is a UX target, not a claim about its code.
- Investigate destination-sized decoded artwork prefetch for visible/likely selected songs, sharing decoded images across screens where safe, and bounded memory-aware caches. Avoid predecoding the entire library at full resolution. Preserve original artwork and color correction, freshness and correct track identity. These are candidate approaches, not approved implementation details.
- Validate cold/warm cache, rapid selection, large libraries, memory pressure, prolonged usage, and navigation frame timing on iPhone. Compare against original Mornye and Build 176. Do not trade smoothness for sharpness; retain thumbnail fallback when necessary.

## Current priority: sustained responsiveness
Build 176 (9fb249b1bca725c9994d26ee29498ff0756b9fad; iOS workflow 45915199170) passed dedicated automated iOS tests and IPA packaging. General CI separately failed; do not claim all CI passed. Real-device acceptance remains pending for song pagination, manual song selection artwork, details navigation, Now Playing transitions, and progressive stutter during extended use. The user has confirmed progressive artwork is visible and tolerable, not that all performance issues are resolved.

## Regression guardrails
Preserve artwork correctness and ICC color correction, rapid skip artwork, Albums/Recently Added scrolling, playback session restoration, shuffle/repeat persistence, background playback and lock-screen/Control Center artwork, folder picker, status-bar tap-to-top, Liquid Glass, library data, favorites, playlists and statistics. Keep original installation untouched. No speculative changes or disabled tests. Record measured results, device feedback, failed approaches and exact next steps here as work progresses.

## Authoritative continuation checkpoint
This is a living project-state record, not just a wishlist. Read before changing code. Historical entries below are reconstructed from prior development conversation checkpoints; where direct device evidence is missing, recheck the original logs or ask for targeted testing. Never upgrade an automated pass to device confirmation.

### Build history
- 169: diagnostic phase, artwork and local folder picker investigation.
- 171: combined v5.4.5 artwork freshness and ICC correction, rapid-skip artwork, Loved Songs/playlist relinking, session persistence and background playback work. User confirmed rapid skipping and playback while using ChatGPT; session restore, background artwork and repeat/shuffle still had failures.
- 172: background artwork decoupled from Flutter decoding; independent shuffle/repeat persistence; session restore improvements. User reported everything felt good except last song/position restoration.
- 173: prior database inspection found healthy app_state.db but no persisted session rows or pending WAL; logs repeatedly reported "Failed to update persisted playback session: Bad state: No element". Unsafe SQLite encoding query assumption removed; tested against user's database copy. Run 45797199027 passed; user reported restoration seemed to work.
- 174: Albums/Recently Added scrolling artwork preparation with bounded thumbnail caching. User subsequently reported intermittent scrolling and Now Playing transition stutter absent in original app.
- 175: status-bar tap-to-top and reduced competing artwork work during Now Playing transitions. Deprecated test import caused analyzer failure; corrected. Successful run 45907608542, artifact 15159759320.
- 176: user reported long Songs pagination stalls, delayed artwork on manual selection and details navigation (not on Next/Previous), and increasing stutter over time. Changes targeted bounded pagination deadlines, prefetch, immediate thumbnails, deferred sharp artwork, cache memory pressure and redundant processing. Initial run 45913091109 failed async BuildContext lint in queue_tab_navigation.dart. First correction b4e1ea66e309cf8ce4f44721e3a608221c18301b incorrectly substituted context.mounted and failed run 45914999508 with additional issues. Successful correction captures context.isMornye before async gaps and retains State mounted checks. Final app-code commit 9fb249b1bca725c9994d26ee29498ff0756b9fad; run 45915199170 passed dedicated Dart, Rust and iOS packaging jobs. Desktop run 45915203320 passed; general CI 45915203299 failed (cause not established here). Do not repeat the failed context.mount approach or suppress lint/tests.

### Device-confirmed or previously accepted behavior
- Corrected washed-out artwork/color; stale or wrong Songs artwork and duplicate Loved Songs addressed in previous device tests.
- Rapid skip artwork and playback while using ChatGPT previously worked.
- Session restoration reported working after Build 173; repeat/shuffle and background artwork previously reported improved/accepted, but retest after later changes.
- Folder picker worked with matching signing configuration.
- Build 176 details artwork initially lower resolution then sharp: observed and explicitly tolerable, not a final refinement.
- All historical acceptances require regression protection; not proof that every behavior still works in Build 176.

### Open issues and acceptance checklist
- Build 176 actual iPhone pagination, manual selection latency, details transition smoothness, Now Playing open/close, and sustained responsiveness remain unconfirmed.
- Verify fast scroll in Albums/Recently Added and Songs, no indefinite loading, correct artwork with rapid transport, background next-track playback and artwork, session position after relaunch, shuffle/repeat, tap-to-top, folder picker, and preservation of library/favorites/playlists/statistics.
- Investigate separate general CI failure before claiming repository-wide green status.
- Deferred refinements remain in original sections above.

### Installation and reproducibility
- Latest verified app build: 176; unsigned IPA artifact 15161894828, run 45915199170. https://github.com/ralphistic/Mornye/actions/runs/45915199170/artifacts/15161894828
- User is iPhone-only. Keep original Mornye installation and data untouched; use separate test identity app.thunder8325.lettuce7119. Feather: matching Distribution certificate/profile, Default signing, File Sharing ON, Remove Provisioning OFF, Experimental Features OFF. Feather does not have the Signulous "Match Provisioning Identifier" option. Prefer updating existing test installation when signing identity permits; do not delete original or test data casually.
- Documentation-only commits do not themselves constitute a new verified application build.

### Avoid / engineering rules
- Do not block publication of a whole song page on decoding every cover; do not decode entire library at full resolution or allow unbounded caches.
- Do not introduce delays merely to hide artwork transitions; do not sacrifice original visual fidelity, ICC correctness, Liquid Glass or original responsiveness.
- Do not guess repeatedly, disable tests, assume build success proves behavior, or overwrite accepted behavior. Inspect code/logs and reproduce, then test changes and regressions.
- Keep failed approaches and evidence in this record. For every new build record commit, workflow, artifact, tests, device feedback, unresolved items and exact next action.
- Respect user session limit: check real time at start and every five tool calls, no new steps after 12 minutes, stop by 15 minutes, leave checkpoint; run long CI asynchronously.

### Exact next action
Collect Build 176 real-device feedback on pagination, manual selection, details and Now Playing navigation, and sustained stutter. If a problem remains, isolate with evidence before implementing another fix. If responsiveness is accepted, prioritize deferred seamless artwork refinement only if it can preserve performance. No application code change is required merely to maintain this record.

## Priority regression — 2026-11-29, Build 176 device report
User reports music stops while using ChatGPT and requires reopening Mornye and manually pressing Play. Screenshot shows ChatGPT owning Control Center Now Playing with blank artwork and 15-second controls. This supersedes earlier acceptance of ChatGPT background playback; exact trigger and root cause unknown. Prioritize over deferred artwork refinements. Inspect audio session interruption handling, activation/deactivation, player state and Now Playing publication against previously accepted builds. Reproduce ordinary ChatGPT text usage separately from Read Aloud/Voice and other genuine audio interruptions. Preserve continuous playback and Mornye title/artist/artwork/transport controls during ordinary app switching; resume after genuine interruptions when permitted by iOS and consistent with user intent. Do not fight other active audio apps or claim exclusive system ownership. Test on device; screenshot alone does not establish audio-session cause. Next step: inspect relevant code and history, collect interruption logs and exact trigger, implement evidence-based correction and regression tests.

### Reproduction clarification
User confirms ordinary typing in ChatGPT while a song reaches its natural end causes playback not to continue. Investigate end-of-track queue advancement and audio-session/Now Playing continuity at the track boundary first, rather than assuming ChatGPT actively interrupts playback. Compare foreground versus background natural completion, with ChatGPT and other non-audio apps, and distinguish manual skip from automatic advance. Verify next track audio actually plays and metadata/controls update without reopening Mornye. Root cause remains unverified.

### Further device evidence
User reports issue now intermittently absent. During failure, reopening Mornye shows the next song selected at 0:00, but audio does not start until pause/play is toggled. Queue selection therefore advances in the observed case; investigate actual engine start, reported playing state, audio-session activation and background track-boundary races. State mismatch is a hypothesis, not confirmed cause. Do not mark fixed merely because it temporarily works. Capture logs around a recurrence and compare successful/failed transitions; avoid speculative changes.

### Recurrence and diagnostic gap
User confirms failure recurred and no logs were available to copy. Prioritize inspection of background automatic track advancement and existing diagnostic infrastructure. If existing evidence is insufficient, implement bounded persistent diagnostics for successful/failed natural transitions, engine playing state and position, audio-session activation/interruption, play commands/results and Now Playing publication. Include timestamps and correlation IDs, avoid sensitive content and excessive logging, ensure export after foreground return. Verify diagnostics and regressions before device testing. No confirmed root cause or fix yet.

### Latest evidence and user testing boundary
User disabled ChatGPT Background Conversations/background voice setting and reports playback seems to work afterward. Possible inter-app audio-session conflict, not confirmed causation or permanent fix. Treat as provisional workaround; investigate source/history and automated tests before any app changes. User explicitly rejects further diagnostic-only builds and requests for logs; do not assign debugging to user. Limit device involvement to ordinary usage and final acceptance of substantive tested corrections.

### Additional inter-app playback failure — LumaFusion
User reports entering LumaFusion, leaving it, and attempting to resume Mornye playback: repeated Play taps had no effect until playback eventually resumed. Exact delay and session/engine state unknown. Together with ChatGPT track-boundary failures, prioritize inspection of interruption recovery, session reactivation, pending play intent, command serialization and engine state reconciliation. Inter-app session contention is a hypothesis, not established cause. Compare previous accepted builds and automated tests; do not request user logs or diagnostic builds. Desired behavior: respond promptly to explicit Play when iOS permits, recover safely from temporary session denial, and avoid silent ignored commands or overriding intentional pause.

## 2026-11-30/12-01 — Build 177 stability checkpoint
- Build 177 playback recovery introduced iOS 27 resume notifications, pending explicit Play retries, interruption versus user-pause separation and early listener registration. Baseline run 46356589167 completed successfully per prior checkpoint; physical-device acceptance remains outstanding. Earlier Build 176 playback-recovery IPA did not resolve the LumaFusion hang.
- Jetsam report: possible Runner process 274.4 MiB current, 1423 MiB peak; identity not verified by UUID, Runner was not the reported victim. Background termination cause is unknown. Do not claim a leak or crash fix based on this report.
- Combined branch 77aa31ac96a4a0b79eaa99b312baf6309b5b6eef: pressure-triggered release of decoded artwork (96 MiB budget) and share provider cache; focused Dart/Rust jobs on 46569173993 independently rechecked green, native iOS compilation still running, no artifact at inspection. General CI formatting failures previously reported separately. Swift release paths inspected, no demonstrated decoder leak.
- Stage further changes on fix/v5.4.5-memory-audit from that exact baseline to avoid cancelling its running iOS build. Found Deezer catalog and platform availability caches omitted from pressure handler. Release disposable entries only under pressure; retain routine backgrounding, live caller-owned data, active requests, and existing audio/artwork behavior. Active Deezer requests may repopulate the cache. Availability generation prevents stale completions from repopulating. Added provider cache release/flight tests and wired existing availability and active metadata IO regression tests into focused CI. Pending verification; not a proven cause of local playback termination.
- Next: verify 46569173993 artifact, check staging branch focused tests and archive, inspect failures if any before integrating tested changes; continue audit of playback-related allocation lifetime and artwork decoding. Do not request diagnostic-only builds or logs. Fresh test installation alongside original (user deletes prior test builds); never alter original installation. Keep copyable URLs and brief user updates.

### Foreground-to-background artwork ownership correction
- Reinspection: MusicPlayerHandler already observes iOS memory pressure and clears PlaybackArtworkCache, so the earlier main.dart clear is redundant during normal initialized playback, not evidence that pressure events previously failed to clear this cache. Keep it as a defensive fallback; do not count the same improvement twice.
- Confirmed gap: on backgrounding the player switches to native-file-only preparation, but previously retained the decoded playback neighbourhood until resumption or memory pressure. Existing background completion test manually cleared decoded pixels, concealing this gap. Drop the decoded cache on hidden/paused (not merely inactive), preserving verified files and invalidating pending foreground decodes. The existing resume rewarm is retained. Test now exercises real lifecycle events, warm/cold background completion, foreground rehydration and direct pause without manual clearing. No audio engine, artwork fidelity, disk persistence or queue changes. Pending CI; actual process termination cause still unknown.
