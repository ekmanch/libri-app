import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../library_providers.dart';
import 'artwork_providers.dart';
import 'large_cover.dart';
import 'large_cover_providers.dart';

/// An image's size in pixels.
typedef CoverSize = ({int width, int height});

/// The size of the cover at a URL (or of one of the owner's own files), as
/// Entry › Album match review compares two: of the larger version where the
/// source has one, fetched when it is not on the phone yet. Null when there
/// is no image to be had.
final coverSizeProvider = FutureProvider.autoDispose.family<CoverSize?, String>(
  (ref, url) async {
    final images = ref.watch(imageCacheProvider);
    final largeImages = ref.watch(largeImageCacheProvider);
    final large = largeCoverUrl(url, square: true);
    final image =
        (large == null ? null : await largeImages.get(large, retry: true)) ??
        await images.get(url);
    if (image == null) return null;
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(
        await image.file.readAsBytes(),
      );
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      final size = (width: descriptor.width, height: descriptor.height);
      descriptor.dispose();
      buffer.dispose();
      return size;
    } on Object {
      // Not an image, or gone from the cache meanwhile.
      return null;
    }
  },
  retry: (_, _) => null,
);

/// The URL (or "repo:" file) of the cover the entry `entryId` shows, or
/// null when it shows its placeholder.
final entryCoverUrlProvider = FutureProvider.autoDispose
    .family<String?, String>((ref, entryId) async {
      // Only what the cover follows, so a rating does not ask again.
      ref.watch(
        libraryProvider.select((library) {
          final entry = library.value?.entryById(entryId);
          return (entry?.source, entry?.coverFrom, entry?.title);
        }),
      );
      final entry = ref.read(libraryProvider).value?.entryById(entryId);
      if (entry == null) return null;
      return ref.watch(artworkResolverProvider).coverUrl(entry);
    }, retry: (_, _) => null);
