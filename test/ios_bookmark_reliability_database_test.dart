import 'package:flutter_test/flutter_test.dart';
import 'package:mornye/services/library_database.dart';
import 'package:mornye/services/library_row_mapper.dart';
import 'package:mornye/services/library_schema.dart';
import 'package:mornye/services/platform_bridge.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('renewal preserves all 672 tracks and rejects superseded grants', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    await LibrarySchema.create(db, LibrarySchema.version);
    final library = LibraryDatabase.withDatabase(db);
    const path = '/private/var/mobile/Music';
    await library.upsertSource(LocalLibrarySource(
      id: 'source', path: path, displayName: 'Music', bookmark: 'old',
      lastScannedAt: DateTime.utc(2026),
    ));
    final batch = db.batch();
    for (var i = 0; i < 672; i++) {
      batch.insert('library', LibraryRowMapper.encode(LocalLibraryItem(
        id: 'track-$i', trackName: 'Title $i', artistName: 'Artist',
        albumName: 'Album', filePath: '$path/$i.flac',
        sourceId: 'source', scannedAt: DateTime.utc(2026),
      ).toJson()));
    }
    await batch.commit(noResult: true);
    final before = await db.query('library', orderBy: 'id');
    final sourceBefore = (await db.query('library_sources', where: 'id = ?', whereArgs: ['source'])).single;
    const renewed = IosSecurityScopedAccess(
      path: '/var/mobile/Music', token: 'token', refreshedBookmark: 'fresh',
    );
    expect(await library.persistIosBookmarkRenewal('source', 'old', renewed), isTrue);
    expect(await library.persistIosBookmarkRenewal('source', 'old', renewed), isFalse);
    expect(await library.persistIosBookmarkRenewal('source', 'fresh',
      const IosSecurityScopedAccess(path: '/var/mobile/Other', token: 't', refreshedBookmark: 'wrong'),
    ), isFalse);
    expect(await db.query('library', orderBy: 'id'), before);
    final sourceAfter = (await db.query('library_sources', where: 'id = ?', whereArgs: ['source'])).single;
    expect(sourceAfter, {...sourceBefore, 'bookmark': 'fresh'});
    await library.updateSourceState('source', enabled: false);
    expect(await library.persistIosBookmarkRenewal('source', 'fresh',
      const IosSecurityScopedAccess(path: '/var/mobile/Music', token: 't', refreshedBookmark: 'wrong'),
    ), isFalse);
    expect(await db.query('library', orderBy: 'id'), before);
  });
}
