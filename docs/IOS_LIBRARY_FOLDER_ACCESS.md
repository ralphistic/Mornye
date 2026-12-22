# iOS indexed playback: granted folder access lifetime

Reproduced on Build 186 with an external Files provider folder: songs and
artwork failed from the indexed Library while Files could open the same
songs. Open audio > Play folder restored indexed playback for that app
session; a process relaunch reproduced the failure.

The scan and availability probe resolve bookmarks only for their own
temporary operations. Indexed paths are then passed to File.exists and
AVPlayer without a held security scope. Direct folder playback separately
keeps its lease, explaining the observed recovery. This is independent of
the FLAC codec and the absolute paths in the database.

The correction reacquires enabled sources' saved grants before making the
Library database available and holds one balanced native lease per source.
The scan, probe and Open audio keep their independent leases. Re-selecting
the exact existing folder renews the saved bookmark in place, including
through Play folder without a scan. A failed renewal never deletes a row.
No database schema migration, track ID rewrite, playlist rebuild, statistics
reset, media copy, or metadata edit is introduced.

Regression: simulated process restart, parallel refresh, scan lease
release, unavailable grant retry, bookmark replacement, removal, unchanged
source IDs. On an actual iPhone with a Files-provider source, verify
playback/artwork from Library and playlists after app termination and
relaunch, without opening Files or scanning. Confirm existing favourites,
playlists, ReplayGain and listening statistics remain untouched. Automated
tests cannot substitute for physical iOS File Provider validation.
