import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk_ai_cfo_platform/core/theme/app_theme.dart';
import 'package:payk_ai_cfo_platform/presentation/widgets/payk_launch_splash.dart';
import 'package:payk_ai_cfo_platform/presentation/widgets/payk_logo.dart';

void main() {
  group('PaykLaunchSplashOverlay', () {
    testWidgets(
      'plays icon-to-wordmark choreography, waits for isReady, then exits cleanly with zero glass/neon',
      (tester) async {
        var isReady = false;
        var completedCount = 0;
        late StateSetter rebuild;

        await tester.pumpWidget(
          MaterialApp(
            theme: LedgerTheme.light,
            home: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    const Scaffold(body: Center(child: Text('HomeReady'))),
                    if (completedCount == 0)
                      PaykLaunchSplashOverlay(
                        isReady: isReady,
                        onCompleted: () {
                          setState(() => completedCount++);
                        },
                      ),
                  ],
                );
              },
            ),
          ),
        );

        // Zero glassmorphism or decorative blur/shader layers.
        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.byType(ShaderMask), findsNothing);

        // Stage 1 (~200ms): app_icon_master is visible, wordmark not revealed yet.
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.bySemanticsLabel('PAYK Business'), findsOneWidget);
        expect(find.byType(PaykLogo), findsNothing);

        // Stage 2 (~950ms): app mark has exited, full PAYK wordmark is centered.
        await tester.pump(const Duration(milliseconds: 750));
        expect(find.byType(PaykLogo), findsOneWidget);

        // Intro finished (~1250ms), but isReady is still false -> holds calmly.
        await tester.pump(const Duration(milliseconds: 300));
        expect(completedCount, 0);
        expect(find.byType(PaykLaunchSplashOverlay), findsOneWidget);

        // Auth resolves -> exit animation runs and unmounts overlay once.
        rebuild(() => isReady = true);
        await tester.pump();
        await tester.pumpAndSettle();

        expect(completedCount, 1);
        expect(find.byType(PaykLaunchSplashOverlay), findsNothing);
        expect(find.text('HomeReady'), findsOneWidget);
      },
    );

    testWidgets(
      'respects reduced motion (disableAnimations) and completes cleanly when ready',
      (tester) async {
        var completed = false;

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              theme: LedgerTheme.dark,
              home: PaykLaunchSplashOverlay(
                isReady: true,
                onCompleted: () => completed = true,
              ),
            ),
          ),
        );

        await tester.pump();
        expect(completed, isTrue);
      },
    );

    testWidgets('PaykBootstrapView renders cleanly on 360px screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(theme: LedgerTheme.light, home: const PaykBootstrapView()),
      );
      await tester.pump();

      expect(find.byType(PaykLogo), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
