import 'package:flutter/widgets.dart';

/// One part of the look in one state. The gallery shows it, the picture tests
/// protect it, and the comparison sheet puts it beside the approved picture.
@immutable
class GalleryItem {
  const GalleryItem(this.name, this.builder, {this.width = 390, this.approved});

  final String name;
  final WidgetBuilder builder;

  /// The space the part gets. The screens of the design are 390 wide.
  final double width;

  /// Where the approved pictures show this part. Null for a state that is in no
  /// picture: those need a look at the approval stop.
  final Approved? approved;
}

@immutable
class Approved {
  const Approved(this.screen, this.left, this.top, this.width, this.height);

  /// File name in `design/ui_handoff/screens`, without `.png`.
  final String screen;
  final double left;
  final double top;
  final double width;
  final double height;

  Rect get area => Rect.fromLTWH(left, top, width, height);
}

@immutable
class GallerySection {
  const GallerySection(this.name, this.items);

  final String name;
  final List<GalleryItem> items;
}
