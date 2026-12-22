import 'package:mornye/services/platform_bridge.dart';

/// Keeps one independent native access lease for each enabled bookmarked
/// Library folder. A scan/probe's temporary lease cannot revoke playback
/// access. The persisted bookmark, not a token, is used again next launch.
class IosLibraryFolderAccess {
  IosLibraryFolderAccess({
    Future<IosSecurityScopedAccess?> Function(String)? start,
    Future<void> Function(IosSecurityScopedAccess)? stop,
  }) : _start = start ?? PlatformBridge.startAccessingIosBookmark,
       _stop = stop ?? PlatformBridge.stopAccessingIosBookmark;

  final Future<IosSecurityScopedAccess?> Function(String) _start;
  final Future<void> Function(IosSecurityScopedAccess) _stop;
  final _held = <String, ({String bookmark, IosSecurityScopedAccess access})>{};
  Future<void> _pending = Future<void>.value();

  /// Read the latest configuration inside the serialized operation so
  /// overlapping startup, source edits, and availability checks cannot
  /// accumulate duplicate leases or resurrect a removed folder.
  Future<void> refresh(Future<Map<String, String>> Function() read) {
    final next = _pending.then((_) async {
      final configured = await read();
      for (final id in _held.keys.toList()) {
        final current = _held[id]!;
        if (configured[id] == current.bookmark) continue;
        _held.remove(id);
        await _stop(current.access);
      }
      for (final entry in configured.entries) {
        if (entry.value.trim().isEmpty || _held.containsKey(entry.key)) {
          continue;
        }
        final access = await _start(entry.value);
        if (access != null) {
          _held[entry.key] = (bookmark: entry.value, access: access);
        }
      }
    });
    // A failed operation must not poison later attempts.
    _pending = next.catchError((Object _) {});
    return next;
  }

  Future<void> releaseAll() => refresh(() async => <String, String>{});
}
