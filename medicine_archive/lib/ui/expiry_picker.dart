import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/expiry.dart';
import '../l10n/l10n.dart';

/// Asks for a month and year, as printed on a box: pick the year with the
/// arrows, then tap a month. Pops `(Expiry?,)`: the chosen date, or `(null,)`
/// for No date. Null means the person cancelled.
Future<(Expiry?,)?> pickExpiry(BuildContext context, Expiry? current) {
  return showDialog<(Expiry?,)>(
    context: context,
    builder: (_) => _ExpiryPicker(current: current),
  );
}

class _ExpiryPicker extends StatefulWidget {
  const _ExpiryPicker({required this.current});
  final Expiry? current;

  @override
  State<_ExpiryPicker> createState() => _ExpiryPickerState();
}

class _ExpiryPickerState extends State<_ExpiryPicker> {
  late int _year = widget.current?.year ?? DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final months = DateFormat.MMM(Localizations.localeOf(context).toLanguageTag());
    return AlertDialog(
      title: Text(l10n.expiryPickTitle),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: l10n.previousYear,
                  onPressed: () => setState(() => _year--),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Text('$_year', style: theme.textTheme.headlineSmall),
                IconButton(
                  tooltip: l10n.nextYear,
                  onPressed: () => setState(() => _year++),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var m = 1; m <= 12; m++)
                  ChoiceChip(
                    showCheckmark: false,
                    label: SizedBox(
                      width: 44,
                      child: Text(months.format(DateTime(_year, m)), textAlign: TextAlign.center),
                    ),
                    selected: widget.current == Expiry(_year, m),
                    onSelected: (_) => Navigator.pop(context, (Expiry(_year, m),)),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, (null,)), child: Text(l10n.expiryNone)),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
      ],
    );
  }
}
