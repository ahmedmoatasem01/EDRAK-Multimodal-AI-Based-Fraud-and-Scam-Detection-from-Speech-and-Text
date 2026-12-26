import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'tokens.dart';

/// The ground of a chat: small drawings that repeat, barely visible.
class EdrakWallpaper extends StatefulWidget {
  const EdrakWallpaper({this.child, super.key});

  final Widget? child;

  @override
  State<EdrakWallpaper> createState() => _EdrakWallpaperState();
}

class _EdrakWallpaperState extends State<EdrakWallpaper> {
  PictureInfo? _tile;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final tile = await vg.loadPicture(
      const SvgAssetLoader('assets/images/wallpaper_tile.svg'),
      null,
    );
    if (!mounted) return tile.picture.dispose();
    setState(() => _tile = tile);
  }

  @override
  void dispose() {
    _tile?.picture.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: CustomPaint(painter: _WallpaperPainter(_tile)),
        ),
      ),
      ?widget.child,
    ],
  );
}

class _WallpaperPainter extends CustomPainter {
  const _WallpaperPainter(this.tile);

  final PictureInfo? tile;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas
      ..clipRect(area)
      ..drawRect(area, Paint()..color = EdrakColours.bgChat);
    final tile = this.tile;
    if (tile == null) return;
    // One layer, so lines that cross do not get brighter.
    canvas.saveLayer(
      area,
      Paint()
        ..colorFilter = const ColorFilter.mode(
          EdrakColours.wallInk,
          BlendMode.srcIn,
        ),
    );
    for (var y = 0.0; y < size.height; y += tile.size.height) {
      for (var x = 0.0; x < size.width; x += tile.size.width) {
        canvas
          ..save()
          ..translate(x, y)
          ..drawPicture(tile.picture)
          ..restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WallpaperPainter old) => old.tile != tile;
}
