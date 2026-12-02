import 'package:flutter/material.dart';

import 'config/api_config.dart';
import 'l10n/app_localizations.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/trends_screen.dart';
import 'services/api_client.dart';
import 'services/app_haptics.dart';
import 'services/notification_service.dart';
import 'state/health_controller.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final baseUrl = await ApiConfig.loadBaseUrl();
  final onboardingCompleted = await ApiConfig.loadOnboardingCompleted();
  final notificationService = LocalNotificationService();
  await notificationService.initialize();

  final controller = HealthController(
    apiClient: ApiClient(baseUrl: baseUrl),
    notificationClient: notificationService,
  );
  await controller.initialize();
  runApp(
    FelineGuardApp(
      controller: controller,
      showOnboardingInitially: !onboardingCompleted,
    ),
  );
}

class FelineGuardApp extends StatefulWidget {
  const FelineGuardApp({
    super.key,
    required this.controller,
    this.enablePolling = true,
    this.showOnboardingInitially = false,
  });

  final HealthController controller;
  final bool enablePolling;
  final bool showOnboardingInitially;

  @override
  State<FelineGuardApp> createState() => _FelineGuardAppState();
}

class _FelineGuardAppState extends State<FelineGuardApp> {
  late bool _showOnboarding;

  @override
  void initState() {
    super.initState();
    _showOnboarding = widget.showOnboardingInitially;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final l10n = AppLocalizations.forCode(widget.controller.localeCode);
        return AppLocalizationsScope(
          localizations: l10n,
          child: MaterialApp(
            title: 'FelineGuard AI',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            locale: widget.controller.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              DefaultMaterialLocalizations.delegate,
              DefaultWidgetsLocalizations.delegate,
            ],
            home: _showOnboarding
                ? OnboardingScreen(
                    controller: widget.controller,
                    onComplete: () => setState(() => _showOnboarding = false),
                  )
                : MainShell(
                    controller: widget.controller,
                    enablePolling: widget.enablePolling,
                    onReplayOnboarding: () =>
                        setState(() => _showOnboarding = true),
                  ),
          ),
        );
      },
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.controller,
    this.enablePolling = true,
    this.onReplayOnboarding,
  });

  final HealthController controller;
  final bool enablePolling;
  final VoidCallback? onReplayOnboarding;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.enablePolling) {
      widget.controller.startPolling();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.enablePolling) return;
    if (state == AppLifecycleState.resumed) {
      widget.controller.startPolling();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      widget.controller.stopPolling();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.stopPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        controller: widget.controller,
        onOpenSettings: () {
          AppHaptics.selection();
          setState(() => _selectedIndex = 2);
        },
      ),
      TrendsScreen(controller: widget.controller),
      SettingsScreen(
        controller: widget.controller,
        onReplayOnboarding: widget.onReplayOnboarding,
      ),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: pages,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadow,
              blurRadius: 12,
              offset: Offset(0, -3),
            ),
          ],
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (index) {
            if (index == _selectedIndex) return;
            AppHaptics.selection();
            setState(() => _selectedIndex = index);
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.pets_outlined),
              selectedIcon: const Icon(Icons.pets_rounded),
              label: AppLocalizations.of(context).navHome,
            ),
            NavigationDestination(
              icon: const Icon(Icons.bar_chart_rounded),
              selectedIcon: const Icon(Icons.bar_chart_rounded),
              label: AppLocalizations.of(context).navTrends,
            ),
            NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings_rounded),
              label: AppLocalizations.of(context).navSettings,
            ),
          ],
        ),
      ),
    );
  }
}
