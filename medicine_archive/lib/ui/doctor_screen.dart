import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/archive_repository.dart';
import '../data/tags.dart';
import '../l10n/l10n.dart';
import 'brand.dart';

/// Keeps the phone's screen on (Android); see MainActivity.
const _screen = MethodChannel('medicine_archive/screen');

/// What a person takes, to hand across a desk to a doctor or pharmacist:
/// the name, today's date and every medicine being taken, in large type,
/// grouped by the time of day. Read only. The screen stays on while it is
/// open, and it can be turned sideways.
class DoctorScreen extends StatefulWidget {
  const DoctorScreen({super.key, required this.repository, required this.profile});

  final ArchiveRepository repository;
  final Profile profile;

  @override
  State<DoctorScreen> createState() => _DoctorScreenState();
}

class _DoctorScreenState extends State<DoctorScreen> {
  bool _sideways = false;

  @override
  void initState() {
    super.initState();
    _keepOn(true);
  }

  @override
  void dispose() {
    _keepOn(false);
    SystemChrome.setPreferredOrientations(const []);
    super.dispose();
  }

  static Future<void> _keepOn(bool on) async {
    try {
      await _screen.invokeMethod<void>('keepOn', on);
    } on MissingPluginException {
      // Not on Android (tests, the browser demo): nothing to keep on.
    } on PlatformException {
      // Showing the page matters more than the screen staying on.
    }
  }

  void _turn() {
    setState(() => _sideways = !_sideways);
    SystemChrome.setPreferredOrientations(
      _sideways
          ? const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : const [DeviceOrientation.portraitUp],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final taking = widget.repository.medicinesOf(widget.profile.id);
    final today = DateFormat.yMMMMd(
      Localizations.localeOf(context).toString(),
    ).format(DateTime.now());
    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      appBar: AppBar(
        backgroundColor: scheme.surfaceContainerLowest,
        actions: [
          IconButton(
            tooltip: _sideways ? l10n.turnUpright : l10n.turnSideways,
            icon: Icon(
              _sideways ? Icons.stay_current_portrait_rounded : Icons.screen_rotation_rounded,
            ),
            onPressed: _turn,
          ),
        ],
      ),
      body: ListView(
        key: const ValueKey('doctor-page'),
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 40),
        children: [
          Text(
            widget.profile.name,
            style: theme.textTheme.displaySmall?.copyWith(color: scheme.onSurface),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.doctorDate(today),
            style: theme.textTheme.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          if (taking.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Text(
                l10n.notTakingAny(widget.profile.name),
                style: theme.textTheme.headlineSmall,
              ),
            )
          else
            for (final g in groupByTag(taking)) _Section(group: g),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.group});
  final TagGroup group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colours = Brand.sectionColours(group.tag, theme.brightness);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Row(
              spacing: 12,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colours.tint,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SizedBox.square(
                    dimension: 36,
                    child: Icon(tagIcon(group.tag), size: 20, color: colours.ink),
                  ),
                ),
                Flexible(
                  child: Text(context.l10n.group(group.tag), style: theme.textTheme.titleLarge),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          for (final m in group.medicines)
            Container(
              padding: const EdgeInsets.fromLTRB(48, 12, 0, 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.name,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                    ),
                  ),
                  // What a doctor needs: the strength and how much each time,
                  // for medicines taken at set times of day.
                  if ([
                        if (m.strength.isNotEmpty) m.strength,
                        if (m.tags.any(MedicineTags.isFixed))
                          context.l10n.perDoseEachTime(
                            NumberFormat.decimalPattern(
                              Localizations.localeOf(context).toLanguageTag(),
                            ).format(m.perDose),
                          ),
                      ]
                      case final details when details.isNotEmpty)
                    Text(
                      details.join(' · '),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 19,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
