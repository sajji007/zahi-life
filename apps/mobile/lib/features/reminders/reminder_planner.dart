import '../../core/recurrence.dart';
import '../../database/app_database.dart';
import 'reminder_repository.dart';

/// One notification the OS should show.
class PlannedNotification {
  PlannedNotification({
    required this.id,
    required this.reminderId,
    required this.occurrence,
    required this.fireAt,
    required this.title,
    required this.kind,
    this.body,
    this.payloadOverride,
  });
  final int id;
  final String reminderId;
  final DateTime occurrence;
  final DateTime fireAt;
  final String title;
  final String? body;
  final String kind;
  final String? payloadOverride;

  /// Payload carried by the notification so actions know what they act on.
  String get payload => payloadOverride ?? 'rem|$reminderId|${occurrence.millisecondsSinceEpoch}';

  static (String, DateTime)? parsePayload(String? p) {
    if (p == null) return null;
    final parts = p.split('|');
    if (parts.length != 3 || parts[0] != 'rem') return null;
    final ms = int.tryParse(parts[2]);
    if (ms == null) return null;
    return (parts[1], DateTime.fromMillisecondsSinceEpoch(ms));
  }

  @override
  String toString() => 'Planned($id, $title @ $fireAt)';
}

/// Pure planning logic, fully unit-testable without a device.
class ReminderPlanner {
  const ReminderPlanner({this.horizon = const Duration(days: 14), this.maxPerReminder = 8, this.maxTotal = 60});

  final Duration horizon;
  final int maxPerReminder;

  /// Android limits pending alarms per app (~500); we stay far below.
  final int maxTotal;

  /// Deterministic 31-bit id (FNV-1a) so re-planning the same occurrence
  /// always produces the same notification id and never duplicates.
  /// [content] is what the notification shows: when the user edits the text,
  /// the id changes, so sync replaces the old notification.
  static int notificationId(String reminderId, DateTime occurrence, int offsetMinutes, [String content = '']) {
    final key = '$reminderId|${occurrence.millisecondsSinceEpoch ~/ 60000}|$offsetMinutes|$content';
    var h = 0x811c9dc5;
    for (final c in key.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h & 0x7FFFFFFF;
  }

  List<PlannedNotification> plan(
    List<ReminderRow> reminders,
    Map<String, List<ReminderOccurrenceRow>> occurrences,
    DateTime now,
  ) {
    final out = <PlannedNotification>[];
    final end = now.add(horizon);
    for (final r in reminders) {
      if (r.status != 'active' || r.deletedAt != null) continue;
      final rule = RecurrenceRule.decode(r.recurrence);
      final offsets = ReminderRepository.decodeOffsets(r.alertOffsets);
      final acted = <int, ReminderOccurrenceRow>{
        for (final o in occurrences[r.id] ?? const <ReminderOccurrenceRow>[]) o.scheduledAt.millisecondsSinceEpoch ~/ 1000: o,
      };
      final maxOffset = offsets.last;
      final occs = rule.occurrences(r.startAt, from: now.subtract(Duration(minutes: 0)), to: end.add(Duration(minutes: maxOffset)), limit: maxPerReminder);
      for (final occ in occs) {
        final state = acted[occ.millisecondsSinceEpoch ~/ 1000];
        if (state != null && state.status != 'pending' && state.status != 'snoozed') continue;
        if (state?.status == 'snoozed' && state!.snoozeUntil != null) {
          if (state.snoozeUntil!.isAfter(now)) {
            out.add(_make(r, occ, state.snoozeUntil!, 999));
          }
          continue;
        }
        for (final off in offsets) {
          final fire = occ.subtract(Duration(minutes: off));
          if (fire.isAfter(now) && !fire.isAfter(end)) out.add(_make(r, occ, fire, off));
        }
      }
      // Snoozed occurrences that are already in the past of the series window.
      for (final o in occurrences[r.id] ?? const <ReminderOccurrenceRow>[]) {
        if (o.status == 'snoozed' && o.snoozeUntil != null && o.snoozeUntil!.isAfter(now) && o.scheduledAt.isBefore(now)) {
          out.add(_make(r, o.scheduledAt, o.snoozeUntil!, 999));
        }
      }
    }
    out.sort((a, b) => a.fireAt.compareTo(b.fireAt));
    final seen = <int>{};
    return out.where((p) => seen.add(p.id)).take(maxTotal).toList();
  }

  PlannedNotification _make(ReminderRow r, DateTime occ, DateTime fire, int offset) => PlannedNotification(
        id: notificationId(r.id, occ, offset, '${r.title}|${r.notes ?? ''}|${r.kind}|${fire.millisecondsSinceEpoch ~/ 60000}'),
        reminderId: r.id,
        occurrence: occ,
        fireAt: fire,
        title: r.title,
        body: r.kind == 'medication' ? null : r.notes,
        kind: r.kind,
      );
}

/// Abstraction over the OS notification API so the scheduler is testable.
abstract class NotificationGateway {
  Future<Set<int>> pendingIds();
  Future<void> schedule(PlannedNotification n);
  Future<void> cancel(int id);
}

class SyncResult {
  SyncResult(this.scheduled, this.cancelled, this.kept);
  final int scheduled, cancelled, kept;
  @override
  String toString() => 'SyncResult(+$scheduled -$cancelled =$kept)';
}

/// Reconciles the database with the OS: schedules what is missing and cancels
/// what is stale. Safe to call at app start, after reboot, after time-zone or
/// clock changes and after every edit; it never creates duplicates.
class ReminderScheduler {
  ReminderScheduler(this.repo, this.gateway,
      {this.planner = const ReminderPlanner(), this.reservedIds = const {}, this.localizeTitle});
  final ReminderRepository repo;
  final NotificationGateway gateway;
  final ReminderPlanner planner;

  /// Ids owned by other features (e.g. geofence alerts) that sync must not cancel.
  final Set<int> reservedIds;

  /// Translates app-made titles ("Insurance due: Corolla") for the notification.
  final String Function(String title)? localizeTitle;

  Future<SyncResult> sync({DateTime? now}) async {
    final n = now ?? DateTime.now();
    final reminders = await repo.activeReminders();
    final occ = <String, List<ReminderOccurrenceRow>>{};
    for (final r in reminders) {
      occ[r.id] = await repo.occurrencesFor(r.id);
    }
    final planned = planner.plan(reminders, occ, n);
    final wanted = {for (final p in planned) p.id: p};
    final pending = await gateway.pendingIds();
    var cancelled = 0, scheduled = 0;
    for (final id in pending) {
      if (!wanted.containsKey(id) && !reservedIds.contains(id)) {
        await gateway.cancel(id);
        cancelled++;
      }
    }
    for (final p in planned) {
      if (!pending.contains(p.id)) {
        final loc = localizeTitle;
        await gateway.schedule(loc == null
            ? p
            : PlannedNotification(
                id: p.id,
                reminderId: p.reminderId,
                occurrence: p.occurrence,
                fireAt: p.fireAt,
                title: loc(p.title),
                body: p.body,
                kind: p.kind,
                payloadOverride: p.payloadOverride,
              ));
        scheduled++;
      }
    }
    return SyncResult(scheduled, cancelled, planned.length - scheduled);
  }
}
