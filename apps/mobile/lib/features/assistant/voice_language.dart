import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';

/// The language the microphone listens for. "auto" follows the app language,
/// so someone who reads English but speaks Urdu can choose Urdu here.
const voiceLanguages = ['auto', 'ur', 'en'];

class VoiceLanguageNotifier extends AsyncNotifier<String> {
  static const key = 'voice_language';

  @override
  Future<String> build() async {
    final v = await ref.read(settingsRepoProvider).getRaw(key);
    return voiceLanguages.contains(v) ? v! : 'auto';
  }

  Future<void> set(String v) async {
    if (!voiceLanguages.contains(v)) return;
    state = AsyncData(v);
    await ref.read(settingsRepoProvider).setRaw(key, v);
  }
}

final voiceLanguageProvider = AsyncNotifierProvider<VoiceLanguageNotifier, String>(VoiceLanguageNotifier.new);

/// The language code to give the speech recogniser.
String resolveVoiceLanguage(String? choice, String appLanguage) => choice == null || choice == 'auto' ? appLanguage : choice;
