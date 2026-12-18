import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saku/core/presentation/components/saku_toast.dart';

void main() {
  tearDown(() {
    SakuToast.dismiss();
  });

  Widget buildHarness({required Widget home}) {
    return ScreenUtilInit(
      designSize: const Size(360, 690),
      minTextAdapt: true,
      builder: (_, __) => MaterialApp(
        navigatorObservers: [SakuToast.routeObserver],
        home: home,
      ),
    );
  }

  testWidgets(
    'Toast survives immediate Navigator.pop without resetting timer or looping across Overlay rebuilds',
    (tester) async {
      final mediaInsetNotifier = ValueNotifier<double>(0.0);
      addTearDown(mediaInsetNotifier.dispose);

      await tester.pumpWidget(
        ValueListenableBuilder<double>(
          valueListenable: mediaInsetNotifier,
          builder: (context, inset, _) {
            return ScreenUtilInit(
              designSize: const Size(360, 690),
              minTextAdapt: true,
              builder: (_, __) => MaterialApp(
                navigatorObservers: [SakuToast.routeObserver],
                builder: (ctx, child) => MediaQuery(
                  data: MediaQuery.of(ctx).copyWith(
                    viewInsets: EdgeInsets.only(bottom: inset),
                  ),
                  child: child!,
                ),
                home: Builder(
                  builder: (homeCtx) => Scaffold(
                    body: Center(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.push(
                            homeCtx,
                            MaterialPageRoute<void>(
                              builder: (adjustCtx) => Scaffold(
                                body: Center(
                                  child: ElevatedButton(
                                    onPressed: () {
                                      SakuToast.showSuccess(
                                        adjustCtx,
                                        'Jago balance adjusted successfully (781.862)',
                                      );
                                      Navigator.pop(adjustCtx);
                                    },
                                    child: const Text('Save Adjustment'),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                        child: const Text('Open Jago Adjust'),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Jago Adjust'));
      await tester.pumpAndSettle();

      // Trigger Save Adjustment -> showSuccess + immediate Navigator.pop
      await tester.tap(find.text('Save Adjustment'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Toast must remain visible on the parent page after pop completes
      expect(
        find.text('Jago balance adjusted successfully (781.862)'),
        findsOneWidget,
      );

      // Simulate repeated MediaQuery/Overlay rebuilds (e.g. keyboard closing frames)
      // over the next 2.0 seconds (total elapsed = 2.35s < 3.0s).
      for (int i = 1; i <= 10; i++) {
        mediaInsetNotifier.value = i * 12.0;
        await tester.pump(const Duration(milliseconds: 200));
      }

      // Still visible at 2.35s
      expect(
        find.text('Jago balance adjusted successfully (781.862)'),
        findsOneWidget,
      );

      // Advance past original 3.0s duration + 200ms reverse animation (2.35s + 1.0s = 3.35s).
      // Before the fix, UniqueKey() reset the 3.0s timer on every rebuild so it would still be stuck at 1.0s!
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.text('Jago balance adjusted successfully (781.862)'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Stale toast dismisses immediately when navigating to another page (Adjust Jago -> Adjust Dompet)',
    (tester) async {
      await tester.pumpWidget(
        buildHarness(
          home: Builder(
            builder: (homeCtx) => Scaffold(
              body: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        homeCtx,
                        MaterialPageRoute<void>(
                          builder: (jagoCtx) => Scaffold(
                            body: Center(
                              child: ElevatedButton(
                                onPressed: () {
                                  SakuToast.showSuccess(
                                    jagoCtx,
                                    'Jago balance adjusted successfully (781.862)',
                                  );
                                  Navigator.pop(jagoCtx);
                                },
                                child: const Text('Save Jago'),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                    child: const Text('Adjust Jago'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        homeCtx,
                        MaterialPageRoute<void>(
                          builder: (_) => const Scaffold(
                            body: Center(child: Text('Dompet Adjust Page')),
                          ),
                        ),
                      );
                    },
                    child: const Text('Adjust Dompet'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Enter Adjust Jago and save
      await tester.tap(find.text('Adjust Jago'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Jago'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Toast is visible back on Home
      expect(
        find.text('Jago balance adjusted successfully (781.862)'),
        findsOneWidget,
      );

      // 2. Immediately navigate into Adjust Dompet while toast timer hasn't expired
      await tester.tap(find.text('Adjust Dompet'));
      await tester.pumpAndSettle();

      expect(find.text('Dompet Adjust Page'), findsOneWidget);
      expect(
        find.text('Jago balance adjusted successfully (781.862)'),
        findsNothing,
      );
    },
  );
}
