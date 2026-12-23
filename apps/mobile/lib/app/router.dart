import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/depth.dart';
import '../features/assistant/assistant_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/finance/bank_sms_screen.dart';
import '../features/finance/finance_screens.dart';
import '../features/more/more_screen.dart';
import '../features/notes/notes_screens.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/places/places_screen.dart';
import '../features/reminders/reminders_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/settings_screens.dart';
import '../features/shopping/shopping_screens.dart';
import '../features/tasks/planner_screen.dart';
import '../features/habits/habits_screen.dart';
import '../features/tools/tools_screen.dart';
import '../features/records/records_screen.dart';
import '../features/documents/documents_screen.dart';
import '../features/backup/backup_screen.dart';
import '../features/monetization/premium_screen.dart';
import '../features/wellness/wellness_screen.dart';
import '../features/account/account_screen.dart';
import '../features/family/family_screen.dart';
import '../features/finance/money_import_screen.dart';
import '../features/islam/islam_screens.dart';
import '../features/quran/quran_screens.dart';
import '../features/health/health_screens.dart';
import '../features/health/medical_screens.dart';
import '../features/islam/prayer_log_screen.dart';
import '../features/quran/duas_screen.dart';
import '../features/reports/week_review_screen.dart';
import '../localization/l10n.dart';
import 'providers.dart';
import '../features/assistant/listen_request.dart';
import '../features/daily/daily_screen.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

/// A listenable that fires when onboarding completes, so redirects re-run.
class _OnboardedListenable extends ChangeNotifier {
  void ping() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _OnboardedListenable();
  ref.listen(settingsProvider.select((s) => s.onboarded), (_, _) => refresh.ping());
  ref.onDispose(refresh.dispose);

  GoRoute r(String path, Widget Function(GoRouterState s) b, {List<RouteBase> routes = const []}) =>
      GoRoute(path: path, builder: (c, s) => b(s), routes: routes);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/home',
    refreshListenable: refresh,
    redirect: (context, state) {
      final onboarded = ref.read(settingsProvider).onboarded;
      final atOnboarding = state.matchedLocation == '/onboarding';
      if (!onboarded && !atOnboarding) return '/onboarding';
      if (onboarded && atOnboarding) return '/home';
      return null;
    },
    routes: [
      r('/onboarding', (_) => const OnboardingScreen()),
      GoRoute(
        path: '/search',
        parentNavigatorKey: rootNavigatorKey,
        builder: (c, s) => SearchScreen(initial: s.uri.queryParameters['q']),
      ),
      StatefulShellRoute.indexedStack(
        builder: (c, s, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [r('/home', (_) => const DashboardScreen())]),
          StatefulShellBranch(routes: [r('/planner', (_) => const PlannerScreen())]),
          StatefulShellBranch(routes: [r('/assistant', (_) => const AssistantScreen())]),
          StatefulShellBranch(routes: [r('/reports', (_) => const ReportsScreen(), routes: [r('week', (_) => const WeekReviewScreen())])]),
          StatefulShellBranch(routes: [
            r('/more', (_) => const MoreScreen(), routes: [
              r('finance', (s) => s.uri.queryParameters['add'] == 'expense' ? const FinanceAddOnOpen() : const FinanceScreen(), routes: [
                r('transactions', (_) => const TransactionsScreen()),
                r('budgets', (_) => const BudgetsScreen()),
                r('debts', (_) => const DebtsScreen()),
                r('goals', (_) => const GoalsScreen()),
                r('bills', (_) => const BillsScreen()),
                r('subscriptions', (_) => const SubscriptionsScreen()),
                r('accounts', (_) => const AccountsScreen()),
                r('sms', (_) => const BankSmsScreen()),
                r('import', (_) => const MoneyImportScreen()),
              ]),
              r('reminders', (_) => const RemindersScreen()),
              r('shopping', (_) => const ShoppingListsScreen(), routes: [
                r(':id', (s) => ShoppingListScreen(listId: s.pathParameters['id']!)),
              ]),
              r('notes', (_) => const NotesScreen()),
              r('places', (_) => const PlacesScreen()),
              r('wellness', (_) => const WellnessScreen()),
              r('health', (_) => const HealthScreen(), routes: [r('records', (_) => const MedicalRecordsScreen())]),
              r('account', (_) => const AccountScreen()),
              r('family', (_) => const FamilyScreen()),
              r('daily', (_) => const DailyScreen()),
              r('islam', (_) => const IslamScreen(), routes: [
                r('qibla', (_) => const QiblaScreen()),
                r('tasbeeh', (_) => const TasbeehScreen()),
                r('log', (_) => const PrayerLogScreen()),
                r('duas', (_) => const DuasScreen()),
                r('quran', (_) => const QuranScreen(), routes: [
                  r(':surah', (s) => SurahScreen(
                        surah: int.tryParse(s.pathParameters['surah'] ?? '') ?? 0,
                        startAyah: int.tryParse(s.uri.queryParameters['ayah'] ?? '') ?? 1,
                      )),
                ]),
              ]),
              r('habits', (_) => const HabitsScreen()),
              r('tools', (_) => const ToolsScreen()),
              r('records', (_) => const RecordsScreen()),
              r('documents', (_) => const DocumentsScreen()),
              r('settings', (_) => const SettingsScreen(), routes: [
                r('appearance', (_) => const AppearanceSettings()),
                r('language', (_) => const LanguageSettings()),
                r('modules', (_) => const ModulesSettings()),
                r('dashboard', (_) => const DashboardSettings()),
                r('security', (_) => const SecuritySettings()),
                r('reminders', (_) => const ReminderSettings()),
                r('privacy', (_) => const PrivacySettings()),
                r('backup', (_) => const BackupScreen()),
                r('plans', (_) => const PremiumScreen()),
                r('about', (_) => const AboutScreen()),
              ]),
            ]),
          ]),
        ],
      ),
    ],
    errorBuilder: (c, s) => Scaffold(
      appBar: ZAppBar(),
      body: Center(child: Text(c.tr('This page does not exist.'))),
    ),
  );
});

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final large = ref.watch(settingsProvider).effectiveLargeIcons;
    return Scaffold(
      body: shell,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      // Hidden while typing, or the keyboard lifts it over the page's buttons.
      floatingActionButton: shell.currentIndex == 2 || MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : FloatingActionButton(
              heroTag: 'voice',
              tooltip: context.tr('Voice command'),
              shape: const CircleBorder(),
              onPressed: () => openMic(context, ref),
              child: Icon(Icons.mic, size: large ? 34 : 26),
            ),
      // Five labels share the width, so very large text is limited here only.
      bottomNavigationBar: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.1, child: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: context.tr('Home')),
          NavigationDestination(icon: const Icon(Icons.event_note_outlined), selectedIcon: const Icon(Icons.event_note), label: context.tr('Planner')),
          NavigationDestination(icon: const Icon(Icons.mic_none), selectedIcon: const Icon(Icons.mic), label: context.tr('Assistant')),
          NavigationDestination(icon: const Icon(Icons.insights_outlined), selectedIcon: const Icon(Icons.insights), label: context.tr('Reports')),
          NavigationDestination(icon: const Icon(Icons.grid_view_outlined), selectedIcon: const Icon(Icons.grid_view), label: context.tr('More')),
        ],
      )),
    );
  }
}
