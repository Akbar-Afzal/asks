import 'package:flutter/material.dart';
import 'core/i18n/tr.dart';
import 'core/notifications/notification_service.dart';
import 'core/settings/app_settings.dart';
import 'core/theme/app_theme.dart';
import 'features/customers/services/background_reminders.dart';
import 'features/auth/screens/register_screen.dart';
import 'features/auth/screens/login_screen.dart';
import 'features/auth/services/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Theme, text size and switches chosen in Settings.
  await AppSettings.instance.load();
  runApp(const AsksApp());
  // Auto payment reminders, also while the app is closed.
  BackgroundReminders.schedule();
  NotificationService.init();
}

class AsksApp extends StatelessWidget {
  const AsksApp({super.key});

  /// Screens already open keep widgets built with the old colours
  /// (AppColors.ink / muted / card follow [AppColors.isDark]); rebuild
  /// every one of them once after Light / Dark changes.
  static void _rebuildAll() {
    void mark(Element e) {
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(mark);
  }

  /// Language the screens were last built in.
  static String _builtLanguage = AppLang.code;

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        title: 'ASKS',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: settings.themeMode,
        // AppColors.isDark flips in one step, so the theme must too.
        themeAnimationDuration: Duration.zero,
        builder: (context, child) {
          final dark = Theme.of(context).brightness == Brightness.dark;
          if (dark != AppColors.isDark) {
            AppColors.isDark = dark;
            WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildAll());
          }
          // Settings > App language: every open screen shows the new text.
          if (_builtLanguage != AppLang.code) {
            _builtLanguage = AppLang.code;
            WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildAll());
          }
          final media = MediaQuery.of(context);
          return MediaQuery(
            // The phone's own font size times the one chosen in Settings.
            data: media.copyWith(
                textScaler: TextScaler.linear(
                    (media.textScaler.scale(1) * settings.textScale)
                        .clamp(0.8, 1.6))),
            // Urdu reads right to left.
            child: Directionality(
              textDirection:
                  AppLang.isUrdu ? TextDirection.rtl : TextDirection.ltr,
              child: child!,
            ),
          );
        },
        home: const _StartupScreen(),
      ),
    );
  }
}

/// App khulte hi decide karta hai:
///  - shop pehle se registered hai  -> Login
///  - shop nahi hai (pehla launch)  -> Shop setup (naam, PIN, zaban) -> Login
class _StartupScreen extends StatefulWidget {
  const _StartupScreen();

  @override
  State<_StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<_StartupScreen> {
  final _authService = AuthService();
  String? _error;

  @override
  void initState() {
    super.initState();
    _decideStartScreen();
  }

  Future<void> _decideStartScreen() async {
    try {
      final hasShop = await _authService.hasRegisteredShop();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) =>
              hasShop ? const LoginScreen() : const RegisterScreen(),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not open the database: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, style: const TextStyle(fontSize: 16)),
          ),
        ),
      );
    }
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
