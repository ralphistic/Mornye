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
