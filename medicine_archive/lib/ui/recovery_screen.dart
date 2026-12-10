import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../data/sealer.dart';
import '../l10n/l10n.dart';
import 'brand.dart';

/// Shown instead of the app when the archive can't be opened at start-up.
/// It says why, warns against uninstalling (which would delete the file),
/// and offers to try again or to start again with the old file set aside.
class RecoveryApp extends StatelessWidget {
  const RecoveryApp({
    super.key,
    required this.problem,
    required this.onTryAgain,
    required this.onStartAgain,
    this.locale,
  });

  final ArchiveProblem problem;
  final Future<void> Function() onTryAgain;
  final Future<void> Function() onStartAgain;

  /// The language to show. Null follows the phone.
  final Locale? locale;

  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateTitle: (context) => context.l10n.appTitle,
    locale: locale,
    supportedLocales: appLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    debugShowCheckedModeBanner: false,
    theme: Brand.lightTheme(),
    darkTheme: Brand.darkTheme(),
    home: RecoveryScreen(problem: problem, onTryAgain: onTryAgain, onStartAgain: onStartAgain),
  );
}

class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen({
    super.key,
    required this.problem,
    required this.onTryAgain,
    required this.onStartAgain,
  });

  final ArchiveProblem problem;
  final Future<void> Function() onTryAgain;
  final Future<void> Function() onStartAgain;

  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() work) async {
    setState(() => _busy = true);
    try {
      await work();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startAgain() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.startAgainTitle),
        content: Text(l10n.startAgainMessage),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.startAgain),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _run(widget.onStartAgain);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final why = switch (widget.problem) {
      ArchiveProblem.keyUnavailable => l10n.recoveryKey,
      ArchiveProblem.damaged => l10n.recoveryDamaged,
      ArchiveProblem.unknownFormat => l10n.recoveryUnknownFormat,
      ArchiveProblem.other => l10n.recoveryOther,
    };
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                const Center(child: LogoMark(size: 72)),
                Semantics(
                  header: true,
                  child: Text(
                    l10n.recoveryTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
                Text(why, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
                Text(
                  l10n.recoveryDontUninstall,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                if (_busy)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  FilledButton(
                    onPressed: () => _run(widget.onTryAgain),
                    child: Text(l10n.tryAgain),
                  ),
                  // Starting again can't help when the app itself is too old.
                  if (widget.problem != ArchiveProblem.unknownFormat)
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48)),
                      onPressed: _startAgain,
                      child: Text(l10n.startAgain),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
