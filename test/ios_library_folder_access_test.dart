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
}
