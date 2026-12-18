import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/injection.dart';
import 'core/presentation/components/saku_toast.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_service.dart';
import 'core/localization/language_service.dart';
import 'core/localization/app_localizations.dart';
import 'core/services/notification_service.dart';
import 'core/services/sharing_intent_service.dart';
import 'core/models/voice_intent_model.dart';
import 'features/onboarding/presentation/pages/onboarding_wrapper.dart';
import 'features/transactions/presentation/pages/smart_import_review_page.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/services/saku_home_widget_service.dart';
import 'package:home_widget/home_widget.dart';
import 'features/settings/presentation/cubit/security_cubit.dart';
import 'features/settings/presentation/cubit/security_state.dart';
import 'features/settings/presentation/cubit/theme_cubit.dart';
import 'features/settings/presentation/cubit/language_cubit.dart';
import 'features/settings/presentation/pages/pin_page.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await setupLocator();
  await ThemeService.init();
  await LanguageService.init();
  await initializeDateFormatting('id_ID', null);
  await initializeDateFormatting('en_US', null);
  await NotificationService().init();
  await SakuHomeWidgetService.updateAllWidgets();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF1E293B),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(
    MultiBlocProvider(
      providers: [
        BlocProvider(create: (context) => locator<SecurityCubit>()),
        BlocProvider(create: (context) => locator<ThemeCubit>()),
        BlocProvider(create: (context) => locator<LanguageCubit>()),
      ],
      child: const AppLifecycleObserver(child: SakuApp()),
    ),
  );
}

class AppLifecycleObserver extends StatefulWidget {
  final Widget child;
  const AppLifecycleObserver({super.key, required this.child});

  @override
  State<AppLifecycleObserver> createState() => _AppLifecycleObserverState();
}

class _AppLifecycleObserverState extends State<AppLifecycleObserver>
    with WidgetsBindingObserver {
  StreamSubscription? _shareSub;
  StreamSubscription? _widgetClickSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initShareListener();
    _initWidgetClickListener();
  }

  void _initWidgetClickListener() {
    HomeWidget.initiallyLaunchedFromHomeWidget().then((uri) {
      if (uri != null) {
        _handleWidgetUri(uri);
      }
    });

    _widgetClickSub = HomeWidget.widgetClicked.listen((uri) {
      if (uri != null) {
        _handleWidgetUri(uri);
      }
    });
  }

  void _handleWidgetUri(Uri uri) {
    // Saku widgets launch the app seamlessly
    SakuHomeWidgetService.updateAllWidgets();
  }

  void _initShareListener() {
    final shareService = locator<SharingIntentService>();
    shareService.initSharingListener();
    _shareSub = shareService.onIntentsReceived.listen((intents) {
      if (intents.isNotEmpty) {
        _navigateToReviewPage(intents);
      }
    });
  }

  void _navigateToReviewPage(List<VoiceIntentModel> intents) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final isReceipt =
          intents.isNotEmpty &&
          intents.every(
            (i) => (i.note == null || i.note!.isEmpty) && i.wallet != null,
          );
      final source = isReceipt
          ? (intents.first.wallet != null
                ? 'Struk ${intents.first.wallet}'
                : 'Struk Transaksi')
          : 'Mind Space';
      rootNavigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (context) => SmartImportReviewPage(
            initialIntents: intents,
            sourceName: source,
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    _shareSub?.cancel();
    _widgetClickSub?.cancel();
    locator<SharingIntentService>().dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      context.read<SecurityCubit>().lockApp();
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

class SakuApp extends StatelessWidget {
  const SakuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(360, 690),
      minTextAdapt: true,
      builder: (context, child) => BlocBuilder<ThemeCubit, ThemeMode>(
        builder: (context, themeMode) => BlocBuilder<LanguageCubit, Locale>(
          builder: (context, currentLocale) => MaterialApp(
            navigatorKey: rootNavigatorKey,
            navigatorObservers: [SakuToast.routeObserver],
            title: 'Saku',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            locale: currentLocale,
            supportedLocales: const [Locale('id'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) {
              final isDark = Theme.of(context).brightness == Brightness.dark;
              final overlayStyle = SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: isDark
                    ? Brightness.light
                    : Brightness.dark,
                statusBarBrightness: isDark
                    ? Brightness.dark
                    : Brightness.light,
                systemNavigationBarColor: isDark
                    ? const Color(0xFF1E293B)
                    : const Color(0xFF1E293B),
                systemNavigationBarIconBrightness: Brightness.light,
              );

              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: overlayStyle,
                child: BlocBuilder<SecurityCubit, SecurityState>(
                  builder: (context, state) {
                    return Stack(
                      children: [
                        child!,
                        if (state.isLocked) const PinPage(mode: PinMode.verify),
                      ],
                    );
                  },
                ),
              );
            },
            home: const OnboardingWrapper(),
          ),
        ),
      ),
    );
  }
}
