import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk_ai_cfo_platform/core/localization/language_cubit.dart';
import 'package:payk_ai_cfo_platform/core/theme/app_theme.dart';
import 'package:payk_ai_cfo_platform/presentation/widgets/ledger_bottom_sheet.dart';

/// Regression: the sheet's back-guard must follow the text controllers passed
/// in `disposables`, and those controllers must outlive the close animation.
void main() {
  late LanguageCubit language;

  setUp(() => language = LanguageCubit());
  tearDown(() => language.close());

  Future<TextEditingController> openSheet(WidgetTester tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      BlocProvider<LanguageCubit>.value(
        value: language,
        child: MaterialApp(
          theme: LedgerTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => LedgerBottomSheet.show<void>(
                    context: context,
                    title: 'Sheet',
                    isDirty: () => controller.text.trim().isNotEmpty,
                    disposables: [controller],
                    builder: (sheetContext, _) => TextField(
                      key: const Key('field'),
                      controller: controller,
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return controller;
  }

  bool canPop(WidgetTester tester) {
    // The sheet host's PopScope is the innermost (last) one in the tree.
    final scope = tester
        .widgetList(find.byWidgetPredicate((w) => w is PopScope))
        .last;
    return (scope as PopScope).canPop;
  }

  testWidgets('PopScope.canPop follows the disposable controller', (
    tester,
  ) async {
    final controller = await openSheet(tester);
    expect(canPop(tester), isTrue);

    // Typing (not setSheetState) must flip the guard.
    controller.text = 'draft';
    await tester.pump();
    expect(canPop(tester), isFalse);

    controller.clear();
    await tester.pump();
    expect(canPop(tester), isTrue);
  });

  testWidgets('a dirty sheet asks before closing on back', (tester) async {
    final controller = await openSheet(tester);
    controller.text = 'draft';
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // Discard dialog is shown and the sheet is still open.
    expect(find.byKey(const Key('field')), findsOneWidget);
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('controllers are disposed only after the sheet is gone', (
    tester,
  ) async {
    final controller = await openSheet(tester);

    Navigator.of(tester.element(find.byKey(const Key('field')))).pop();
    // Mid close-animation the TextField still uses the controller.
    await tester.pump(const Duration(milliseconds: 50));
    expect(() => controller.text, returnsNormally);
    expect(tester.takeException(), isNull);

    await tester.pumpAndSettle();
    expect(find.byKey(const Key('field')), findsNothing);
    expect(tester.takeException(), isNull);
    // Disposed with the sheet: further listeners are rejected.
    expect(() => controller.addListener(() {}), throwsFlutterError);
  });
}
