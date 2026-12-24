import 'dart:io';
import 'dart:ui' as ui;

import 'package:edrak/design/theme.dart';
import 'package:edrak/design/tokens.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/features/gallery/gallery_item.dart';
import 'package:edrak/features/gallery/gallery_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Not a test: it draws every part beside its approved picture, to compare by
/// eye. `EDRAK_SHEET=1 flutter test test/pictures/sheet_test.dart` writes
/// `build/gallery/*.png`. `EDRAK_SHEET=Icons` draws one section.
void main() {
  final wanted = Platform.environment['EDRAK_SHEET'];
  final screens = <String, ui.Image>{};

  for (final section in [...gallerySections, _appIcon]) {
    if (wanted != null && wanted != '1' && wanted != section.name) continue;
    testWidgets(section.name, skip: wanted == null, (tester) async {
      final loader = FontLoader(EdrakType.family)
        ..addFont(rootBundle.load('assets/fonts/ReadexPro-Variable.ttf'));
      await tester.runAsync(() async {
        await loader.load();
        _icon = await _read(
          'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024.png',
        );
        for (final item in section.items) {
          final name = item.approved?.screen;
          if (name == null || screens.containsKey(name)) continue;
          screens[name] = await _read('../design/ui_handoff/screens/$name.png');
        }
      });
      final shadows = debugDisableShadows;
      debugDisableShadows = false;
      tester.view
        ..physicalSize = const Size(1700, 12000)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: edrakTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(reduceMotion: true),
            child: child!,
          ),
          home: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: Material(
                color: EdrakColours.ground,
                child: _Sheet(section, screens),
              ),
            ),
          ),
        ),
      );
      // Pictures of the wallpaper and the icons load outside the test clock.
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
      final box =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await box.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('build/gallery/${section.name.replaceAll(' ', '_')}.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
      });
      debugDisableShadows = shadows;
    });
  }
}

Future<ui.Image> _read(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  return (await codec.getNextFrame()).image;
}

late ui.Image _icon;

/// The icon of the phones is not a widget, so only the sheet can show it.
final _appIcon = GallerySection('App icon', [
  GalleryItem(
    'app icon',
    (context) => ClipRRect(
      borderRadius: BorderRadius.circular(42),
      child: SizedBox.square(
        dimension: 168,
        child: RawImage(image: _icon, fit: BoxFit.contain),
      ),
    ),
    width: 168,
    approved: const Approved('00_brand', 48, 56, 168, 168),
  ),
]);

class _Sheet extends StatelessWidget {
  const _Sheet(this.section, this.screens);

  final GallerySection section;
  final Map<String, ui.Image> screens;

  @override
  Widget build(BuildContext context) {
    final pairs = [
      for (final item in section.items)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              GalleryTile(item),
              const SizedBox(width: 8),
              if (item.approved case final approved?)
                CustomPaint(
                  size: approved.area.size,
                  painter: _Crop(screens[approved.screen]!, approved.area),
                )
              else
                const Text('no picture', style: EdrakType.labelSmall400),
            ],
          ),
        ),
    ];
    final small = section.items.every((item) => item.width <= 100);
    return small
        ? Wrap(children: pairs)
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: pairs,
          );
  }
}

class _Crop extends CustomPainter {
  const _Crop(this.image, this.area);

  final ui.Image image;
  final Rect area;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawImageRect(image, area, Offset.zero & size, Paint());

  @override
  bool shouldRepaint(_Crop old) => false;
}
