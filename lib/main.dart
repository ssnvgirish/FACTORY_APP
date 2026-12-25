import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'core/di/injection.dart';
import 'core/router/app_router.dart';
import 'core/services/dropdown_config_provider.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/bloc/auth_bloc.dart';
import 'features/frames/presentation/bloc/frame_reports_bloc.dart';
import 'features/sheets/presentation/bloc/sheet_reports_bloc.dart';
import 'features/salary/presentation/bloc/salary_bloc.dart';
import 'features/admin/presentation/bloc/admin_bloc.dart';
import 'features/dashboard/presentation/bloc/dashboard_bloc.dart';
import 'features/scrap_regrind/presentation/bloc/scrap_regrind_bloc.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Real attestation in release builds (Play Integrity / App Attest); the debug
  // provider is only for local development.
  await FirebaseAppCheck.instance.activate(
    providerAndroid: kReleaseMode
        ? const AndroidPlayIntegrityProvider()
        : const AndroidDebugProvider(),
    providerApple: kReleaseMode
        ? const AppleAppAttestWithDeviceCheckFallbackProvider()
        : const AppleDebugProvider(),
  );

  // Offline persistence cuts repeat reads against the free Firestore quota.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );

  await initDependencies();

  // Best-effort load before runApp (works when a session is already
  // persisted). A fresh sign-in is covered by the auth listener below.
  try {
    await sl<DropdownConfigProvider>().load();
  } catch (e) {
    debugPrint('Dropdown config load failed: $e');
  }

  runApp(const FactoryApp());
}

class FactoryApp extends StatefulWidget {
  const FactoryApp({super.key});

  @override
  State<FactoryApp> createState() => _FactoryAppState();
}

class _FactoryAppState extends State<FactoryApp> {
  late final AuthBloc _authBloc;
  late final AppRouter _appRouter;

  @override
  void initState() {
    super.initState();
    _authBloc = sl<AuthBloc>()..add(AuthCheckRequested());

    // One broadcast stream shared by the router and the config reload.
    final authStream = _authBloc.stream.asBroadcastStream();
    _appRouter = AppRouter(authBloc: _authBloc, authStream: authStream);

    // Reload master/dropdown config once signed in, so a fresh install that
    // couldn't read Firestore while unauthenticated picks up the backend
    // tables (targets, machines, sections, …) instead of staying on defaults.
    authStream.listen((state) {
      if (state is AuthAuthenticated) {
        sl<DropdownConfigProvider>().load().catchError((Object e) {
          debugPrint('Dropdown config reload failed: $e');
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _authBloc),
        BlocProvider(create: (_) => sl<FrameReportsBloc>()),
        BlocProvider(create: (_) => sl<SheetReportsBloc>()),
        BlocProvider(create: (_) => sl<SalaryBloc>()),
        BlocProvider(create: (_) => sl<AdminBloc>()),
        BlocProvider(create: (_) => sl<DashboardBloc>()),
        BlocProvider(create: (_) => sl<ScrapRegrindBloc>()),
      ],
      child: MaterialApp.router(
        title: 'Prabitha QC',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        routerConfig: _appRouter.router,
      ),
    );
  }
}
