// Discover feed shelves, genres and the paged-response envelope.
//
// Split out of models.dart; import that barrel for the full set.

import 'track.dart';

class DiscoverShelfPage {
  const DiscoverShelfPage({
    required this.slug,
    required this.title,
    required this.items,
    required this.hasMore,
    required this.offset,
    required this.limit,
    this.subtitle,
    this.total,
    this.nextOffset,
  });

  final String slug;
  final String title;
  final String? subtitle;
  final List<Album> items;
  final bool hasMore;
  final int? total;
  final int offset;
  final int? nextOffset;
  final int limit;

  factory DiscoverShelfPage.fromJson(Map<String, dynamic> json) {
    return DiscoverShelfPage(
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String?,
      items: ((json['items'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Album.fromJson)
          .toList(growable: false),
      hasMore: json['hasMore'] as bool? ?? false,
      total: (json['total'] as num?)?.toInt(),
      offset: (json['offset'] as num?)?.toInt() ?? 0,
      nextOffset: (json['nextOffset'] as num?)?.toInt(),
      limit: (json['limit'] as num?)?.toInt() ?? 20,
    );
  }
}

class PagedResponse<T> {
  const PagedResponse({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  final List<T> items;
  final int total;
  final int limit;
  final int offset;

  factory PagedResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) fromItem,
  ) {
    return PagedResponse<T>(
      items: ((json['items'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(fromItem)
          .toList(growable: false),
      total: (json['total'] as num?)?.toInt() ?? 0,
      limit: (json['limit'] as num?)?.toInt() ?? 0,
      offset: (json['offset'] as num?)?.toInt() ?? 0,
    );
  }
}

class DiscoverGenre {
  const DiscoverGenre({required this.id, required this.name});

  final int id;
  final String name;

  factory DiscoverGenre.fromJson(Map<String, dynamic> json) {
    return DiscoverGenre(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
    );
  }
}

class DiscoverShelf {
  const DiscoverShelf({
    required this.slug,
    required this.title,
    required this.items,
    required this.hasMore,
    this.subtitle,
  });

  final String slug;
  final String title;
  final String? subtitle;
  final List<Album> items;
  final bool hasMore;

  factory DiscoverShelf.fromJson(Map<String, dynamic> json) {
    return DiscoverShelf(
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String?,
      items: ((json['items'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Album.fromJson)
          .toList(growable: false),
      hasMore: json['hasMore'] as bool? ?? false,
    );
  }
}

class DiscoverFeed {
  const DiscoverFeed({
    required this.connected,
    required this.genres,
    required this.shelves,
  });

  final bool connected;
  final List<DiscoverGenre> genres;
  final List<DiscoverShelf> shelves;

  factory DiscoverFeed.fromJson(Map<String, dynamic> json) {
    return DiscoverFeed(
      connected: json['connected'] as bool? ?? false,
      genres: ((json['genres'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DiscoverGenre.fromJson)
          .toList(growable: false),
      shelves: ((json['shelves'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DiscoverShelf.fromJson)
          .toList(growable: false),
    );
  }
}

class GenreSummary {
  const GenreSummary({
    required this.name,
    required this.albumCount,
    required this.trackCount,
  });

  final String name;
  final int albumCount;
  final int trackCount;

  factory GenreSummary.fromJson(Map<String, dynamic> json) {
    return GenreSummary(
      name: json['name'] as String? ?? '',
      albumCount: (json['albumCount'] as num?)?.toInt() ?? 0,
      trackCount: (json['trackCount'] as num?)?.toInt() ?? 0,
    );
  }
}
