import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/app_font_weights.dart';

class MobileChatWelcome extends StatefulWidget {
  const MobileChatWelcome({
    super.key,
    required this.temporary,
    required this.topInset,
    required this.bottomInset,
    this.footer,
  });

  final bool temporary;
  final double topInset;
  final double bottomInset;
  final Widget? footer;

  @override
  State<MobileChatWelcome> createState() => _MobileChatWelcomeState();
}

class _MobileChatWelcomeState extends State<MobileChatWelcome> {
  late int _hour;
  late final AppLifecycleListener _lifecycle;
  int? _quoteIndex;

  @override
  void initState() {
    super.initState();
    _hour = clock.now().hour;
    _lifecycle = AppLifecycleListener(
      onResume: () {
        final hour = clock.now().hour;
        if (_hour != hour) setState(() => _hour = hour);
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final greeting = switch (_hour) {
      < 5 => l10n.ryanWelcomeLateNight,
      < 12 => l10n.ryanWelcomeMorning,
      < 18 => l10n.ryanWelcomeAfternoon,
      _ => l10n.ryanWelcomeEvening,
    };
    final quotes = [
      l10n.ryanWelcomeQuoteUncertainty,
      l10n.ryanWelcomeQuoteAssumptions,
      l10n.ryanWelcomeQuoteWrite,
      l10n.ryanWelcomeQuoteTime,
      l10n.ryanWelcomeQuotePerspective,
    ];
    final quote = quotes[_quoteIndex ??= Random().nextInt(quotes.length)];

    return Padding(
      padding: EdgeInsets.fromLTRB(26, widget.topInset, 26, widget.bottomInset),
      child: Align(
        alignment: const Alignment(0, -.16),
        child: SingleChildScrollView(
          primary: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 91),
                Text(
                  widget.temporary ? l10n.temporaryChatTitle : greeting,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: colors.onSurface,
                    fontWeight: AppFontWeights.semibold,
                    letterSpacing: -.25,
                  ),
                ),
                const SizedBox(height: 8),
                Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    for (final (hint, visible) in [
                      (quote, !widget.temporary),
                      (l10n.temporaryChatEmptyMessage, widget.temporary),
                    ])
                      Visibility(
                        visible: visible,
                        maintainState: true,
                        maintainAnimation: true,
                        maintainSize: true,
                        child: Text(
                          hint,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                      ),
                  ],
                ),
                if (widget.footer case final action?) ...[
                  const SizedBox(height: 14),
                  action,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
