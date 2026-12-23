import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/branding.dart';
import '../localization/l10n.dart';
import 'depth.dart';
export 'depth.dart' show ZAppBar, Appear;

OverlayEntry? _notice;
Timer? _noticeTimer;

void _hideNotice() {
  _noticeTimer?.cancel();
  _noticeTimer = null;
  _notice?.remove();
  _notice = null;
}

/// A message at the top of the screen, above forms, dialogs and the keyboard.
void _showNotice(BuildContext context, String message) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _hideNotice();
  final dir = Directionality.of(context);
  final entry = OverlayEntry(
    builder: (c) => Positioned(
      left: 12,
      right: 12,
      top: MediaQuery.paddingOf(c).top + 8,
      child: Directionality(
        textDirection: dir,
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: const Color(0xFF1E293B),
            elevation: 10,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: _hideNotice,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(children: [
                  const Icon(Icons.info_outline, color: Brand.amber),
                  const SizedBox(width: 12),
                  Expanded(child: Text(message, style: const TextStyle(color: Brand.white, fontSize: 15, fontWeight: FontWeight.w600))),
                ]),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  _notice = entry;
  overlay.insert(entry);
  _noticeTimer = Timer(const Duration(seconds: 4), _hideNotice);
}

/// Shows a short message. While a form or dialog is open the message goes on
/// top of it: a normal bar at the bottom would be hidden behind the form.
void showSnack(BuildContext context, String message, {String? actionLabel, VoidCallback? onAction}) {
  if (!context.mounted) return;
  final route = ModalRoute.of(context);
  if (route is PopupRoute && route.isCurrent) {
    _showNotice(context, message);
    return;
  }
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      content: Text(message),
      action: actionLabel == null ? null : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
      duration: Duration(seconds: actionLabel == null ? 3 : 6),
    ),
  );
}

/// Shows a readable message for a failed save. Validation errors from the
/// repositories are turned into one plain sentence; details are not logged.
void showError(BuildContext context, Object error) {
  final text = switch (error) {
    ArgumentError() => context.tr('Please check the values you entered.'),
    StateError(:final message) => message,
    _ =>
      error.toString().contains('Already recorded')
          ? context.tr('This was already recorded.')
          : context.tr('Could not save. Please try again.'),
  };
  showSnack(context, text);
}

Future<bool> confirmDialog(BuildContext context, {required String title, String? body, String? confirm, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('Cancel'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Brand.danger) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirm ?? c.tr('OK')),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<DateTime?> pickDateTime(BuildContext context, {DateTime? initial, bool withTime = true, DateTime? first}) async {
  final now = DateTime.now();
  final init = initial ?? now;
  final d = await showDatePicker(
    context: context,
    initialDate: init,
    firstDate: first ?? DateTime(now.year - 20),
    lastDate: DateTime(now.year + 30),
  );
  if (d == null || !context.mounted) return null;
  if (!withTime) return DateTime(d.year, d.month, d.day);
  final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(init));
  if (t == null) return null;
  return DateTime(d.year, d.month, d.day, t.hour, t.minute);
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.icon, this.action, required this.child, this.onTap, this.padding, this.accent});
  final String? title;
  final IconData? icon;
  final Widget? action;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  /// Colour for the icon bubble, top strip and shadow. Defaults to the theme colour.
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = accent ?? t.colorScheme.primary;
    final r = BorderRadius.circular(22);
    final dark = t.brightness == Brightness.dark;
    return Appear(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: t.colorScheme.surface,
          // a faint wash of the card's colour from the top, for depth
          gradient: dark
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Depth.lighten(c, 0.94), t.colorScheme.surface],
                  stops: const [0, 0.35],
                ),
          borderRadius: r,
          border: Border.all(color: c.withValues(alpha: dark ? 0.35 : 0.10)),
          boxShadow: Depth.shadow(c, strength: 0.6),
        ),
        child: ClipRRect(
          borderRadius: r,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: Container(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c, width: 4)),
                ),
                padding: padding ?? const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (title != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            if (icon != null) ...[Bubble3D(icon: icon!, color: c, size: 34), const SizedBox(width: 10)],
                            Expanded(
                              child: Text(title!, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                            ),
                            ?action,
                          ],
                        ),
                      ),
                    child,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text, this.actionLabel, this.onAction});
  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: t.colorScheme.outline),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: t.textTheme.bodyLarge),
            if (actionLabel != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: onAction, icon: const Icon(Icons.add), label: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Minimal bar chart drawn with a CustomPainter (no chart dependency).
class BarChart extends StatelessWidget {
  const BarChart({super.key, required this.values, this.labels = const [], this.height = 140, this.color, this.semanticsLabel});
  final List<num> values;
  final List<String> labels;
  final double height;
  final Color? color;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    // Bars are painted left to right, so the labels must run the same way in
    // Urdu too; otherwise each bar would sit above the wrong day.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Semantics(
      label: semanticsLabel,
      child: SizedBox(
        height: height + (labels.isEmpty ? 0 : 18),
        child: Column(
          children: [
            Expanded(
              child: CustomPaint(
                size: Size.infinite,
                painter: _BarPainter(values, color ?? t.colorScheme.primary, t.colorScheme.outlineVariant),
              ),
            ),
            if (labels.isNotEmpty)
              Row(
                children: [
                  for (final l in labels)
                    Expanded(
                      // Wider than its slot, so "31" is not cut to "3" in a month of bars.
                      child: SizedBox(
                        height: 18,
                        child: l.isEmpty
                            ? null
                            : OverflowBox(
                                minWidth: 0,
                                maxWidth: 80,
                                child: Text(l, textAlign: TextAlign.center, maxLines: 1, textScaler: TextScaler.noScaling, style: t.textTheme.labelSmall),
                              ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.values, this.color, this.grid);
  final List<num> values;
  final Color color;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height - 0.5), Offset(size.width, size.height - 0.5), gridPaint);
    if (values.isEmpty) return;
    final maxV = values.map((v) => v.toDouble()).fold<double>(0, math.max);
    if (maxV <= 0) return;
    final slot = size.width / values.length;
    final barW = math.max(2.0, slot * 0.62);
    final p = Paint()..color = color;
    for (var i = 0; i < values.length; i++) {
      final h = (values[i].toDouble() / maxV) * (size.height - 4);
      if (h <= 0) continue;
      final x = i * slot + (slot - barW) / 2;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(x, size.height - h, barW, h),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.values != values || old.color != color;
}

/// Horizontal share bars for category breakdowns.
class ShareBars extends StatelessWidget {
  const ShareBars({super.key, required this.items});
  final List<(String label, int value, String text)> items;

  @override
  Widget build(BuildContext context) {
    final total = items.fold<int>(0, (s, i) => s + i.$2);
    final t = Theme.of(context);
    if (total == 0) return const SizedBox.shrink();
    return Column(
      children: [
        for (final i in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(i.$1)),
                    Text(i.$3, style: t.textTheme.labelLarge),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: i.$2 / total, minHeight: 8),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class AsyncBody<T> extends StatelessWidget {
  const AsyncBody({super.key, required this.snapshot, required this.builder});
  final AsyncSnapshot<T> snapshot;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    if (snapshot.hasError) return Center(child: Text(context.tr('Something went wrong loading this screen.')));
    if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
    return builder(snapshot.data as T);
  }
}

/// Subscribes once to a stream created by [create] (not on every rebuild).
class StreamWidget<T> extends StatefulWidget {
  const StreamWidget({super.key, required this.create, required this.builder, this.keys = const []});
  final Stream<T> Function() create;
  final Widget Function(BuildContext context, T data) builder;
  final List<Object?> keys;

  @override
  State<StreamWidget<T>> createState() => _StreamWidgetState<T>();
}

class _StreamWidgetState<T> extends State<StreamWidget<T>> {
  late Stream<T> _stream = widget.create();

  @override
  void didUpdateWidget(StreamWidget<T> old) {
    super.didUpdateWidget(old);
    if (!_listEq(old.keys, widget.keys)) _stream = widget.create();
  }

  static bool _listEq(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    stream: _stream,
    builder: (c, s) => AsyncBody<T>(snapshot: s, builder: (d) => widget.builder(c, d)),
  );
}

/// Loads a future once per [keys] change.
class FutureWidget<T> extends StatefulWidget {
  const FutureWidget({super.key, required this.create, required this.builder, this.keys = const []});
  final Future<T> Function() create;
  final Widget Function(BuildContext context, T data) builder;
  final List<Object?> keys;

  @override
  State<FutureWidget<T>> createState() => _FutureWidgetState<T>();
}

class _FutureWidgetState<T> extends State<FutureWidget<T>> {
  late Future<T> _f = widget.create();

  @override
  void didUpdateWidget(FutureWidget<T> old) {
    super.didUpdateWidget(old);
    if (!_StreamWidgetState._listEq(old.keys, widget.keys)) _f = widget.create();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _f,
    builder: (c, s) => AsyncBody<T>(snapshot: s, builder: (d) => widget.builder(c, d)),
  );
}

/// Bottom-sheet scaffold used by add/edit forms.
Future<T?> showFormSheet<T>(BuildContext context, Widget Function(BuildContext) builder) => showModalBottomSheet<T>(
  context: context,
  // Above the bottom bar: its microphone button covered Save when the keyboard was open.
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (c) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
    child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), child: builder(c)),
  ),
);
