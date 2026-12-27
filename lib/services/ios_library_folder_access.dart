import 'dart:io';

import 'package:mornye/services/platform_bridge.dart';

/// These two iOS path spellings point to the same /var filesystem.
String canonicalIosLibraryPath(String path) =>
    path.startsWith('/private/var/') ? path.substring('/private'.length) : path;

/// A bookmark may resolve to a different location after a provider moves its
/// storage. Never scan that directory into the old source or delete its rows.
bool isSameIosLibraryFolder(String path, IosSecurityScopedAccess? access) =>
    access != null &&
    canonicalIosLibraryPath(path) == canonicalIosLibraryPath(access.path);

/// Missing or temporarily unavailable permissions are inconclusive, not
/// evidence that the indexed files no longer exist. The caller keeps the index.
Future<bool?> probeIosLibraryFolder({
  required String path,
  required String bookmark,
  required Future<IosSecurityScopedAccess?> Function(String) start,
  required Future<void> Function(IosSecurityScopedAccess) stop,
  required Future<bool> Function(String) readable,
  Future<void> Function(IosSecurityScopedAccess)? persistRenewal,
}) async {
  IosSecurityScopedAccess? access;
  try {
    access = await start(bookmark);
    if (access == null || !isSameIosLibraryFolder(path, access)) return null;
    if (!await readable(access.path)) return null;
    try {
      if (access.refreshedBookmark != null) await persistRenewal?.call(access);
    } catch (_) {
      // A failed database write doesn't invalidate the live access.
    }
    return true;
  } catch (_) {
    return null;
  } finally {
    if (access != null) {
      try {
        await stop(access);
      } catch (_) {}
    }
  }
}

/// Keeps an independent long-lived lease for each bookmarked Library folder.
/// A transient native probe or a failed renewal must never release that lease.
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

  /// Read the newest configuration inside the serialized operation. On a
  /// playback retry, revalidate a held grant rather than assuming its token
  /// still represents an accessible Files provider.
  Future<void> refresh(
    Future<Map<String, String>> Function() read, {
    Future<bool> Function(
      String sourceId,
      String oldBookmark,
      IosSecurityScopedAccess access,
    )? persistRenewal,
    Future<bool> Function(String path)? validateHeld,
  }) {
    final next = _pending.then((_) async {
      final configured = await read();
      for (final id in _held.keys.toList()) {
        final current = _held[id]!;
        if (configured[id] == current.bookmark) continue;
        _held.remove(id);
        await _stop(current.access);
      }
      for (final entry in configured.entries) {
        if (entry.value.trim().isEmpty) continue;
        var current = _held[entry.key];
        var valid = current != null;
        if (current != null && validateHeld != null) {
          try {
            valid = await validateHeld(current.access.path);
          } catch (_) {
            valid = false;
          }
        }
        if (!valid) {
          final access = await _start(entry.value);
          if (access != null) {
            // Acquire before releasing the old lease, so a temporary failure
            // cannot interrupt access that may still be useful.
            final previous = current;
            current = (bookmark: entry.value, access: access);
            _held[entry.key] = current;
            if (previous != null) await _stop(previous.access);
          }
        }
        if (current == null) continue;
        final renewal = current.access.refreshedBookmark;
        if (persistRenewal != null &&
            renewal != null &&
            renewal.isNotEmpty &&
            renewal != entry.value) {
          try {
            if (await persistRenewal(entry.key, entry.value, current.access)) {
              _held[entry.key] = (bookmark: renewal, access: current.access);
            }
          } catch (_) {
            // Keep the grant and retry persisting on the next refresh.
          }
        }
      }
    });
    _pending = next.catchError((Object _) {});
    return next;
  }

  Future<void> releaseAll() => refresh(() async => <String, String>{});
}

/// A read probe can fail while a File Provider is reconnecting.
Future<bool> iosLibraryDirectoryReadable(String path) async {
  return await Directory(path).exists();
}
