import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../app.dart';
import '../data/archive_repository.dart';
import '../data/backup.dart';
import '../l10n/l10n.dart';
import '../scan/barcode_scan.dart';
import '../scan/photo_scanner.dart';
import 'backup_flow.dart';
import 'brand.dart';
import 'empty_state.dart';
import 'profile_screen.dart';

class ProfilesScreen extends StatelessWidget {
  const ProfilesScreen({
    super.key,
    required this.repository,
    required this.scanner,
    required this.takePhoto,
    this.scanBarcode,
    this.backupFiles,
    this.backupCodec = const BackupCodec(),
    this.canUsePhoneColours = false,
  });

  final ArchiveRepository repository;
  final MedicineScanner scanner;
  final TakePhoto takePhoto;
  final ScanBarcode? scanBarcode;
  final BackupFiles? backupFiles;
  final BackupCodec backupCodec;

  /// Whether the phone offers wallpaper colours, so the switch can show.
  final bool canUsePhoneColours;

  Future<void> _createProfile(BuildContext context) async {
    final name = await showDialog<String>(context: context, builder: (_) => const _NewProfileDialog());
    if (name != null) await saved(repository.createProfile(name));
  }

  void _open(BuildContext context, Profile profile) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ProfileScreen(
        repository: repository,
        profile: profile,
        scanner: scanner,
        takePhoto: takePhoto,
        scanBarcode: scanBarcode,
      ),
    ),
  );

  Future<void> _confirmExit(BuildContext context) async {
    final l10n = context.l10n;
    final exit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.exitAppTitle),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.no)),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.ok),
          ),
        ],
      ),
    );
    if (exit == true) await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    // The first screen: back here would close the app, so ask first.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit(context);
      },
      child: Scaffold(
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: FloatingActionButton.extended(
          heroTag: null,
          onPressed: () => _createProfile(context),
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: Text(l10n.newProfile),
        ),
        body: ListenableBuilder(
          listenable: repository,
          builder: (context, _) {
            final profiles = repository.profiles;
            return CustomScrollView(
              slivers: [
                SliverAppBar.large(
                  title: Row(
                    spacing: 12,
                    children: [
                      const LogoMark(size: 36),
                      Flexible(child: Text(l10n.appTitle, overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                  actions: [
                    if (backupFiles != null || canUsePhoneColours)
                      PopupMenuButton<void>(
                        tooltip: l10n.moreOptions,
                        itemBuilder: (_) => [
                          if (backupFiles case final files?) ...[
                            PopupMenuItem(
                              onTap: () => exportBackup(context, repository, files, backupCodec),
                              enabled: profiles.isNotEmpty,
                              child: Text(l10n.exportBackup),
                            ),
                            PopupMenuItem(
                              onTap: () => importBackup(context, repository, files, backupCodec),
                              child: Text(l10n.importBackup),
                            ),
                          ],
                          if (canUsePhoneColours)
                            CheckedPopupMenuItem(
                              checked: repository.phoneColours,
                              onTap: () => saved(repository.setPhoneColours(!repository.phoneColours)),
                              child: Text(l10n.usePhoneColours),
                            ),
                        ],
                      ),
                  ],
                ),
                if (profiles.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      title: l10n.noProfilesTitle,
                      message: l10n.noProfilesMessage,
                      action: switch (backupFiles) {
                        final files? => OutlinedButton.icon(
                          onPressed: () => importBackup(context, repository, files, backupCodec),
                          icon: const Icon(Icons.settings_backup_restore_rounded),
                          label: Text(l10n.importABackup),
                        ),
                        null => null,
                      },
                    ),
                  )
                else ...[
                  if (backupFiles case final files? when repository.needsBackupReminder(DateTime.now()))
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      sliver: SliverToBoxAdapter(
                        child: _BackupReminder(
                          lastBackupAt: repository.lastBackupAt,
                          onExport: () => exportBackup(context, repository, files, backupCodec),
                          onLater: () => saved(repository.snoozeBackupReminder(DateTime.now())),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        l10n.profilesHeading,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
                    sliver: SliverList.separated(
                      itemCount: profiles.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final profile = profiles[i];
                        final count = repository.medicinesOf(profile.id).length;
                        return _ProfileCard(profile: profile, count: count, onTap: () => _open(context, profile));
                      },
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.profile, required this.count, required this.onTap});

  final Profile profile;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: ListTile(
        minTileHeight: 80,
        onTap: onTap,
        leading: ExcludeSemantics(
          child: Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(16)),
            child: Text(
              profile.name.characters.first.toUpperCase(),
              style: theme.textTheme.titleLarge?.copyWith(color: scheme.onPrimaryContainer),
            ),
          ),
        ),
        title: Text(profile.name, style: theme.textTheme.titleLarge),
        subtitle: Text(context.l10n.medicineCount(count)),
        trailing: Icon(Icons.arrow_forward_rounded, color: scheme.onSurfaceVariant),
      ),
    );
  }
}

class _NewProfileDialog extends StatefulWidget {
  const _NewProfileDialog();

  @override
  State<_NewProfileDialog> createState() => _NewProfileDialogState();
}

class _NewProfileDialogState extends State<_NewProfileDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isNotEmpty) Navigator.pop(context, _name.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.newProfile),
      content: TextField(
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: l10n.nameLabel),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
          onPressed: _name.text.trim().isEmpty ? null : _submit,
          child: Text(l10n.create),
        ),
      ],
    );
  }
}

/// Asks for a backup when there is none, or the last one is old and
/// things changed since.
class _BackupReminder extends StatelessWidget {
  const _BackupReminder({required this.lastBackupAt, required this.onExport, required this.onLater});

  final DateTime? lastBackupAt;
  final VoidCallback onExport;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final text = switch (lastBackupAt) {
      final d? => l10n.backupReminderOld(DateFormat.yMMMMd(locale).format(d)),
      null => l10n.backupReminderNever,
    };
    return Card(
      key: const ValueKey('backup-reminder'),
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Icon(Icons.settings_backup_restore_rounded, color: scheme.onSecondaryContainer),
                Expanded(
                  child: Text(text, style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSecondaryContainer)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
                  onPressed: onLater,
                  child: Text(l10n.later),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
                  onPressed: onExport,
                  child: Text(l10n.exportNow),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
