// Pins the server's JSON shapes to the model parsers using fixtures captured
// from a live Tacet server (see test/fixtures/README.md). A field the server
// renames or drops fails here before it fails in the app.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tacet_mobile/core/api/models.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/$name.json').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  test('SnapshotEvent parses a captured snapshot', () {
    final json = _fixture('snapshot');
    final snap = SnapshotEvent.fromJson(json);

    expect(snap.serverTime, json['serverTime']);
    expect(snap.zones.length, (json['zones'] as List).length);
    final rawZones = (json['zones'] as List).cast<Map<String, dynamic>>();
    for (var i = 0; i < snap.zones.length; i++) {
      final zone = snap.zones[i];
      final raw = rawZones[i];
      expect(zone.zoneId, raw['zoneId']);
      expect(zone.renderer.name, (raw['renderer'] as Map)['name']);
      expect(zone.revision, raw['revision']);
      expect(zone.state.name, raw['state']);
      expect(zone.queue.length, (raw['queue'] as List).length);
      final track = raw['currentTrack'] as Map<String, dynamic>?;
      if (track == null) {
        expect(zone.currentTrack, isNull);
      } else {
        expect(zone.currentTrack?.title, track['title']);
        expect(zone.currentTrack?.artist, track['artist']);
        expect(zone.currentTrack?.durationSec, track['durationSec']);
      }
    }

    final settings = json['settings'] as Map<String, dynamic>;
    expect(
      snap.settings.libraryScanIntervalMin,
      settings['libraryScanIntervalMin'],
    );
    expect(snap.settings.streamMode.name, settings['streamMode']);
    final library = json['library'] as Map<String, dynamic>;
    expect(snap.library.etag, library['etag']);
    expect(snap.library.localTracks, library['localTracks']);
    final qobuz = json['qobuz'] as Map<String, dynamic>;
    expect(snap.qobuz.authenticated, qobuz['authenticated']);
    expect(snap.qobuz.maxQuality, qobuz['maxQuality']);
    final enrichment = json['enrichment'] as Map<String, dynamic>;
    expect(snap.enrichment?.totalAlbums, enrichment['totalAlbums']);
    final rec = json['recommendations'] as Map<String, dynamic>;
    expect(snap.recommendations?.bundleReady, rec['bundleReady']);
    expect(snap.recommendations?.variant.name, rec['variant']);
  });

  test('PlaylistDetail parses a captured playlist', () {
    final json = _fixture('playlist_detail');
    final detail = PlaylistDetail.fromJson(json);

    expect(detail.summary.id, json['id']);
    expect(detail.summary.name, json['name']);
    expect(detail.summary.source, json['source']);
    expect(detail.summary.isReadOnly, json['isReadOnly']);
    expect(detail.items.length, (json['items'] as List).length);
    final rawItems = (json['items'] as List).cast<Map<String, dynamic>>();
    for (var i = 0; i < detail.items.length; i++) {
      final item = detail.items[i];
      final raw = rawItems[i];
      final track = raw['track'] as Map<String, dynamic>;
      expect(item.id, raw['id']);
      expect(item.position, raw['position']);
      expect(item.track.title, track['title']);
      expect(item.track.artist, track['artist']);
    }
  });
}
