import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'design/logo.dart';
import 'design/theme.dart';
import 'design/tokens.dart';
import 'features/gallery/dev_menu_screen.dart';

class EdrakApp extends StatelessWidget {
  const EdrakApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'EDRAK',
    debugShowCheckedModeBanner: false,
    theme: edrakTheme(),
    home: const _Start(),
  );
}

/// Until the Welcome screen exists (task 2.1). In the dev build a tap on the
/// logo opens the menu of the team.
class _Start extends StatelessWidget {
  const _Start();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: EdrakColours.ground,
    child: Center(
      child: GestureDetector(
        onTap: Config.flavour == 'dev'
            ? () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const DevMenuScreen()),
              )
            : null,
        child: const EdrakLogo(),
      ),
    ),
  );
}
