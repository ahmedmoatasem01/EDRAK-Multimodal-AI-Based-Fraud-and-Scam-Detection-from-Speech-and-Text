import 'package:flutter/widgets.dart';

import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/widgets/filter_chip.dart';
import 'package:edrak/design/widgets/search_field.dart';
import 'package:edrak/texts.dart';

/// The search field and the filters above the lists of Chats and Calls.
class ListHead<T> extends StatelessWidget {
  const ListHead({
    required this.search,
    required this.onSearch,
    required this.filters,
    required this.filter,
    required this.onFilter,
    super.key,
  });

  final TextEditingController search;
  final ValueChanged<String> onSearch;
  final Map<T, String> filters;
  final T filter;
  final ValueChanged<T> onFilter;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(
          EdrakSpace.screenSide,
          EdrakSpace.s16,
          EdrakSpace.screenSide,
          EdrakSpace.s6,
        ),
        child: EdrakSearchField(controller: search, onChanged: onSearch),
      ),
      // The chips take a tap in 48 x 48. "All" looks 44 x 34, so the space around them is a little smaller than in the
      // design, and they stand where the picture shows them.
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: EdrakSpace.screenSide - 2,
        ),
        child: Wrap(
          spacing: 7,
          children: [
            for (final MapEntry(:key, :value) in filters.entries)
              EdrakFilterChip(
                value,
                selected: key == filter,
                warning: value == Texts.flagged,
                onTap: () => onFilter(key),
              ),
          ],
        ),
      ),
    ],
  );
}
