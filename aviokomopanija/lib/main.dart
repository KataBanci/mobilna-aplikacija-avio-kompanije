import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:aviokomopanija/consts/app_colors.dart';
import 'package:aviokomopanija/screens/welcome_screen.dart';
import 'package:aviokomopanija/screens/cities_screen.dart';

import 'screens/admin/admin_screen.dart';
import 'screens/home_screen.dart';
import 'services/auth_service.dart';
import 'services/catalog_service.dart';
import 'services/firebase_connection.dart';
import 'services/notification_service.dart';
import 'services/session_lists.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp(connect: true));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.connect = false});
  final bool connect;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late Future<void> _loading;
  String? _uid;
  bool _admin = false;
  bool _ready = false;

  Future<void> _connect() async {
    await FirebaseConnection.initialize();
    if (kDebugMode &&
        const bool.fromEnvironment('USE_LOCAL_STRIPE_FUNCTIONS')) {
      FirebaseFunctions.instance.useFunctionsEmulator('10.0.2.2', 5001);
    }
    await Future.wait([
      AuthService.initialize(),
      CatalogService.instance.initialize(),
    ]);
    NotificationService.instance.initialize();
    SessionLists.instance.initialize();
    _uid = AuthService.uid;
    _admin = AuthService.isAdmin;
    await Future.wait([
      NotificationService.instance.remote!.session(),
      SessionLists.instance.session(),
    ]);
    if (!mounted) return;
    AuthService.changes.removeListener(_sessionChanged);
    AuthService.changes.addListener(_sessionChanged);
    _ready = true;
  }

  void _sessionChanged() {
    final uid = AuthService.uid;
    final admin = AuthService.isAdmin;
    if (uid == _uid && admin == _admin) return;
    final revoked = _uid != null && (uid == null || admin != _admin);
    _uid = uid;
    _admin = admin;
    NotificationService.instance.remote!.session();
    SessionLists.instance.session();
    if (revoked && _ready) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_uid != uid || _admin != admin) return;
        _navigator.currentState?.pushAndRemoveUntil(
          MaterialPageRoute<void>(
            builder: (_) => uid == null
                ? const WelcomeScreen()
                : admin
                ? const AdminScreen()
                : const HomeScreen(),
          ),
          (_) => false,
        );
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.connect) _loading = _connect();
  }

  @override
  void dispose() {
    AuthService.changes.removeListener(_sessionChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AirVista',
      navigatorKey: widget.connect ? _navigator : null,
      locale: const Locale.fromSubtags(languageCode: 'sr', scriptCode: 'Latn'),
      supportedLocales: const [
        Locale.fromSubtags(languageCode: 'sr', scriptCode: 'Latn'),
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        overscroll: false,
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.stylus,
        },
      ),
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF244638),
          primary: const Color(0xFF244638),
        ),
        appBarTheme: const AppBarTheme(
          toolbarHeight: 52,
          backgroundColor: AppColors.lightScaffoldColor,
          surfaceTintColor: Colors.transparent,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF244638),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(25),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFFAFAF8),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 13,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFFE3E7E0)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFFE3E7E0)),
          ),
        ),
        scaffoldBackgroundColor: AppColors.lightScaffoldColor,
        navigationBarTheme: NavigationBarThemeData(
          height: 66,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          indicatorColor: const Color(0xFFEDF3EC),
          labelTextStyle: WidgetStateProperty.all(
            const TextStyle(fontSize: 10, color: AppColors.lightPrimary),
          ),
        ),
        useMaterial3: true,
      ),
      home: widget.connect
          ? _Startup(
              loading: _loading,
              retry: () => setState(() => _loading = _connect()),
            )
          : const WelcomeScreen(),
      routes: {'/destinations': (_) => const CitiesScreen()},
    );
  }
}

class _Startup extends StatelessWidget {
  const _Startup({required this.loading, required this.retry});
  final Future<void> loading;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: loading,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    snapshot.error is StateError &&
                            (snapshot.error as StateError).message ==
                                'Firebase konfiguracija za veb nije uneta.'
                        ? 'Firebase konfiguracija za veb nije uneta.'
                        : 'Podaci nisu učitani. Proverite vezu i podešavanja Firebase-a.',
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: retry,
                    child: const Text('Pokušaj ponovo'),
                  ),
                  if (CatalogService.instance.remote?.hasPublicData ?? false)
                    TextButton(
                      onPressed: () async {
                        await AuthService.suspendPrivateSession();
                        if (!context.mounted) return;
                        Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const HomeScreen(),
                          ),
                        );
                      },
                      child: const Text('Pregledaj učitani katalog kao gost'),
                    ),
                ],
              ),
            ),
          ),
        );
      }
      if (AuthService.isAdmin) return const AdminScreen();
      return AuthService.currentUser == null
          ? const WelcomeScreen()
          : const HomeScreen();
    },
  );
}
