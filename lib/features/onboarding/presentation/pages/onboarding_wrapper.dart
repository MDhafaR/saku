import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:curved_navigation_bar/curved_navigation_bar.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../cubit/onboarding_cubit.dart';
import 'onboarding_page.dart';
import '../../../dashboard/presentation/pages/dashboard_page.dart';
import '../../../statistics/presentation/pages/statistics_page.dart';
import '../../../planner/presentation/pages/financial_planner_page.dart';
import '../../../debts/presentation/pages/debts_page.dart';
import '../../../settings/presentation/pages/settings_page.dart';
import '../../../transactions/presentation/pages/add_transaction_page.dart';
import '../../../../core/presentation/components/saku_toast.dart';
import '../../widgets/animated_fab.dart';

class OnboardingWrapper extends StatelessWidget {
  const OnboardingWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => OnboardingCubit()..checkOnboardingStatus(),
      child: BlocBuilder<OnboardingCubit, bool>(
        builder: (context, isOnboardingCompleted) {
          if (isOnboardingCompleted) {
            return const MainAppContent();
          } else {
            return const OnboardingScreen();
          }
        },
      ),
    );
  }
}

class MainAppContent extends StatefulWidget {
  const MainAppContent({super.key});

  @override
  State<MainAppContent> createState() => _MainAppContentState();
}

class _MainAppContentState extends State<MainAppContent> {
  int _currentIndex = 0;

  final List<Widget> _pages = [
    const DashboardPage(),
    const StatisticsPage(),
    const FinancialPlannerPage(),
    const DebtsPage(),
    SettingsPage(),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: const Color(0xFF1E293B),
      systemNavigationBarIconBrightness: Brightness.light,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        body: Stack(
          children: [
            // Main content
            IndexedStack(index: _currentIndex, children: _pages),
            // Animated Floating Action Button
            AnimatedFab(
              onPressed: _showAddTransactionBottomSheet,
              onShowAddTransaction: _showAddTransactionBottomSheet,
            ),
            // Curved Navigation Bar — 5 Menu Navigasi
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: CurvedNavigationBar(
                index: _currentIndex,
                onTap: (index) {
                  if (_currentIndex != index) {
                    SakuToast.dismiss();
                  }
                  setState(() {
                    _currentIndex = index;
                  });
                },
                backgroundColor: Colors.transparent,
                color: isDark
                    ? const Color(0xFF1E293B) // Dark slate — seragam dengan FAB
                    : const Color(0xFF1E293B), // Dark slate — light mode
                buttonBackgroundColor: cs.primary, // Biru aksen untuk item aktif
                height: 65.h.clamp(0.0, 75.0),
                animationDuration: const Duration(milliseconds: 300),
                animationCurve: Curves.easeInOut,
                items: List.generate(5, (index) {
                  final icons = [
                    Icons.home_rounded,
                    Icons.bar_chart_rounded,
                    Icons.calendar_month_rounded,
                    Icons.menu_book_rounded,
                    Icons.settings_rounded,
                  ];
                  return Icon(
                    icons[index],
                    color: Colors.white,
                    size: 22.sp,
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddTransactionBottomSheet() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AddTransactionPage()),
    );
  }
}
