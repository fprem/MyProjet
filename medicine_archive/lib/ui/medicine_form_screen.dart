import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'brand.dart';

import '../data/models.dart';
import '../data/supply.dart';
import '../data/tags.dart';
import '../l10n/l10n.dart';
import '../scan/label_parser.dart';

/// What the person confirmed in the form.
class MedicineDraft {
  const MedicineDraft({
    required this.name,
    this.quantity,
    this.unit = '',
    this.strength = '',
    this.keepPhoto = false,
    this.photo,
    this.tags = const [],
    this.perDose = 1,
    this.openedOn,
    this.spareBoxes = 0,
  });
  final String name;
  final int? quantity;
  final String unit;
  final String strength;

  /// Whether the box photo shown in the form should be kept.
  final bool keepPhoto;

  /// The photo shown in the form: the one it was opened with, or one the
  /// person added.
  final Uint8List? photo;

  /// The tags picked: fixed ones first, then the person's own.
  final List<String> tags;

  /// For the running-low count: how many each time, the day the open box
  /// was started, and unopened boxes at home.
  final double perDose;
  final DateTime? openedOn;
  final int spareBoxes;
}

/// Lets the person check or type a medicine's name and quantity. Pops with a
/// [MedicineDraft] on Save.
class MedicineFormScreen extends StatefulWidget {
  const MedicineFormScreen({
    super.key,
    required this.title,
    this.initial = const LabelResult.empty(),
    this.notice = const [],
    this.photo,
    this.keepPhoto = false,
    this.addPhoto,
    this.tags = const [],
    this.knownTags = const [],
    this.editing = false,
    this.perDose = 1,
    this.openedOn,
    this.spareBoxes = 0,
  });

  final String title;

  /// The form edits a saved medicine, so leaving it asks only when something
  /// was changed. A new one asks whenever anything was read or typed.
  final bool editing;
  final LabelResult initial;

  /// Lines shown above the form, such as what happened to the photo.
  final List<String> notice;

  /// The box photo, when there is one. The person decides whether to keep
  /// it; [keepPhoto] is where the switch starts.
  final Uint8List? photo;
  final bool keepPhoto;

  /// Takes a photo of the box, when there is none yet.
  final Future<Uint8List?> Function()? addPhoto;

  /// The tags the medicine has when the form opens.
  final List<String> tags;

  /// The person's own tags already used in this profile, offered as chips.
  final List<String> knownTags;

  /// The running-low settings the form opens with. A new medicine is
  /// counted from today.
  final double perDose;
  final DateTime? openedOn;
  final int spareBoxes;

  @override
  State<MedicineFormScreen> createState() => _MedicineFormScreenState();
}

class _MedicineFormScreenState extends State<MedicineFormScreen> {
  late final _name = TextEditingController(text: widget.initial.name);
  late final _quantity = TextEditingController(text: widget.initial.quantity?.toString() ?? '');
  late final _unit = TextEditingController(text: widget.initial.unit);
  late final _strength = TextEditingController(text: widget.initial.strength);
  late double _perDose = widget.perDose;
  late DateTime? _openedOn = widget.editing ? widget.openedOn : (widget.openedOn ?? _today);
  late int _spare = widget.spareBoxes;
  late bool _keepPhoto = widget.keepPhoto;

  static DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  late Uint8List? _photo = widget.photo;
  late final Set<String> _tags = {...widget.tags};
  late final List<String> _custom = MedicineTags.normalize([
    ...widget.knownTags,
    ...widget.tags.where((t) => !MedicineTags.isFixed(t)),
  ]);
  final _newTag = TextEditingController();

  void _toggle(String tag, bool on) => setState(() => on ? _tags.add(tag) : _tags.remove(tag));

  /// Adds the typed tag and picks it. A tag already known, in any case, is
  /// reused as it was first written.
  void _addTag() {
    final typed = _newTag.text.trim();
    if (typed.isEmpty) return;
    final known = _custom.where((t) => t.toLowerCase() == typed.toLowerCase()).firstOrNull;
    setState(() {
      if (known == null) _custom.add(typed);
      _tags.add(known ?? typed);
      _newTag.clear();
    });
  }

  Future<void> _pickOpenedOn() async {
    // A date saved long ago, or ahead of today in another time zone, still
    // has to sit between the first and last day the picker offers.
    final last = _today;
    var first = DateTime(last.year - 2);
    final initial = switch (_openedOn) {
      final d? when d.isAfter(last) => last,
      final d? => d,
      null => last,
    };
    if (initial.isBefore(first)) first = initial;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null && mounted) setState(() => _openedOn = picked);
  }

  Future<void> _takePhoto() async {
    final photo = await widget.addPhoto!();
    if (photo == null || !mounted) return;
    setState(() {
      _photo = photo;
      _keepPhoto = true;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _unit.dispose();
    _strength.dispose();
    _newTag.dispose();
    super.dispose();
  }

  /// The count as it stands in the form, or null.
  Supply? get _supply => Supply.of(_draft);

  /// The medicine as it stands in the form, for the count only.
  Medicine get _draft => Medicine(
    id: '',
    profileId: '',
    name: '',
    quantity: _parsedQuantity,
    unit: _unit.text,
    tags: _tags.toList(),
    perDose: _perDose,
    openedOn: _openedOn,
    spareBoxes: _spare,
  );

  /// How long the box lasts, or what the count still needs.
  String _summary(AppLocalizations l10n, String locale) {
    final today = _today;
    final supply = _supply;
    if (supply == null) {
      return switch (Supply.missing(_draft)) {
        SupplyGap.openedOn => l10n.supplyNeedsOpenedOn,
        SupplyGap.measured => l10n.supplyMeasured,
        _ => l10n.supplyNeeds,
      };
    }
    final end = supply.runsOut;
    final day = (end.year == today.year ? DateFormat.MMMMd(locale) : DateFormat.yMMMMd(locale))
        .format(end);
    return supply.daysLeft(today) <= 0 ? l10n.supplyFinished(day) : l10n.lastsUntil(day);
  }

  int? get _parsedQuantity => int.tryParse(_quantity.text.trim());

  bool get _canSave => _name.text.trim().isNotEmpty;

  bool get _changed =>
      _name.text != (widget.initial.name) ||
      _strength.text != widget.initial.strength ||
      _quantity.text != (widget.initial.quantity?.toString() ?? '') ||
      _unit.text != widget.initial.unit ||
      (widget.editing &&
          (_perDose != widget.perDose ||
              _openedOn != widget.openedOn ||
              _spare != widget.spareBoxes)) ||
      !_sameTags ||
      !identical(_photo, widget.photo) ||
      (_photo != null && _keepPhoto != widget.keepPhoto);

  bool get _sameTags => _tags.length == widget.tags.length && _tags.containsAll(widget.tags);

  bool get _hasContent =>
      [_name, _strength, _quantity, _unit].any((c) => c.text.trim().isNotEmpty) ||
      _tags.isNotEmpty ||
      _photo != null;

  /// Going back would lose something the person hasn't saved.
  bool get _wouldLoseWork => widget.editing ? _changed : _hasContent;

  Future<void> _confirmLeave() async {
    final l10n = context.l10n;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(widget.editing ? l10n.discardChangesTitle : l10n.discardNewTitle),
        content: Text(widget.editing ? l10n.discardChangesMessage : l10n.discardNewMessage),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.keepEditing)),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.discard),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.pop(context);
  }

  void _save() {
    // A tag typed but not yet added with + is meant to be kept.
    _addTag();
    Navigator.pop(
      context,
      MedicineDraft(
        name: _name.text.trim(),
        strength: _strength.text.trim(),
        quantity: _parsedQuantity,
        unit: _unit.text.trim(),
        keepPhoto: _photo != null && _keepPhoto,
        photo: _photo,
        tags: MedicineTags.normalize(_tags),
        perDose: _perDose,
        openedOn: _openedOn,
        spareBoxes: _spare,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return PopScope(
      canPop: !_wouldLoseWork,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        // Save stays in reach however long the form gets.
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(onPressed: _canSave ? _save : null, child: Text(l10n.save)),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 6,
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 16, color: scheme.onSurfaceVariant),
                    Flexible(
                      child: Text(
                        l10n.savedEncrypted,
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (widget.notice.isNotEmpty) ...[
              Card(
                color: scheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.verified_user_outlined, color: scheme.onPrimaryContainer),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            for (final line in widget.notice)
                              Text(
                                line,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              style: theme.textTheme.titleMedium,
              decoration: InputDecoration(
                labelText: l10n.nameLabel,
                helperText: _name.text.trim().isEmpty ? l10n.required : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _strength,
              style: theme.textTheme.titleMedium,
              decoration: InputDecoration(
                labelText: l10n.strengthField,
                hintText: l10n.strengthHint,
                helperText: l10n.strengthHelper,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _quantity,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: theme.textTheme.titleMedium,
                    decoration: InputDecoration(labelText: l10n.quantityField),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _unit,
                    style: theme.textTheme.titleMedium,
                    decoration: InputDecoration(labelText: l10n.unitField, hintText: l10n.unitHint),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            if (_photo == null && widget.addPhoto != null) ...[
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: _takePhoto,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(l10n.addBoxPhoto),
              ),
            ],
            if (_photo case final photo?) ...[
              const SizedBox(height: 20),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile(
                      value: _keepPhoto,
                      onChanged: (v) => setState(() => _keepPhoto = v),
                      title: Text(l10n.keepBoxPhoto),
                      subtitle: Text(l10n.keepBoxPhotoSubtitle),
                      secondary: const Icon(Icons.photo_outlined),
                    ),
                    if (_keepPhoto)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(
                            photo,
                            semanticLabel: l10n.photoOfBox,
                            fit: BoxFit.contain,
                            height: 280,
                            errorBuilder: (_, _, _) => SizedBox(
                              height: 80,
                              child: Center(
                                child: Text(l10n.photoCantShow, style: theme.textTheme.bodyMedium),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            _Label(l10n.whenYouTakeIt),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tag in MedicineTags.fixed)
                  FilterChip(
                    avatar: _tags.contains(tag) ? null : Icon(tagIcon(tag), size: 18),
                    label: Text(l10n.tag(tag)),
                    selected: _tags.contains(tag),
                    onSelected: (on) => _toggle(tag, on),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _Label(l10n.yourTags),
            if (_custom.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tag in _custom)
                    FilterChip(
                      label: Text(tag),
                      selected: _tags.contains(tag),
                      onSelected: (on) => _toggle(tag, on),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _newTag,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _addTag(),
              decoration: InputDecoration(
                labelText: l10n.addTagLabel,
                hintText: l10n.addTagHint,
                suffixIcon: IconButton(
                  tooltip: l10n.addTag,
                  icon: const Icon(Icons.add_rounded),
                  onPressed: _addTag,
                ),
              ),
            ),
            const SizedBox(height: 24),
            _Label(l10n.runningLow),
            _Stepper(
              label: l10n.perDoseLabel,
              value: NumberFormat.decimalPattern(locale).format(_perDose),
              fewer: l10n.fewerPerDose,
              more: l10n.morePerDose,
              onFewer: _perDose > 0.5 ? () => setState(() => _perDose -= 0.5) : null,
              onMore: _perDose < 20 ? () => setState(() => _perDose += 0.5) : null,
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: _pickOpenedOn,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: l10n.openedOnLabel,
                  suffixIcon: _openedOn == null
                      ? const Icon(Icons.event_outlined)
                      : IconButton(
                          tooltip: l10n.clearDate,
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () => setState(() => _openedOn = null),
                        ),
                ),
                child: Text(switch (_openedOn) {
                  final d? => DateFormat.yMMMMd(locale).format(d),
                  null => l10n.openedOnNotSet,
                }, style: theme.textTheme.titleMedium),
              ),
            ),
            const SizedBox(height: 12),
            _Stepper(
              label: l10n.spareBoxesLabel,
              value: '$_spare',
              fewer: l10n.fewerBoxes,
              more: l10n.moreBoxes,
              onFewer: _spare > 0 ? () => setState(() => _spare--) : null,
              onMore: _spare < 50 ? () => setState(() => _spare++) : null,
            ),
            const SizedBox(height: 12),
            Card(
              color: scheme.secondaryContainer,
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  _summary(l10n, locale),
                  style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSecondaryContainer),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

/// A number set with − and + buttons, for small counts.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.fewer,
    required this.more,
    required this.onFewer,
    required this.onMore,
  });
  final String label;
  final String value;
  final String fewer;
  final String more;
  final VoidCallback? onFewer;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: Row(
        children: [
          Expanded(child: Text(value, style: theme.textTheme.titleMedium)),
          IconButton.outlined(
            tooltip: fewer,
            onPressed: onFewer,
            icon: const Icon(Icons.remove_rounded),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: more,
            onPressed: onMore,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
    );
  }
}
