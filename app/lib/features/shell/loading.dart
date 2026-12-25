import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:edrak/data/local/store.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/waiting.dart';
import 'package:edrak/texts.dart';

/// In the place of a list that has not come yet. It never says that the list is empty, and when it takes long it says
/// why.
class LoadingList extends ConsumerStatefulWidget {
  const LoadingList({
    this.count = 5,
    this.side = EdrakSpace.screenSide,
    super.key,
  });

  final int count;
  final double side;

  /// Every start is without a connection for a moment. That is not worth a word.
  static const offlineAfter = Duration(seconds: 3);
  static const slowAfter = Duration(seconds: 8);

  @override
  ConsumerState<LoadingList> createState() => _LoadingListState();
}

class _LoadingListState extends ConsumerState<LoadingList> {
  final _timers = <Timer>[];
  bool _offlineCounts = false;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _timers
      ..add(
        Timer(
          LoadingList.offlineAfter,
          () => setState(() => _offlineCounts = true),
        ),
      )
      ..add(Timer(LoadingList.slowAfter, () => setState(() => _slow = true)));
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(storeProvider.select((data) => data.online));
    final line = switch (online) {
      false when _offlineCounts => Texts.offline,
      true when _slow => Texts.slow,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (line != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.side,
                vertical: EdrakSpace.s8,
              ),
              child: Text(
                line,
                style: EdrakType.label400.copyWith(color: EdrakColours.ink2),
              ),
            ),
          ),
        EdrakAfterMoment(
          child: Semantics(
            label: Texts.loading,
            child: EdrakLoadingRows(count: widget.count, side: widget.side),
          ),
        ),
      ],
    );
  }
}
