import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/archive_repository.dart';
import '../data/backup.dart';
import '../l10n/l10n.dart';

/// Where backup files go and come from: the phone's file chooser in the
/// app, a fake in tests.
abstract interface class BackupFiles {
  /// Asks where to save [bytes]. False when the person cancelled.
  Future<bool> save(String fileName, Uint8List bytes);

  /// Asks for a backup file to open. Null when the person cancelled.
  Future<Uint8List?> pick();
}

const _minPassword = 6;

/// Export backup: asks for a password, then saves the encrypted file.
Future<void> exportBackup(
  BuildContext context,
  ArchiveRepository repository,
  BackupFiles files,
  BackupCodec codec,
) async {
  final password = await showDialog<String>(
    context: context,
    builder: (_) => const _NewPasswordDialog(),
  );
  if (password == null || !context.mounted) return;
  final now = DateTime.now();
  try {
    final bytes = await _working(context, () async {
      return codec.seal(await repository.exportData(), password);
    });
    if (bytes == null || !context.mounted) return;
    String two(int n) => n.toString().padLeft(2, '0');
    final name = 'medicine-archive-${now.year}-${two(now.month)}-${two(now.day)}.mabk';
    if (!await files.save(name, bytes)) return;
  } catch (_) {
    if (context.mounted) _say(context, context.l10n.exportFailed);
    return;
  }
  // Only this phone's note of the backup; the backup itself is already saved.
  await saved(repository.markBackedUp(now));
  if (context.mounted) _say(context, context.l10n.backupSaved);
}

/// Import backup: picks a file, asks its password, and after a check
/// replaces what is on this phone.
Future<void> importBackup(
  BuildContext context,
  ArchiveRepository repository,
  BackupFiles files,
  BackupCodec codec,
) async {
  final Uint8List? picked;
  try {
    picked = await files.pick();
  } catch (_) {
    if (context.mounted) _say(context, context.l10n.importFailed);
    return;
  }
  if (picked case final file? when context.mounted) {
    await _importFile(context, repository, file, codec);
  }
}

Future<void> _importFile(
  BuildContext context,
  ArchiveRepository repository,
  Uint8List file,
  BackupCodec codec,
) async {
  final backup = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (_) => _OpenBackupDialog(file: file, codec: codec),
  );
  if (backup == null || !context.mounted) return;
  final summary = BackupSummary.of(backup);
  final hasData = repository.profiles.isNotEmpty;
  if (hasData && !await _confirmReplace(context, summary)) return;
  if (!context.mounted) return;
  try {
    await repository.importData(backup);
  } on BackupException catch (e) {
    if (context.mounted) _say(context, context.l10n.backupProblem(e));
    return;
  } catch (_) {
    if (context.mounted) _say(context, context.l10n.importFailed);
    return;
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(context.l10n.backupImported(_count(context, summary)))));
}

void _say(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

String _count(BuildContext context, BackupSummary s) {
  final l10n = context.l10n;
  return l10n.backupCounts(l10n.profilesCount(s.profiles), l10n.medicineCount(s.medicines));
}

Future<bool> _confirmReplace(BuildContext context, BackupSummary summary) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l10n.replaceTitle),
      content: Text(context.l10n.replaceMessage(_count(context, summary))),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
          onPressed: () => Navigator.pop(context, true),
          child: Text(context.l10n.replace),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Runs [work] behind a "Working…" dialog, as the password takes a moment.
Future<T?> _working<T>(BuildContext context, Future<T> Function() work) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          spacing: 20,
          children: [const CircularProgressIndicator(), Text(context.l10n.encrypting)],
        ),
      ),
    ),
  );
  try {
    return await work();
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

class _NewPasswordDialog extends StatefulWidget {
  const _NewPasswordDialog();

  @override
  State<_NewPasswordDialog> createState() => _NewPasswordDialogState();
}

class _NewPasswordDialogState extends State<_NewPasswordDialog> {
  final _password = TextEditingController();
  final _repeat = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  String? get _problem {
    if (_password.text.length < _minPassword) return context.l10n.atLeastChars(_minPassword);
    if (_repeat.text.isNotEmpty && _repeat.text != _password.text) {
      return context.l10n.passwordsDontMatch;
    }
    return null;
  }

  bool get _ok => _problem == null && _repeat.text == _password.text;

  @override
  Widget build(BuildContext context) {
    final problem = _password.text.isEmpty && _repeat.text.isEmpty ? null : _problem;
    final l10n = context.l10n;
    return _FollowsKeyboard(
      AlertDialog(
        // Boxes and buttons scroll together: see _ScrollingActions.
        scrollable: true,
        title: Text(l10n.exportBackup),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(l10n.exportBackupMessage),
            TextField(
              controller: _password,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(labelText: l10n.password),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              controller: _repeat,
              obscureText: true,
              decoration: InputDecoration(labelText: l10n.repeatPassword, errorText: problem),
              onChanged: (_) => setState(() {}),
            ),
            _ScrollingActions([
              TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
                onPressed: _ok ? () => Navigator.pop(context, _password.text) : null,
                child: Text(l10n.export),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _OpenBackupDialog extends StatefulWidget {
  const _OpenBackupDialog({required this.file, required this.codec});
  final Uint8List file;
  final BackupCodec codec;

  @override
  State<_OpenBackupDialog> createState() => _OpenBackupDialogState();
}

class _OpenBackupDialogState extends State<_OpenBackupDialog> {
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final l10n = context.l10n;
    try {
      final backup = await widget.codec.open(widget.file, _password.text);
      if (mounted) Navigator.pop(context, backup);
    } on BackupException catch (e) {
      _fail(l10n.backupProblem(e));
    } catch (_) {
      _fail(l10n.backupDamaged);
    }
  }

  void _fail(String error) {
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _FollowsKeyboard(
      AlertDialog(
        // Boxes and buttons scroll together: see _ScrollingActions.
        scrollable: true,
        title: Text(l10n.importBackup),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(l10n.typeBackupPassword),
            TextField(
              controller: _password,
              obscureText: true,
              autofocus: true,
              enabled: !_busy,
              decoration: InputDecoration(labelText: l10n.password, errorText: _error),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _password.text.isEmpty || _busy ? null : _open(),
            ),
            if (_busy) const LinearProgressIndicator(),
            _ScrollingActions([
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
                onPressed: _password.text.isEmpty || _busy ? null : _open,
                child: Text(l10n.open),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Makes room for the keyboard at once. A dialog does it with a short
/// animation, and the box being typed in is scrolled into view before the
/// dialog has finished shrinking, so it could end up cut off at the bottom.
class _FollowsKeyboard extends StatelessWidget {
  const _FollowsKeyboard(this.dialog);
  final Widget dialog;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: MediaQuery.removeViewInsets(context: context, removeBottom: true, child: dialog),
    );
  }
}

/// A password dialog's buttons, placed under its boxes inside the part that
/// scrolls. A dialog's own buttons stay pinned to its bottom, so when the
/// keyboard leaves little room they ended up on top of the password boxes:
/// here they scroll away under them instead, as the list does with the
/// profile footer.
class _ScrollingActions extends StatelessWidget {
  const _ScrollingActions(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: OverflowBar(
        alignment: MainAxisAlignment.end,
        overflowAlignment: OverflowBarAlignment.end,
        spacing: 8,
        overflowSpacing: 8,
        children: children,
      ),
    );
  }
}
