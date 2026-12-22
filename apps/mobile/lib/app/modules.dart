import 'package:material_ui/material_ui.dart';

/// One feature module. [flag] ties it to a feature flag; [ready] is false for
/// modules whose screens are not built yet (they are hidden, never shown as
/// buttons that do nothing).
class ModuleDef {
  const ModuleDef(this.key, this.title, this.icon, this.route, {this.flag, this.ready = true, this.dashboardCard = false});
  final String key;
  final String title; // English source text, translated with context.tr
  final IconData icon;
  final String route;
  final String? flag;
  final bool ready;
  final bool dashboardCard;
}

class Modules {
  const Modules._();

  static const all = <ModuleDef>[
    ModuleDef('finance', 'Money', Icons.account_balance_wallet_outlined, '/more/finance', flag: 'finance', dashboardCard: true),
    ModuleDef('daily', 'Daily household', Icons.local_drink_outlined, '/more/daily', flag: 'daily', dashboardCard: true),
    ModuleDef('tasks', 'Tasks', Icons.check_circle_outline, '/planner', flag: 'tasks', dashboardCard: true),
    ModuleDef('reminders', 'Reminders', Icons.alarm, '/more/reminders', flag: 'reminders', dashboardCard: true),
    ModuleDef('shopping', 'Shopping', Icons.shopping_cart_outlined, '/more/shopping', flag: 'shopping', dashboardCard: true),
    ModuleDef('notes', 'Notes & diary', Icons.sticky_note_2_outlined, '/more/notes', flag: 'notes'),
    ModuleDef('places', 'Location reminders', Icons.place_outlined, '/more/places', flag: 'geofencing'),
    ModuleDef('wellness', 'Wellness', Icons.favorite_outline, '/more/wellness', flag: 'basicWellness', dashboardCard: true),
    ModuleDef('habits', 'Habits & goals', Icons.flag_outlined, '/more/habits', flag: 'habits', dashboardCard: true),
    ModuleDef('records', 'Family, home & vehicles', Icons.folder_shared_outlined, '/more/records', flag: 'records'),
    ModuleDef('documents', 'Documents', Icons.description_outlined, '/more/documents', flag: 'documents'),
    ModuleDef('tools', 'Tools', Icons.calculate_outlined, '/more/tools', flag: 'tools'),
    ModuleDef('reports', 'Reports', Icons.insights_outlined, '/reports'),
    ModuleDef('islam', 'Prayer & Islam', Icons.mosque_outlined, '/more/islam', flag: 'islam', dashboardCard: true),
    ModuleDef('health', 'Health & doctors', Icons.medical_services_outlined, '/more/health', flag: 'health'),
  ];

  /// Modules added after the first release. They start switched on for
  /// people who already use the app, since they never got to pick them.
  static const addedLater = {'islam', 'health', 'daily'};

  static ModuleDef? byKey(String key) {
    for (final m in all) {
      if (m.key == key) return m;
    }
    return null;
  }

  static List<String> get keys => [for (final m in all) m.key];
}

/// User modes only choose which modules start enabled and a few defaults.
/// They never lock anything: every module can be turned on later.
class AppMode {
  const AppMode(this.key, this.title, this.description, this.icon, this.modules, {this.senior = false});
  final String key;
  final String title;
  final String description;
  final IconData icon;
  final List<String> modules;
  final bool senior;

  static const all = <AppMode>[
    AppMode('personal', 'Personal', 'Money, tasks, reminders and notes', Icons.person_outline,
        ['finance', 'daily', 'tasks', 'reminders', 'shopping', 'notes', 'wellness', 'habits', 'tools', 'reports', 'islam', 'health']),
    AppMode('student', 'Student', 'Study tasks, timetable reminders and pocket money', Icons.school_outlined,
        ['tasks', 'reminders', 'notes', 'finance', 'habits', 'tools']),
    AppMode('family', 'Family', 'Household budget, shopping, bills and events', Icons.family_restroom_outlined,
        ['finance', 'daily', 'shopping', 'reminders', 'tasks', 'records', 'notes', 'reports', 'islam', 'health']),
    AppMode('business', 'Business', 'Income, expenses, debts and tasks', Icons.storefront_outlined,
        ['finance', 'tasks', 'reminders', 'notes', 'documents', 'reports', 'tools']),
    AppMode('senior', 'Senior citizen', 'Large text, medicine reminders, simple screens', Icons.elderly_outlined,
        ['reminders', 'wellness', 'health', 'finance', 'shopping', 'islam'], senior: true),
    AppMode('travel', 'Travel', 'Expenses, documents, places and tools', Icons.flight_takeoff_outlined,
        ['finance', 'documents', 'places', 'reminders', 'tools', 'notes']),
    AppMode('custom', 'Custom', 'Choose every module yourself', Icons.tune, ['finance', 'tasks', 'reminders']),
  ];

  static AppMode byKey(String key) => all.firstWhere((m) => m.key == key, orElse: () => all.first);
}
