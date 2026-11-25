import 'package:flutter_test/flutter_test.dart';
import 'package:payk_ai_cfo_platform/features/cash/domain/pos_documents.dart';
import 'package:payk_ai_cfo_platform/features/cash/domain/pos_pricing.dart';
import 'package:payk_ai_cfo_platform/features/leads/domain/lead_models.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/domain/loyalty_models.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/domain/loyalty_sizes.dart';
import 'package:payk_ai_cfo_platform/features/showcase/domain/showcase_models.dart';

void main() {
  test('pos cart matches server cent rounding and coupon/payk split', () {
    final plain = pricePosCart(lines: const [PosPriceLine(qty: 2, price: 10)]);
    expect(plain.totalCents, 2000);

    final discounted = pricePosCart(
      lines: const [
        PosPriceLine(qty: 1, price: 10, discountPercent: 10),
        PosPriceLine(qty: 1.5, price: 10),
      ],
      receiptDiscountPercent: 5,
    );
    // 10.00 − 10% = 9.00; 1.5 × 10.00 = 15.00; чек −5% от 24.00 = 1.20.
    expect(discounted.receiptDiscountCents, 120);
    expect(discounted.totalCents, 2280);
    expect(moneyApi(22.8), '22.80');
    expect(qtyApi(1.5), '1.5');
    expect(qtyApi(2), '2');

    final withCoupon = applyPosCoupon(discounted, 280);
    expect(withCoupon.beforeCouponCents, 2280);
    expect(withCoupon.couponCents, 280);
    expect(withCoupon.totalCents, 2000);
    expect(withCoupon.invalid, isFalse);

    final parts = posPayParts(
      totalCents: withCoupon.totalCents,
      paykCents: 500,
      payKind: posPayKindOf('mixed'),
      cardCents: 600,
    );
    expect(parts.moneyCents, 1500);
    expect(parts.cardCents, 600);
    expect(parts.cashCents, 900);
    expect(parts.invalid, isFalse);
  });

  test('receipt json keeps loyalty, return state, and quote fields', () {
    final receipt = PosReceipt.fromJson({
      'id': 7,
      'receipt_no': 14,
      'pos_kind': 'sale',
      'amount': '120.50',
      'payment_method': 'cash',
      'register_id': 3,
      'occurred_at': '2026-11-12T10:00:00Z',
      'lines_count': 1,
      'return_state': 'partial',
      'payk_amount': '10.50',
      'loyalty': {
        'bill_id': 55,
        'member': {'name': 'Али Р.', 'phone': '992***', 'status': 3},
        'earn': '2.20',
        'burn': '10.00',
        'round': '0.50',
        'coupon': '0.00',
        'mode': 'earn_burn',
      },
      'loyalty_note_code': 'claimed',
      'lines': [
        {
          'movement_id': 9,
          'kind': 'sale',
          'product_id': 4,
          'product_name': 'Нон',
          'qty': '2',
          'price': '10',
          'discount': '0',
          'amount': '20',
          'returned_qty': '1',
        },
      ],
    });
    expect(receipt.receiptNo, 14);
    expect(receipt.canAct, isTrue);
    expect(receipt.lines.single.leftQty, 1);
    expect(receipt.paykAmount, 10.5);
    expect(receipt.loyalty?.billId, 55);
    expect(receipt.loyalty?.memberName, 'Али Р.');
    expect(receipt.loyaltyNoteCode, 'claimed');

    final quote = ReturnQuote.fromJson({
      'total': '50.00',
      'payk_back': '5.00',
      'money_back': '45.00',
      'reversed_earn': '1.00',
      'burn_lost': '0.00',
      'member_deleted': false,
      'payk_kept': '0.00',
      'coupon_action': 'restored',
      'coupon_valid_to': '2026-12-01',
    });
    expect(quote.moneyBack, 45);
    expect(quote.paykBack, 5);
    expect(quote.couponAction, 'restored');
  });

  test('size offers validation and payk code parser', () {
    expect(normalizeSize(' 40,5 '), '40.5');
    expect(normalizeSize('2хl'), '2XL');
    expect(normalizeOfferCode('ав-12 3х'), 'AB123X');
    expect(isOfferCode(normalizeOfferCode('ав-12 3х')), isTrue);
    expect(isOfferCode('AB'), isFalse);

    final sorted = toggleSize(['42'], '40', 'SHOE');
    expect(sorted, ['40', '42']);

    final flashMissing = offerPriceProblems('FLASH_SALE', '', '');
    expect(flashMissing.original, OfferPriceProblem.required);
    expect(flashMissing.discount, OfferPriceProblem.required);

    final notLower = offerPriceProblems('FLASH_SALE', '100', '100');
    expect(notLower.discount, OfferPriceProblem.notLower);

    final okNew = offerPriceProblems('NEW_ARRIVAL', '', '');
    expect(okNew.original, isNull);
    expect(okNew.discount, isNull);

    expect(validHoursOk(24), isTrue);
    expect(validHoursOk(0), isFalse);
    expect(validHoursOk(169), isFalse);

    // 6-digit client code & Russian keyboard layout QR code
    final digits = parsePaykCode('123 456');
    expect(digits?.kind, 'digits');
    expect(digits?.code, '123456');

    final ruQr = parsePaykCode('ЗФНЛ-ДЖabc123');
    expect(ruQr?.kind, 'qr');
    expect(ruQr?.code, 'PAYK-L:abc123');
    expect(isPaykQrCode('PAYK-L:xyz'), isTrue);
  });

  test(
    'loyalty program, member 360, raffles, claims, onec, and filters parse',
    () {
      final state = LoyaltyProgramState.fromJson({
        'program': {'id': 1, 'title': 'ПАЙК', 'slug': 'payk', 'enabled': true},
        'config': {'hold_days': 14, 'code_digits': 6},
        'welcome': {'done_at': null, 'pending': 12},
        'terminals': [
          {
            'id': 2,
            'name': 'Касса 1',
            'format_code': 'SM',
            'is_active': true,
            'coin_enabled': true,
            'pos_register_id': 9,
          },
        ],
        'members': 8,
      });
      expect(state.program?.slug, 'payk');
      expect(state.codeDigits, 6);
      expect(state.welcomePending, 12);
      expect(state.terminals.single.posRegisterId, 9);

      final preview = LoyaltyPosState.fromJson({
        'preview': {
          'id': 5,
          'state': 'pending',
          'format': 'SM',
          'amount': 100,
          'amount_before_coupon': 110,
          'mode': 'earn_burn',
          'x': 2,
          'v': 4,
          'b': 4,
          'r': 0.5,
          'round_burn': 15,
          'round_cash': 85,
          'round_suggested': false,
          'cash_to_pay': 95.5,
          'client_confirmed': true,
          'coupon': {
            'applied': true,
            'amount': 10,
            'offer': 10,
            'usable': true,
          },
        },
        'member': {
          'id': 3,
          'first_name': 'Али',
          'last_name': 'Р',
          'phone': '992***',
          'status': 2,
          'balance': 12,
          'segment': 'AB',
          'is_regular': true,
          'wholesale_flag': 'pending',
          'sizes': {'shoe_size': '42', 'top_size': 'L'},
        },
      });
      expect(preview.preview.priced, isTrue);
      expect(preview.preview.canSuggestRound, isTrue);
      expect(preview.preview.roundBurn, 15);
      expect(preview.member.shoeSize, '42');
      expect(preview.member.topSize, 'L');

      final raffle = RaffleDetail.fromJson({
        'id': 4,
        'title': 'Весенний розыгрыш',
        'prizes': 'iPhone',
        'starts_on': '2026-11-01',
        'ends_on': '2026-11-30',
        'step_amount': 500,
        'winners_count': 3,
        'state': 'drawn',
        'stats': {'codes': 120, 'cancelled': 2, 'members': 45},
        'winners': [
          {
            'place': 1,
            'code': 'PK-001',
            'member_id': 3,
            'name': 'Али',
            'phone': '992***',
          },
        ],
      });
      expect(raffle.raffle.hasCodes, isTrue);
      expect(raffle.winners.single.code, 'PK-001');

      final claim = LoyaltyClaimsPage.fromJson({
        'total': 1,
        'open': 1,
        'overdue': 1,
        'items': [
          {
            'id': 11,
            'member': {'id': 3, 'name': 'Али'},
            'bill': {
              'id': 77,
              'number': '104',
              'ts': '2026-11-20',
              'amount': 90,
            },
            'kind': 'not_mine',
            'status': 'open',
            'overdue': true,
          },
        ],
      });
      expect(claim.open, 1);
      expect(claim.items.single.billId, 77);

      final onec = OnecApiState.fromJson({
        'base_path': '/api/ext/1c/v1',
        'keys': [
          {
            'id': 1,
            'name': 'Магазин 1',
            'prefix': 'pk_abc',
            'created_at': '2026-11-20',
          },
        ],
        'points': [
          {
            'id': 2,
            'organization': 'ООО Пайк',
            'shop': 'Точка 1',
            'terminal_id': 5,
            'created_at': '2026-11-20',
          },
        ],
      });
      expect(onec.keys.single.prefix, 'pk_abc');
      expect(onec.points.single.terminalId, 5);

      final query = MemberQuery(
        status: 2,
        purchase: const PurchaseCond(
          target: 'group',
          ref: 'dairy',
          cond: 'class_a',
          window: 90,
          fmt: 'SM',
        ),
        noVisitDays: 21,
      );
      final bFilters = query.broadcastFilters();
      expect(bFilters['status_level'], '2');
      expect(bFilters['no_visit_days'], 21);
      expect((bFilters['purchase'] as Map)['ref'], 'dairy');

      final finance = LoyaltyFinanceSummary.fromJson({
        'month': '2026-11',
        'cost': 1250,
        'pct': 0.045,
        'threshold': 0.08,
        'burned': 400,
        'previous': {'month': '2026-10', 'cost': 900, 'pct': 0.04},
        'liability': {
          'balance': 5000,
          'on_hold': 300,
          'debt': 10,
          'debtors': 1,
        },
      });
      expect(finance.balance, 5000);
      expect(finance.onHold, 300);

      final lead = LeadRow.fromJson({
        'id': 1,
        'created_at': '2026-11-24T10:00:00Z',
        'name': 'Фарход',
        'phone': '+992900000000',
        'status': 'new',
        'ref': 'loyalty-app',
        'showcase_title': 'Автоматизация магазина',
      });
      expect(lead.isFromApp, isTrue);
      expect(lead.showcaseTitle, 'Автоматизация магазина');
    },
  );

  test('showcase card keeps both languages', () {
    final card = ShowcaseCard.fromJson({
      'id': 1,
      'title_tj': 'Тоҷикӣ',
      'title_ru': 'Русский',
      'text_tj': '',
      'text_ru': '',
      'art': 'gem',
      'is_active': true,
      'state': 'live',
      'views': 4,
      'leads': 1,
    });
    expect(card.title('tg'), 'Тоҷикӣ');
    expect(card.title('ru'), 'Русский');
    expect(card.state, 'live');
    expect(card.toInput()['art'], 'gem');
  });
}
