import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/lookup/album_match.dart';
import '../../data/lookup/link_check.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/models/day.dart';
import '../../data/models/season.dart';
import '../../widgets/app_toast.dart';
import 'library_data_screen.dart';
import 'online_links.dart';

/// How many online links the home mentions right now, or null for no
/// mention (Library › Home: online links nudge). At most once a month on
/// each device, and only for ten of them or one that has waited two months;
/// it stays until it is answered or everything was seen, on whatever
/// device.
final linksNudgeProvider = NotifierProvider<LinksNudge, int?>(LinksNudge.new);

class LinksNudge extends Notifier<int?> {
  @override
  int? build() {
    ref.listen(onlineLinksProvider, (_, links) => _look(links));
    final store = ref.watch(linkCheckStoreProvider);
    unawaited(
      store.load().then((_) {
        if (ref.mounted) _look(ref.read(onlineLinksProvider));
      }),
    );
    return null;
  }

  void _look(OnlineLinks links) {
    final count = links.unseen.length;
    if (state != null) {
      state = count == 0 ? null : count;
      return;
    }
    final store = ref.read(linkCheckStoreProvider);
    final today = dayOf(seasonClock());
    if (!store.isLoaded || !mentionsLinks(links.unseen, store.nudged, today)) {
      return;
    }
    store.mentioned(today);
    state = count;
  }

  /// The cross: everything counts as seen.
  void close() {
    state = null;
    unawaited(ref.read(linkCheckerProvider).markSeen());
  }
}

/// The toast over the navigation: "8 online links changed since you last
/// looked".
class LinksNudgeToast extends ConsumerWidget {
  const LinksNudgeToast({super.key});

  static String message(int count) =>
      '${countOf(count, 'online link')} changed since you last looked';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(linksNudgeProvider);
    if (count == null) return const SizedBox.shrink();
    return Semantics(
      container: true,
      liveRegion: true,
      child: AppToast(
        message: message(count),
        action: 'Review',
        onAction: () => unawaited(openLibraryDataScreen(context)),
        onClose: ref.read(linksNudgeProvider.notifier).close,
      ),
    );
  }
}
