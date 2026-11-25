import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:payk_ai_cfo_platform/core/localization/language_cubit.dart';
import 'package:payk_ai_cfo_platform/core/theme/app_theme.dart';
import 'package:payk_ai_cfo_platform/core/theme/ledger_layout.dart';
import 'package:payk_ai_cfo_platform/features/assistant/domain/assistant_repository.dart';
import 'package:payk_ai_cfo_platform/features/auth/bloc/auth_bloc.dart';
import 'package:payk_ai_cfo_platform/features/auth/bloc/auth_event.dart';
import 'package:payk_ai_cfo_platform/features/auth/bloc/auth_state.dart';
import 'package:payk_ai_cfo_platform/features/cash/bloc/cash_bloc.dart';
import 'package:payk_ai_cfo_platform/features/cash/bloc/cash_event.dart';
import 'package:payk_ai_cfo_platform/features/cash/bloc/cash_state.dart';
import 'package:payk_ai_cfo_platform/features/cash/domain/cash_repository.dart';
import 'package:payk_ai_cfo_platform/features/cash/domain/pos_documents.dart';
import 'package:payk_ai_cfo_platform/features/cash/domain/transaction_model.dart';
import 'package:payk_ai_cfo_platform/features/cash/presentation/cash_screen.dart';
import 'package:payk_ai_cfo_platform/features/permissions/cubit/permissions_cubit.dart';
import 'package:payk_ai_cfo_platform/features/permissions/domain/permissions_repository.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockCashBloc extends MockBloc<CashEvent, CashState>
    implements CashBloc {}

class _MockCashRepository extends Mock implements CashRepository {}

class _MockPosDocumentsRepository extends Mock
    implements PosDocumentsRepository {}

class _MockPermissionsRepository extends Mock
    implements PermissionsRepository {}

class _MockAssistantRepository extends Mock implements AssistantRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('App-wide icon standardization', () {
    test('LedgerTheme enforces consistent 20px icon defaults', () {
      for (final theme in [LedgerTheme.light, LedgerTheme.dark]) {
        expect(theme.iconTheme.size, LedgerIconSize.lg);
        expect(theme.appBarTheme.iconTheme?.size, LedgerIconSize.lg);
        expect(theme.appBarTheme.actionsIconTheme?.size, LedgerIconSize.lg);
        expect(
          theme.iconButtonTheme.style?.iconSize?.resolve({}),
          LedgerIconSize.lg,
        );
      }
    });

    test(
      'lib/ uses only TablerIcons and canonical icon sizes across all screens',
      () {
        const allowedSizes = {'14', '16', '18', '20', '22', '24', '40'};
        final libDir = Directory('lib');
        final dartFiles = libDir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'));

        final strayMaterialIcons = <String>[];
        final nonStandardSizes = <String>[];
        final iconCallPattern = RegExp(r'(?<![A-Za-z0-9_])Icon\s*\(');
        final sizePattern = RegExp(r'\bsize\s*:\s*([0-9]+(?:\.[0-9]+)?)\b');
        final materialPattern = RegExp(r'\bIcons\.\w+');

        for (final file in dartFiles) {
          final text = file.readAsStringSync();
          for (final match in materialPattern.allMatches(text)) {
            strayMaterialIcons.add('${file.path}: ${match.group(0)}');
          }
          var offset = 0;
          while (offset < text.length) {
            final match = iconCallPattern.firstMatch(text.substring(offset));
            if (match == null) break;
            final bodyStart = offset + match.end;
            var depth = 1;
            var j = bodyStart;
            while (j < text.length && depth > 0) {
              if (text[j] == '(') depth++;
              if (text[j] == ')') depth--;
              j++;
            }
            final body = text.substring(bodyStart, j - 1);
            final sizeMatch = sizePattern.firstMatch(body);
            if (sizeMatch != null) {
              final raw = sizeMatch.group(1)!;
              if (!allowedSizes.contains(raw)) {
                nonStandardSizes.add('${file.path}: size=$raw');
              }
            }
            offset = j;
          }
        }

        expect(strayMaterialIcons, isEmpty);
        expect(nonStandardSizes, isEmpty);
      },
    );
  });

  group('Redesigned Cash («Касса») & inner documents UX', () {
    late _MockAuthBloc authBloc;
    late _MockCashBloc cashBloc;
    late _MockCashRepository cashRepo;
    late _MockPosDocumentsRepository posRepo;
    late _MockPermissionsRepository permissionsRepo;
    late _MockAssistantRepository assistantRepo;
    late PermissionsCubit permissionsCubit;
    late LanguageCubit languageCubit;

    final sampleTx = Transaction(
      id: 'tx-1',
      title: 'Продажа #101',
      category: 'Продажи',
      amount: 450,
      isIncome: true,
      paymentMethod: PaymentMethod.cash,
      dateTime: DateTime(2026, 11, 25, 11, 30),
      cashierName: 'Али',
      registerId: '1',
      registerName: 'Главная касса',
    );

    final sampleReceipt = PosReceipt(
      id: 77,
      receiptNo: 1042,
      kind: 'sale',
      amount: 450,
      paymentMethod: 'cash',
      registerId: 1,
      registerName: 'Главная касса',
      cashierName: 'Али',
      occurredAt: DateTime(2026, 11, 25, 11, 30),
      linesCount: 1,
      returnState: 'none',
      discountAmount: 0,
      comment: null,
      lines: const [
        PosReceiptLine(
          movementId: 10,
          kind: 'sale',
          productId: 5,
          productName: 'Кофе арабика',
          unit: 'шт',
          qty: 2,
          price: 225,
          discount: 0,
          amount: 450,
          returnedQty: 0,
          toWriteoff: false,
        ),
      ],
    );

    final sampleWriteoff = WriteoffDoc(
      id: 5,
      number: 18,
      reason: 'defect',
      comment: 'Повреждена упаковка',
      totalCost: 120,
      author: 'Али',
      registerName: 'Главная касса',
      returnReceiptNo: null,
      occurredAt: DateTime(2026, 11, 25, 10, 0),
      lines: const [
        WriteoffLine(productName: 'Молоко 1л', unit: 'шт', qty: 3, cost: 120),
      ],
    );

    setUp(() {
      authBloc = _MockAuthBloc();
      cashBloc = _MockCashBloc();
      cashRepo = _MockCashRepository();
      posRepo = _MockPosDocumentsRepository();
      permissionsRepo = _MockPermissionsRepository();
      assistantRepo = _MockAssistantRepository();
      permissionsCubit = PermissionsCubit(permissionsRepo);
      languageCubit = LanguageCubit();

      const authState = AuthAuthenticated(
        username: 'director',
        role: UserRole.director,
        storeId: 1,
        storeName: 'MSX Алмоси',
      );
      when(() => authBloc.state).thenReturn(authState);
      whenListen(authBloc, Stream<AuthState>.fromIterable([authState]));

      final loaded = CashLoaded(
        transactions: [sampleTx],
        filteredTransactions: [sampleTx],
        filterType: 'all',
        query: '',
        activeShift: CashShift(
          id: 'shift-1',
          isOpen: true,
          openedAt: DateTime(2026, 11, 25, 9, 0),
          startingBalance: 1000,
          registerName: 'Главная касса',
          cashierName: 'Али',
        ),
        shifts: [
          CashShift(
            id: 'shift-1',
            isOpen: true,
            openedAt: DateTime(2026, 11, 25, 9, 0),
            startingBalance: 1000,
            registerName: 'Главная касса',
            cashierName: 'Али',
          ),
        ],
        summaries: const [
          CashSummary(
            registerId: '1',
            registerName: 'Главная касса',
            income: 5000,
            expense: 1200,
            net: 3800,
            hasOpenShift: true,
          ),
        ],
        registers: const [CashRegister(id: '1', name: 'Главная касса')],
      );
      when(() => cashBloc.state).thenReturn(loaded);
      whenListen(cashBloc, Stream<CashState>.fromIterable([loaded]));

      when(
        () => posRepo.posLoyalty(any()),
      ).thenAnswer((_) async => const PosLoyaltyLink(enabled: false));
      when(() => posRepo.receipts(kind: any(named: 'kind'))).thenAnswer(
        (_) async => PosReceiptPage(items: [sampleReceipt], total: 1),
      );
      when(() => posRepo.receipt(77)).thenAnswer((_) async => sampleReceipt);
      when(() => posRepo.writeoffs(reason: any(named: 'reason'))).thenAnswer(
        (_) async =>
            WriteoffPage(items: [sampleWriteoff], total: 1, totalCost: 120),
      );
    });

    tearDown(() async {
      await permissionsCubit.close();
      await languageCubit.close();
    });

    testWidgets(
      'renders Панель-style segmented Cash tabs and polished Receipts & Write-offs widgets',
      (tester) async {
        await tester.pumpWidget(
          MultiRepositoryProvider(
            providers: [
              RepositoryProvider<CashRepository>.value(value: cashRepo),
              RepositoryProvider<PosDocumentsRepository>.value(value: posRepo),
              RepositoryProvider<AssistantRepository>.value(
                value: assistantRepo,
              ),
            ],
            child: MultiBlocProvider(
              providers: [
                BlocProvider<AuthBloc>.value(value: authBloc),
                BlocProvider<CashBloc>.value(value: cashBloc),
                BlocProvider<PermissionsCubit>.value(value: permissionsCubit),
                BlocProvider<LanguageCubit>.value(value: languageCubit),
              ],
              child: MaterialApp(
                theme: LedgerTheme.light,
                locale: const Locale('ru'),
                localizationsDelegates: const [
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: const [Locale('ru'), Locale('tg')],
                home: const CashView(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Header + store subtitle + 4 top-level segments.
        expect(find.text('MSX Алмоси'), findsOneWidget);
        expect(find.text('Обзор'), findsOneWidget);
        expect(find.text('Операции'), findsWidgets);
        expect(find.text('Чеки'), findsWidgets);
        expect(find.text('Списания'), findsWidgets);

        // Overview hero, primary actions & KPIs.
        expect(find.text('Остаток в кассах'), findsOneWidget);
        expect(find.text('Продажа'), findsOneWidget);
        expect(find.text('Новая операция'), findsOneWidget);
        expect(find.text('Приход'), findsOneWidget);
        expect(find.text('Расход'), findsOneWidget);
        expect(find.text('Быстрый доступ'), findsOneWidget);

        // Switch to Операции tab.
        await tester.tap(find.text('Операции').first);
        await tester.pumpAndSettle();
        expect(find.text('Продажа #101'), findsWidgets);

        // Switch to Чеки tab and open receipt sheet.
        await tester.tap(find.text('Чеки').first);
        await tester.pumpAndSettle();
        expect(find.text('№1042'), findsOneWidget);
        expect(find.text('Чеков: 1'), findsOneWidget);

        await tester.tap(find.text('№1042'));
        await tester.pumpAndSettle();
        expect(find.text('Позиции чека'), findsOneWidget);
        expect(find.text('Кофе арабика'), findsOneWidget);
        expect(find.text('Вернуть'), findsOneWidget);
        expect(find.text('Обменять'), findsOneWidget);

        // Close receipt sheet via close icon button and switch to Списания tab.
        await tester.tap(find.byIcon(TablerIcons.x).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Списания').first);
        await tester.pumpAndSettle();
        expect(find.text('Всего списано'), findsOneWidget);
        expect(find.text('Актов: 1'), findsOneWidget);
        expect(find.text('№18'), findsOneWidget);

        // Open Новое списание sheet.
        await tester.tap(find.text('Новое списание'));
        await tester.pumpAndSettle();
        expect(find.text('Причина списания'), findsOneWidget);
      },
    );
  });
}
