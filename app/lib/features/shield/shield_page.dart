import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:edrak/data/backend_provider.dart';
import 'package:edrak/data/local/store.dart';
import 'package:edrak/data/local/store_data.dart';
import 'package:edrak/data/models/values.dart';
import 'package:edrak/design/icons.dart';
import 'package:edrak/design/typography.dart';
import 'package:edrak/design/widgets/empty_state.dart';
import 'package:edrak/design/widgets/pill_button.dart';
import 'package:edrak/features/shell/shell_page.dart';
import 'package:edrak/features/shield/alert_row.dart';
import 'package:edrak/features/shield/protection_card.dart';
import 'package:edrak/router.dart';
import 'package:edrak/texts.dart';

/// Whether EDRAK checks, and the warnings so far.
class ShieldPage extends ConsumerStatefulWidget {
  const ShieldPage({super.key});

  @override
  ConsumerState<ShieldPage> createState() => _ShieldPageState();
}

class _ShieldPageState extends ConsumerState<ShieldPage>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => setState(() {});

  /// Clears the dot (rule R10), but only when the person can see this page. It stays alive behind the other pages, and
  /// there the tickers are off.
  void _see(BuildContext context) {
    final app = WidgetsBinding.instance.lifecycleState;
    if (!TickerMode.valuesOf(context).enabled) return;
    if (app != null && app != AppLifecycleState.resumed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(storeProvider.notifier).seeAlerts();
    });
  }

  /// Help now as long as it holds, otherwise the chat with its card.
  void _open(Alert alert, Chat? chat) {
    final id = alert.decision.conversationId;
    if (alert.decision.level == Level.helpNow && chat?.level == Level.helpNow) {
      context.push(Routes.help(id));
      return;
    }
    ref.read(storeProvider.notifier).showWarning(id);
    context.push(Routes.chat(id));
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider);
    final now = ref.watch(clockProvider)();
    final alerts = data.alerts;
    final protection = protectionOf(data.checking);
    if (alerts.any((alert) => !alert.seen)) _see(context);
    return ShellPage(
      title: Texts.shield,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          sliver: SliverToBoxAdapter(child: ProtectionCard(data.checking)),
        ),
        if (alerts.isNotEmpty) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 4),
            sliver: SliverToBoxAdapter(
              child: Semantics(
                header: true,
                child: Text(
                  Texts.recent,
                  style: EdrakType.body600.copyWith(height: 24 / 16),
                ),
              ),
            ),
          ),
          SliverList.builder(
            itemCount: alerts.length,
            itemBuilder: (context, index) {
              final alert = alerts[index];
              final chat = data.chats[alert.decision.conversationId];
              return AlertRow(
                alert: alert,
                person: chat == null ? null : data.personOf(chat),
                now: now,
                onTap: () => _open(alert, chat),
              );
            },
          ),
        ] else if (data.loaded && protection == Protection.on)
          // "Good." would be too much while something is not checked.
          const SliverToBoxAdapter(
            child: EdrakEmptyState(Texts.noWarnings, icon: EdrakIcons.shield),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          sliver: SliverToBoxAdapter(
            child: EdrakPillButton(
              Texts.reportScam,
              icon: EdrakIcons.flag,
              kind: EdrakPillKind.secondary,
              small: true,
              onTap: () => context.push(Routes.missedScams),
            ),
          ),
        ),
      ],
    );
  }
}
