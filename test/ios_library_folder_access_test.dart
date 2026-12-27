import 'package:flutter_test/flutter_test.dart';
import 'package:mornye/models/library_database_models.dart';
import 'package:mornye/services/ios_library_folder_access.dart';
import 'package:mornye/services/platform_bridge.dart';

void main() {
  test('relaunch reopens saved bookmark and scan lease is independent', () async {
    final active = <String>{};
    var starts = 0;
    Future<IosSecurityScopedAccess?> start(String bookmark) async {
      final token = 'lease-${++starts}';
      active.add(token);
      return IosSecurityScopedAccess(path: '/external/Music', token: token);
    }

    Future<void> stop(IosSecurityScopedAccess lease) async {
      expect(active.remove(lease.token), isTrue);
    }

    Future<Map<String, String>> sources() async => {'music': 'saved-grant'};
    final first = IosLibraryFolderAccess(start: start, stop: stop);
    await Future.wait([first.refresh(sources), first.refresh(sources)]);
    expect(starts, 1);
    final scan = (await start('saved-grant'))!;
    await stop(scan);
    expect(active, {'lease-1'});
    await first.releaseAll();
    expect(active, isEmpty);

    final relaunched = IosLibraryFolderAccess(start: start, stop: stop);
    await relaunched.refresh(sources);
    expect(active, {'lease-3'});
    await relaunched.releaseAll();
    expect(active, isEmpty);
  });

  test('failed grant retries; replacement and removal release precisely once', () async {
    final active = <String>{};
    var attempts = 0;
    final manager = IosLibraryFolderAccess(
      start: (bookmark) async {
        attempts++;
        if (attempts == 1) return null;
        active.add(bookmark);
        return IosSecurityScopedAccess(path: '/external/Music', token: bookmark);
      },
      stop: (access) async {
        expect(active.remove(access.token), isTrue);
      },
    );
    Future<Map<String, String>> read() async => {'music': 'old'};
    await manager.refresh(read);
    expect(active, isEmpty);
    await manager.refresh(read);
    expect(active, {'old'});
    await manager.refresh(() async => {'music': 'new', 'owned': ''});
    expect(active, {'new'});
    await manager.refresh(() async => {});
    expect(active, isEmpty);
    await manager.releaseAll();
    expect(attempts, 3);
  });

  test('replacement bookmark preserves the source identity and scan state', () {
    final original = LocalLibrarySource(
      id: 'same-id',
      path: '/external/Music',
      displayName: 'Music',
      bookmark: 'expired',
      trackCount: 671,
      lastScannedAt: DateTime.utc(2026),
    );
    final updated = original.copyWith(bookmark: 'fresh');
    expect(updated.id, original.id);
    expect(updated.path, original.path);
    expect(updated.trackCount, original.trackCount);
    expect(updated.lastScannedAt, original.lastScannedAt);
    expect(updated.bookmark, 'fresh');
    expect(original.copyWith().bookmark, 'expired');
  });

  test('stale renewal survives a failed write and subsequent relaunch', () async {
    var bookmark = 'stale';
    var starts = 0;
    var writes = 0;
    final active = <String>{};
    Future<IosSecurityScopedAccess?> start(String value) async {
      final token = 'token-${++starts}';
      active.add(token);
      return IosSecurityScopedAccess(
        path: '/var/mobile/Music',
        token: token,
        refreshedBookmark: value == 'stale' ? 'renewed' : null,
      );
    }
    Future<void> stop(IosSecurityScopedAccess access) async {
      expect(active.remove(access.token), isTrue);
    }
    Future<bool> persist(String id, String old, IosSecurityScopedAccess access) async {
      expect(id, 'music');
      expect(old, bookmark);
      if (++writes == 1) throw StateError('database temporarily busy');
      bookmark = access.refreshedBookmark!;
      return true;
    }
    Future<Map<String, String>> read() async => {'music': bookmark};
    final manager = IosLibraryFolderAccess(start: start, stop: stop);
    await manager.refresh(read, persistRenewal: persist);
    expect(bookmark, 'stale');
    expect(active, {'token-1'});
    await manager.refresh(read, persistRenewal: persist);
    expect(bookmark, 'renewed');
    expect(active, {'token-1'});
    await manager.refresh(read, persistRenewal: persist);
    expect(starts, 1);
    await manager.releaseAll();
    final relaunched = IosLibraryFolderAccess(start: start, stop: stop);
    await relaunched.refresh(read, persistRenewal: persist);
    expect(active, {'token-2'});
    await relaunched.releaseAll();
    expect(active, isEmpty);
  });

  test('dormant provider recovers without releasing the existing grant early', () async {
    final active = <String>{};
    var attempts = 0;
    final manager = IosLibraryFolderAccess(
      start: (_) async {
        attempts++;
        if (attempts == 2) return null;
        final token = 'lease-$attempts';
        if (attempts == 3) expect(active, {'lease-1'});
        active.add(token);
        return IosSecurityScopedAccess(path: '/var/mobile/Music', token: token);
      },
      stop: (access) async {
        expect(active.remove(access.token), isTrue);
      },
    );
    Future<Map<String, String>> read() async => {'music': 'bookmark'};
    await manager.refresh(read);
    await manager.refresh(read, validateHeld: (_) async => false);
    expect(active, {'lease-1'});
    await manager.refresh(read, validateHeld: (_) async => false);
    expect(active, {'lease-3'});
    await manager.refresh(read, validateHeld: (_) async => true);
    expect(attempts, 3);
    await manager.releaseAll();
    expect(active, isEmpty);
  });

  test('probe never treats a provider failure or moved path as a deletion', () async {
    const path = '/private/var/mobile/Music';
    var acquired = 0;
    var released = 0;
    var renewals = 0;
    Future<bool?> probe(String? resolved, {bool readable = true}) =>
        probeIosLibraryFolder(
          path: path,
          bookmark: 'bookmark',
          start: (_) async {
            if (resolved == null) return null;
            acquired++;
            return IosSecurityScopedAccess(
              path: resolved, token: 'token', refreshedBookmark: 'new',
            );
          },
          stop: (_) async { released++; },
          readable: (_) async => readable,
          persistRenewal: (_) async { renewals++; },
        );
    expect(await probe(null), isNull);
    expect(await probe('/var/mobile/Other'), isNull);
    expect(await probe('/var/mobile/Music', readable: false), isNull);
    expect(await probe('/var/mobile/Music'), isTrue);
    expect(acquired, released);
    expect(renewals, 1);
    expect(isSameIosLibraryFolder(path, null), isFalse);
  });

  test('probe releases only its temporary lease even on errors', () async {
    var releases = 0;
    expect(await probeIosLibraryFolder(
      path: '/var/mobile/Music', bookmark: 'old',
      start: (_) async => const IosSecurityScopedAccess(
        path: '/var/mobile/Music', token: 'temporary',
      ),
      stop: (access) async {
        expect(access.token, 'temporary');
        releases++;
      },
      readable: (_) async => throw StateError('File Provider busy'),
    ), isNull);
    expect(releases, 1);
  });

}
