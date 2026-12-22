import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Counts how often the user asked to speak from anywhere in the app. The
/// assistant screen stays alive between visits, so it listens to this count
/// instead of only checking when it is first built.
class ListenRequest extends Notifier<int> {
  @override
  int build() => 0;
  void ask() => state++;
}

final listenRequestProvider = NotifierProvider<ListenRequest, int>(ListenRequest.new);

/// Opens the assistant and starts listening, every time.
void openMic(BuildContext context, WidgetRef ref) {
  ref.read(listenRequestProvider.notifier).ask();
  context.go('/assistant');
}
