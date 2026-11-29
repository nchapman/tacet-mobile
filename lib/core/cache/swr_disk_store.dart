import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';

/// Serialized JSON entry stored on disk by [SwrDiskStore].
class SwrDiskEntry {
  const SwrDiskEntry({
    required this.payload,
    required this.fetchedAt,
    required this.staleAfter,
    this.forcedStale = false,
  });

  final Map<String, dynamic> payload;
  final DateTime fetchedAt;
  final Duration staleAfter;
  final bool forcedStale;
}

/// Persistent L2 backing store for [SwrCache].
abstract interface class SwrDiskStore {
  Future<SwrDiskEntry?> read(String key);
  Future<void> write(String key, SwrDiskEntry entry);
  Future<void> markStaleByPrefix(String prefix);
  Future<void> invalidateByPrefix(String prefix);
  Future<void> clear();
}

class _DiskIndexEntry {
  _DiskIndexEntry({
    required this.fileName,
    required this.fetchedAtMs,
    required this.staleAfterMs,
    this.forcedStale = false,
  });

  final String fileName;
  int fetchedAtMs;
  int staleAfterMs;
  bool forcedStale;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'f': fileName,
    't': fetchedAtMs,
    'ttl': staleAfterMs,
    if (forcedStale) 's': true,
  };

  static _DiskIndexEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final f = raw['f'];
    final t = raw['t'];
    final ttl = raw['ttl'];
    if (f is! String || t is! num || ttl is! num) return null;
    return _DiskIndexEntry(
      fileName: f,
      fetchedAtMs: t.toInt(),
      staleAfterMs: ttl.toInt(),
      forcedStale: raw['s'] == true,
    );
  }
}

/// File-backed [SwrDiskStore] isolated per server URL.
///
/// Stores one JSON file per cache key (atomic temp+rename writes) alongside a
/// compact `index.json` tracking LRU order, staleness flags, and eviction.
class FileSwrDiskStore implements SwrDiskStore {
  FileSwrDiskStore({
    required this._directoryProvider,
    this.maxEntries = 150,
    this.maxAge = const Duration(days: 7),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Creates a per-server disk store under the platform application cache dir.
  factory FileSwrDiskStore.forServer(
    String serverUrl, {
    int maxEntries = 150,
    Duration maxAge = const Duration(days: 7),
  }) {
    final hash = _fnv1a64Hex(serverUrl);
    return FileSwrDiskStore(
      maxEntries: maxEntries,
      maxAge: maxAge,
      directoryProvider: () async {
        final base = await getApplicationCacheDirectory();
        return Directory('${base.path}/tacet_swr_v1/$hash');
      },
    );
  }

  static const int _schemaVersion = 1;
  static const int _isolateDecodeThresholdBytes = 32 * 1024;

  final Future<Directory> Function() _directoryProvider;
  final int maxEntries;
  final Duration maxAge;
  final DateTime Function() _clock;

  Directory? _dir;
  Future<void>? _initFuture;
  final LinkedHashMap<String, _DiskIndexEntry> _index =
      LinkedHashMap<String, _DiskIndexEntry>();
  Timer? _indexSaveTimer;
  int _tmpCounter = 0;

  Future<void> _ensureReady() {
    return _initFuture ??= _init();
  }

  Future<void> _init() async {
    try {
      final dir = await _directoryProvider();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _dir = dir;
      await _loadIndex(dir);
    } catch (_) {
      // Disk cache is best-effort; gracefully degrade to RAM-only on I/O errors.
      _dir = null;
    }
  }

  Future<void> _loadIndex(Directory dir) async {
    final file = File('${dir.path}/index.json');
    if (!await file.exists()) return;
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['v'] != _schemaVersion) return;
      final entries = decoded['entries'];
      if (entries is! Map) return;
      final nowMs = _clock().millisecondsSinceEpoch;
      final maxAgeMs = maxAge.inMilliseconds;
      var pruned = false;
      for (final e in entries.entries) {
        final key = e.key;
        if (key is! String) continue;
        final meta = _DiskIndexEntry.fromJson(e.value);
        if (meta == null) continue;
        if (nowMs - meta.fetchedAtMs > maxAgeMs) {
          pruned = true;
          unawaited(_deleteFileQuietly(File('${dir.path}/${meta.fileName}')));
          continue;
        }
        _index[key] = meta;
      }
      if (pruned) _scheduleIndexSave();
    } catch (_) {
      // Ignore corrupt index; entries can still be read directly by hash.
    }
  }

  @override
  Future<SwrDiskEntry?> read(String key) async {
    await _ensureReady();
    final dir = _dir;
    if (dir == null) return null;

    final meta = _index.remove(key);
    final fileName = meta?.fileName ?? '${_fnv1a64Hex(key)}.json';
    final file = File('${dir.path}/$fileName');

    if (meta != null) {
      final ageMs = _clock().millisecondsSinceEpoch - meta.fetchedAtMs;
      if (ageMs > maxAge.inMilliseconds) {
        unawaited(_deleteFileQuietly(file));
        _scheduleIndexSave();
        return null;
      }
      _index[key] = meta; // refresh LRU
    }

    if (!await file.exists()) {
      if (meta != null) {
        _index.remove(key);
        _scheduleIndexSave();
      }
      return null;
    }

    try {
      final raw = await file.readAsString();
      final decoded = raw.length > _isolateDecodeThresholdBytes
          ? await Isolate.run(() => jsonDecode(raw))
          : jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['v'] != _schemaVersion || decoded['k'] != key) return null;
      final payload = decoded['p'];
      final fetchedAtMs = (decoded['t'] as num?)?.toInt();
      final staleAfterMs = (decoded['ttl'] as num?)?.toInt();
      if (payload is! Map<String, dynamic> ||
          fetchedAtMs == null ||
          staleAfterMs == null) {
        return null;
      }

      final ageMs = _clock().millisecondsSinceEpoch - fetchedAtMs;
      if (ageMs > maxAge.inMilliseconds) {
        _index.remove(key);
        unawaited(_deleteFileQuietly(file));
        _scheduleIndexSave();
        return null;
      }

      final forcedStale = (meta?.forcedStale ?? false) || decoded['s'] == true;
      if (meta == null) {
        _index[key] = _DiskIndexEntry(
          fileName: fileName,
          fetchedAtMs: fetchedAtMs,
          staleAfterMs: staleAfterMs,
          forcedStale: forcedStale,
        );
        _evictExcess(dir);
        _scheduleIndexSave();
      }

      return SwrDiskEntry(
        payload: payload,
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(fetchedAtMs),
        staleAfter: Duration(milliseconds: staleAfterMs),
        forcedStale: forcedStale,
      );
    } catch (_) {
      _index.remove(key);
      unawaited(_deleteFileQuietly(file));
      _scheduleIndexSave();
      return null;
    }
  }

  @override
  Future<void> write(String key, SwrDiskEntry entry) async {
    await _ensureReady();
    final dir = _dir;
    if (dir == null) return;

    final fileName = '${_fnv1a64Hex(key)}.json';
    final fetchedAtMs = entry.fetchedAt.millisecondsSinceEpoch;
    final staleAfterMs = entry.staleAfter.inMilliseconds;

    final envelope = <String, dynamic>{
      'v': _schemaVersion,
      'k': key,
      't': fetchedAtMs,
      'ttl': staleAfterMs,
      if (entry.forcedStale) 's': true,
      'p': entry.payload,
    };

    try {
      final encoded = jsonEncode(envelope);
      await _writeAtomically(dir, fileName, encoded);

      _index.remove(key);
      _index[key] = _DiskIndexEntry(
        fileName: fileName,
        fetchedAtMs: fetchedAtMs,
        staleAfterMs: staleAfterMs,
        forcedStale: entry.forcedStale,
      );
      _evictExcess(dir);
      _scheduleIndexSave();
    } catch (_) {
      // Best-effort persistence.
    }
  }

  @override
  Future<void> markStaleByPrefix(String prefix) async {
    await _ensureReady();
    if (_dir == null) return;
    var changed = false;
    for (final e in _index.entries) {
      if (e.key.startsWith(prefix) && !e.value.forcedStale) {
        e.value.forcedStale = true;
        changed = true;
      }
    }
    if (changed) {
      await _flushIndexNow();
    }
  }

  @override
  Future<void> invalidateByPrefix(String prefix) async {
    await _ensureReady();
    final dir = _dir;
    if (dir == null) return;
    final toRemove = <String>[];
    for (final k in _index.keys) {
      if (k.startsWith(prefix)) toRemove.add(k);
    }
    if (toRemove.isEmpty) return;
    for (final k in toRemove) {
      final meta = _index.remove(k);
      if (meta != null) {
        unawaited(_deleteFileQuietly(File('${dir.path}/${meta.fileName}')));
      }
    }
    await _flushIndexNow();
  }

  @override
  Future<void> clear() async {
    await _ensureReady();
    final dir = _dir;
    _indexSaveTimer?.cancel();
    _indexSaveTimer = null;
    _index.clear();
    if (dir == null) return;
    try {
      if (await dir.exists()) {
        await for (final entity in dir.list()) {
          if (entity is File) {
            await _deleteFileQuietly(entity);
          }
        }
      }
    } catch (_) {}
  }

  void _evictExcess(Directory dir) {
    while (_index.length > maxEntries) {
      final oldestKey = _index.keys.first;
      final meta = _index.remove(oldestKey);
      if (meta != null) {
        unawaited(_deleteFileQuietly(File('${dir.path}/${meta.fileName}')));
      }
    }
  }

  void _scheduleIndexSave() {
    _indexSaveTimer?.cancel();
    _indexSaveTimer = Timer(const Duration(milliseconds: 250), () {
      unawaited(_flushIndexNow());
    });
  }

  Future<void> _flushIndexNow() async {
    _indexSaveTimer?.cancel();
    _indexSaveTimer = null;
    final dir = _dir;
    if (dir == null) return;
    try {
      final body = jsonEncode(<String, dynamic>{
        'v': _schemaVersion,
        'entries': _index.map((k, v) => MapEntry(k, v.toJson())),
      });
      await _writeAtomically(dir, 'index.json', body);
    } catch (_) {}
  }

  Future<void> _writeAtomically(
    Directory dir,
    String fileName,
    String content,
  ) async {
    final tmp = File('${dir.path}/.$fileName.${++_tmpCounter}.tmp');
    final target = File('${dir.path}/$fileName');
    await tmp.writeAsString(content, flush: false);
    await tmp.rename(target.path);
  }

  Future<void> _deleteFileQuietly(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  /// Deterministic 64-bit FNV-1a hex hash (safe for filenames on iOS/Android).
  static String _fnv1a64Hex(String input) {
    const int offsetBasis = 0xcbf29ce484222325;
    const int prime = 0x100000001b3;
    var hash = offsetBasis;
    final bytes = utf8.encode(input);
    for (final b in bytes) {
      hash ^= b;
      hash = (hash * prime) & 0xFFFFFFFFFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }
}
