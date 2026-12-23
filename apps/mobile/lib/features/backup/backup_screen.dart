import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../assistant/voice_language.dart';
import '../health/health_book.dart';
import '../health/medical_records.dart';
import '../islam/islam_settings.dart';
import '../islam/prayer_log.dart';
import '../quran/quran_screens.dart' show quranProgressProvider;
import '../shopping/shop_links.dart';
import '../../services/remote_config.dart' show announcementsProvider;
import '../../app/providers.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../security/lock_screen.dart';
import '../settings/settings_screens.dart' show appVersion;
import 'backup_service.dart';
import 'drive_backup.dart';
import '../daily/daily_book.dart';
import '../daily/day_messages.dart';

final backupServiceProvider = Provider((ref) => BackupService(
      ref.watch(databaseProvider),
      appVersion: appVersion,
      dataDir: getApplicationSupportDirectory,
      loadFileKey: () => ref.read(securityServiceProvider).fileKey(),
    ));

String backupErrorText(BuildContext context, Object e) => switch (e) {
      BackupException(code: 'wrong_password') => context.tr('The password is wrong, or the file is damaged.'),
      BackupException(code: 'not_backup') => context.tr('This is not a Zahi Life backup file.'),
      BackupException(code: 'newer_version') => context.tr('This backup was made by a newer version of Zahi Life. Update the app first.'),
      BackupException(code: 'weak_password') => context.tr('Use a password of at least 8 characters.'),
      _ => context.tr('This backup could not be read. Nothing was changed.'),
    };

class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final fmt = ref.watch(fmtProvider);
    final t = Theme.of(context);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Backup and restore'))),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
        SectionCard(
          title: context.tr('Make a backup'),
          icon: Icons.backup_outlined,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(context.tr(
                'Your data is saved into one file locked with a password you choose. Keep the file somewhere safe, such as Google Drive or a computer. '
                'Without the password, nobody can open it, including us.')),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => showFormSheet<void>(context, (_) => const _CreateBackupSheet()),
              icon: const Icon(Icons.lock_outline),
              label: Text(context.tr('Create backup')),
            ),
          ]),
        ),
        if (ref.watch(flagsProvider).value?.driveBackup ?? true) const _DriveBackupCard(),
        SectionCard(
          title: context.tr('Restore from a backup'),
          icon: Icons.restore,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(context.tr('You will see what the backup holds before anything changes. Restoring replaces the data on this phone.')),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _startRestore(context, ref),
              icon: const Icon(Icons.file_open_outlined),
              label: Text(context.tr('Choose backup file')),
            ),
          ]),
        ),
        SectionCard(
          title: context.tr('Recent backups'),
          icon: Icons.history,
          child: StreamWidget<List<BackupRow>>(
            create: () => (db.select(db.backups)
                  ..orderBy([(b) => OrderingTerm.desc(b.createdAt)])
                  ..limit(5))
                .watch(),
            builder: (c, list) => list.isEmpty
                ? Text(c.tr('No backup made on this phone yet.'), style: t.textTheme.bodyMedium)
                : Column(children: [
                    for (final b in list)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.inventory_2_outlined),
                        title: Text(fmt.dateTime(b.createdAt)),
                        subtitle: Text(c.tr('{n} records · {kb} KB', {'n': b.recordCount, 'kb': (b.sizeBytes / 1024).ceil()})),
                      ),
                  ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            context.tr('Your PIN and the phone\'s own keys are never put in a backup. After restoring on a new phone, set your PIN again.'),
            style: t.textTheme.bodySmall,
          ),
        ),
      ]),
    );
  }

  Future<void> _startRestore(BuildContext context, WidgetRef ref) async {
    if (!await unlockOnce(context, ref)) return;
    final f = await FilePicker.pickFile();
    if (f == null || !context.mounted) return;
    final bytes = await f.xFile.readAsBytes();
    if (!context.mounted) return;
    await showFormSheet<void>(context, (_) => _RestoreSheet(bytes: bytes));
  }
}

class _CreateBackupSheet extends ConsumerStatefulWidget {
  const _CreateBackupSheet();
  @override
  ConsumerState<_CreateBackupSheet> createState() => _CreateBackupSheetState();
}

class _CreateBackupSheetState extends ConsumerState<_CreateBackupSheet> {
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  bool _files = true;
  bool _busy = false;
  bool _show = false;
  Uint8List? _result;

  @override
  void dispose() {
    _pw.dispose();
    _pw2.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_pw.text.length < BackupService.minPasswordLength) {
      return showSnack(context, context.tr('Use a password of at least 8 characters.'));
    }
    if (_pw.text != _pw2.text) return showSnack(context, context.tr('The two passwords do not match.'));
    setState(() => _busy = true);
    try {
      final bytes = await ref.read(backupServiceProvider).create(_pw.text, includeFiles: _files);
      _pw.clear();
      _pw2.clear();
      setState(() => _result = bytes);
    } catch (e) {
      if (mounted) showSnack(context, backupErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final uri = await FilePicker.saveFile(fileName: BackupService.suggestedFileName(), bytes: _result!);
    if (uri != null && mounted) {
      showSnack(context, context.tr('Backup saved'));
      Navigator.pop(context);
    }
  }

  Future<void> _share() async {
    final tmp = await getTemporaryDirectory();
    final f = File(p.join(tmp.path, BackupService.suggestedFileName()));
    await f.writeAsBytes(_result!, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'application/octet-stream')]));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    if (_result != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Icon(Icons.check_circle, size: 48, color: t.colorScheme.secondary),
        const SizedBox(height: 8),
        Text(context.tr('Backup ready ({kb} KB)', {'kb': (_result!.length / 1024).ceil()}),
            style: t.textTheme.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(context.tr('Save it now. Remember the password: it cannot be recovered.'), textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save_alt), label: Text(context.tr('Save to phone'))),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: _share, icon: const Icon(Icons.share_outlined), label: Text(context.tr('Send to Drive or another app'))),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('Create backup'), style: t.textTheme.titleLarge),
      const SizedBox(height: 12),
      TextField(
        controller: _pw,
        obscureText: !_show,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: context.tr('Backup password'),
          helperText: context.tr('At least 8 characters. Write it down somewhere safe.'),
          suffixIcon: IconButton(
            tooltip: _show ? context.tr('Hide') : context.tr('Show'),
            icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
            onPressed: () => setState(() => _show = !_show),
          ),
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _pw2,
        obscureText: !_show,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(labelText: context.tr('Type the password again')),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _files,
        onChanged: (v) => setState(() => _files = v),
        title: Text(context.tr('Include document files')),
        subtitle: Text(context.tr('Makes the backup larger.')),
      ),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: _busy ? null : _create,
        child: _busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Text(context.tr('Create backup')),
      ),
    ]);
  }
}

/// Opens the restore preview for a backup file that came from elsewhere
/// (Google Drive, cloud copy).
Future<void> showRestoreFromBytes(BuildContext context, Uint8List bytes) =>
    showFormSheet<void>(context, (_) => _RestoreSheet(bytes: bytes));

class _RestoreSheet extends ConsumerStatefulWidget {
  const _RestoreSheet({required this.bytes});
  final Uint8List bytes;
  @override
  ConsumerState<_RestoreSheet> createState() => _RestoreSheetState();
}

class _RestoreSheetState extends ConsumerState<_RestoreSheet> {
  final _pw = TextEditingController();
  BackupPreview? _preview;
  bool _busy = false;

  static const _labels = {
    'transactions': 'Money entries',
    'tasks': 'Tasks',
    'notes': 'Notes',
    'diary_entries': 'Diary entries',
    'reminders': 'Reminders',
    'shopping_items': 'Shopping items',
    'documents': 'Documents',
    'habits': 'Habits',
    'goals': 'Goals',
    'vehicles': 'Vehicles',
    'family_members': 'Family members',
  };

  Future<void> _open() async {
    setState(() => _busy = true);
    try {
      final p = await ref.read(backupServiceProvider).inspect(widget.bytes, _pw.text);
      _pw.clear();
      setState(() => _preview = p);
    } catch (e) {
      if (mounted) showSnack(context, backupErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final word = context.tr('RESTORE');
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.tr('Replace the data on this phone?')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c.tr('Everything now on this phone is replaced by the backup. A safety copy of the current data is kept on the phone first.')),
          const SizedBox(height: 8),
          Text(c.tr('Type {word} to confirm.', {'word': word})),
          TextField(controller: ctrl, autofocus: true),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim() == word), child: Text(c.tr('Restore'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(notificationServiceProvider).cancelAll();
      await ref.read(backupServiceProvider).restore(_preview!);
      await ref.read(settingsProvider.notifier).reload();
      _forgetLoadedData(ref);
      try {
        await ref.read(reminderSchedulerProvider).sync();
        await ref.read(geofenceServiceProvider).syncWithOs();
      } catch (_) {}
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, context.tr('Backup restored'));
      context.go('/home');
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showSnack(context, backupErrorText(context, e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final fmt = ref.watch(fmtProvider);
    final p = _preview;
    if (p == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.tr('Open backup'), style: t.textTheme.titleLarge),
        const SizedBox(height: 12),
        TextField(
          controller: _pw,
          obscureText: true,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(labelText: context.tr('Backup password')),
          onSubmitted: (_) => _open(),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _busy ? null : _open, child: Text(context.tr('Open'))),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('This backup holds'), style: t.textTheme.titleLarge),
      const SizedBox(height: 4),
      Text(context.tr('Made on {date}', {'date': fmt.dateTime(p.createdAt)}), style: t.textTheme.bodySmall),
      const SizedBox(height: 8),
      for (final e in _labels.entries)
        if ((p.counts[e.key] ?? 0) > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [Expanded(child: Text(context.tr(e.value))), Text('${p.counts[e.key]}')]),
          ),
      if (p.fileCount > 0)
        Row(children: [Expanded(child: Text(context.tr('Document files'))), Text('${p.fileCount}')]),
      const Divider(height: 24),
      Text(context.tr('{n} records in total', {'n': p.recordCount})),
      const SizedBox(height: 16),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: t.colorScheme.error, foregroundColor: t.colorScheme.onError),
        onPressed: _busy ? null : _restore,
        icon: const Icon(Icons.restore),
        label: Text(context.tr('Restore this backup')),
      ),
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('Cancel'))),
    ]);
  }
}


String driveErrorText(BuildContext context, String? code) => switch (code) {
      null => '',
      'no_password' || 'not_connected' => context.tr('Google Drive backup is not set up. Connect it again.'),
      'sign_in_needed' => context.tr('Google needs you to allow access again. Tap Back up now.'),
      'weak_password' => context.tr('Use a password of at least 8 characters.'),
      _ => context.tr('The last Drive backup did not finish. Check the internet and try again.'),
    };

/// Backup to the user's own Google Drive: once by button, or automatically.
class _DriveBackupCard extends ConsumerStatefulWidget {
  const _DriveBackupCard();
  @override
  ConsumerState<_DriveBackupCard> createState() => _DriveBackupCardState();
}

class _DriveBackupCardState extends ConsumerState<_DriveBackupCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } on DriveBackupException catch (e) {
      if (mounted) showSnack(context, driveErrorText(context, e.code));
    } on BackupException catch (e) {
      if (mounted) showSnack(context, backupErrorText(context, e));
    } catch (_) {
      if (mounted) showSnack(context, driveErrorText(context, 'drive_error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backupNow() => _run(() async {
        await ref.read(driveBackupServiceProvider).backupNow();
        if (mounted) showSnack(context, context.tr('Backup saved to Google Drive'));
      });

  Future<void> _restore() async {
    if (!await unlockOnce(context, ref)) return;
    List<DriveFile> files = const [];
    await _run(() async => files = await ref.read(driveBackupServiceProvider).listBackups());
    if (!mounted) return;
    if (files.isEmpty) return showSnack(context, context.tr('No backup found on Google Drive yet.'));
    final fmt = ref.read(fmtProvider);
    final pick = await showModalBottomSheet<DriveFile>(
      useRootNavigator: true,
      context: context,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          ListTile(title: Text(c.tr('Choose a backup'), style: Theme.of(c).textTheme.titleMedium)),
          for (final f in files)
            ListTile(
              leading: const Icon(Icons.cloud_download_outlined),
              title: Text(f.createdAt != null ? fmt.dateTime(f.createdAt!.toLocal()) : f.name),
              subtitle: f.sizeBytes != null ? Text('${(f.sizeBytes! / 1024).ceil()} KB') : null,
              onTap: () => Navigator.pop(c, f),
            ),
        ]),
      ),
    );
    if (pick == null || !mounted) return;
    Uint8List? bytes;
    await _run(() async => bytes = await ref.read(driveBackupServiceProvider).download(pick.id));
    if (bytes == null || !mounted) return;
    await showFormSheet<void>(context, (_) => _RestoreSheet(bytes: bytes!));
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(driveBackupSettingsProvider).value ?? const DriveBackupSettings();
    final fmt = ref.watch(fmtProvider);
    final t = Theme.of(context);
    String label(DriveSchedule d) => switch (d) {
          DriveSchedule.off => context.tr('Only when I tap'),
          DriveSchedule.daily => context.tr('Every day'),
          DriveSchedule.weekly => context.tr('Every week'),
        };
    return SectionCard(
      title: context.tr('Google Drive backup'),
      icon: Icons.add_to_drive_outlined,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!s.connected) ...[
          Text(context.tr(
              'Save a locked backup to your own Google Drive, by button or automatically. Only Zahi Life can see these files, and nobody can open them without your password.')),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : () => showFormSheet<void>(context, (_) => const _DriveConnectSheet()),
            icon: const Icon(Icons.link),
            label: Text(context.tr('Connect Google Drive')),
          ),
        ] else ...[
          Text(s.lastAt == null
              ? context.tr('Connected. No Drive backup yet.')
              : context.tr('Last Drive backup: {when}', {'when': fmt.dateTime(s.lastAt!)})),
          if (s.lastError != null) ...[
            const SizedBox(height: 6),
            Text(driveErrorText(context, s.lastError), style: TextStyle(color: t.colorScheme.error)),
          ],
          const SizedBox(height: 12),
          Text(context.tr('Automatic backup'), style: t.textTheme.titleSmall),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in DriveSchedule.values)
              ChoiceChip(
                label: Text(label(d)),
                selected: s.schedule == d,
                onSelected: _busy ? null : (_) => _run(() => ref.read(driveBackupServiceProvider).setSchedule(d)),
              ),
          ]),
          const SizedBox(height: 8),
          Text(context.tr('Automatic backups run when you open the app and one is due. The newest 5 are kept.'),
              style: t.textTheme.bodySmall),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _backupNow,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cloud_upload_outlined),
            label: Text(context.tr('Back up now')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _restore,
            icon: const Icon(Icons.cloud_download_outlined),
            label: Text(context.tr('Restore from Google Drive')),
          ),
          TextButton(
            onPressed: _busy ? null : () => _run(() => ref.read(driveBackupServiceProvider).disconnect()),
            child: Text(context.tr('Disconnect Google Drive')),
          ),
        ],
      ]),
    );
  }
}

class _DriveConnectSheet extends ConsumerStatefulWidget {
  const _DriveConnectSheet();
  @override
  ConsumerState<_DriveConnectSheet> createState() => _DriveConnectSheetState();
}

class _DriveConnectSheetState extends ConsumerState<_DriveConnectSheet> {
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  DriveSchedule _schedule = DriveSchedule.weekly;
  bool _busy = false;

  @override
  void dispose() {
    _pw.dispose();
    _pw2.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_pw.text.length < BackupService.minPasswordLength) {
      return showSnack(context, context.tr('Use a password of at least 8 characters.'));
    }
    if (_pw.text != _pw2.text) return showSnack(context, context.tr('The two passwords do not match.'));
    setState(() => _busy = true);
    final svc = ref.read(driveBackupServiceProvider);
    try {
      await svc.connect(_pw.text, schedule: _schedule);
      _pw.clear();
      _pw2.clear();
      await svc.backupNow();
      if (mounted) {
        showSnack(context, context.tr('Backup saved to Google Drive'));
        Navigator.pop(context);
      }
    } on DriveBackupException catch (e) {
      if (mounted) showSnack(context, driveErrorText(context, e.code));
    } catch (_) {
      if (mounted) showSnack(context, driveErrorText(context, 'drive_error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('Connect Google Drive'), style: t.textTheme.titleLarge),
      const SizedBox(height: 8),
      Text(context.tr(
          'Choose a backup password. It stays locked on this phone for automatic backups. You will need it to restore on a new phone, so write it down somewhere safe.')),
      const SizedBox(height: 12),
      TextField(controller: _pw, obscureText: true, decoration: InputDecoration(labelText: context.tr('Backup password'))),
      const SizedBox(height: 8),
      TextField(controller: _pw2, obscureText: true, decoration: InputDecoration(labelText: context.tr('Type the password again'))),
      const SizedBox(height: 12),
      Text(context.tr('Automatic backup'), style: t.textTheme.titleSmall),
      const SizedBox(height: 6),
      SegmentedButton<DriveSchedule>(
        segments: [
          ButtonSegment(value: DriveSchedule.off, label: Text(context.tr('Only when I tap'))),
          ButtonSegment(value: DriveSchedule.daily, label: Text(context.tr('Every day'))),
          ButtonSegment(value: DriveSchedule.weekly, label: Text(context.tr('Every week'))),
        ],
        selected: {_schedule},
        onSelectionChanged: (v) => setState(() => _schedule = v.first),
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: _busy ? null : _connect,
        icon: _busy
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.login),
        label: Text(context.tr('Sign in with Google and back up')),
      ),
    ]);
  }
}

/// These keep their data in memory. After a restore they must read it again,
/// or the next change would save the old data over the restored data.
void _forgetLoadedData(WidgetRef ref) {
  ref.invalidate(healthBookProvider);
  ref.invalidate(medicalBookProvider);
  ref.invalidate(islamSettingsProvider);
  ref.invalidate(prayerLogProvider);
  ref.invalidate(quranProgressProvider);
  ref.invalidate(shopLinksProvider);
  ref.invalidate(dailyBookProvider);
  ref.invalidate(dayMessagesProvider);
  ref.invalidate(voiceLanguageProvider);
  ref.invalidate(flagsProvider);
  ref.invalidate(announcementsProvider);
  ref.invalidate(driveBackupSettingsProvider);
}
