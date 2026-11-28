import '../../../core/localization/language_cubit.dart';
import '../domain/loyalty_models.dart';
import '../domain/loyalty_sizes.dart';

String loyaltyStatusLabel(LanguageCubit language, int status) =>
    language.translate('loyalty_status_$status');

String loyaltyFormatLabel(LanguageCubit language, String code) {
  return switch (code) {
    'SM' => language.translate('loyalty_format_sm'),
    'CL' => language.translate('loyalty_format_cl'),
    'RS' => language.translate('loyalty_format_rs'),
    _ => code,
  };
}

String loyaltyPosSystemLabel(LanguageCubit language, String? posSystem) {
  final key = normalizePosSystem(posSystem);
  return language.translate('loyalty_pos_sys_$key');
}

/// Слова кассира для выбранной кассы программы (0080): «в 1С» / «в iiko» / «на кассе».
class LoyaltyPosWords {
  const LoyaltyPosWords({required this.inPos, required this.ofPos});

  final String inPos;
  final String ofPos;
}

LoyaltyPosWords loyaltyPosWords(LanguageCubit language, String? posSystem) {
  final key = normalizePosSystem(posSystem);
  return LoyaltyPosWords(
    inPos: language.translate('loyalty_pos_sys_in_$key'),
    ofPos: language.translate('loyalty_pos_sys_of_$key'),
  );
}

String withPosWords(String text, LoyaltyPosWords words) =>
    text.replaceAll('{in}', words.inPos).replaceAll('{of}', words.ofPos);

String loyaltyOnecMethodLabel(LanguageCubit language, String method) {
  return language.translate(switch (method) {
    'find' => 'loyalty_onec_method_find',
    'release' => 'loyalty_onec_method_release',
    'purchase' => 'loyalty_onec_method_purchase',
    'cancel' => 'loyalty_onec_method_cancel',
    'ping' => 'loyalty_onec_method_ping',
    _ => 'loyalty_onec_method_other',
  });
}

String loyaltyTemplateVarHint(LanguageCubit language, String varName) {
  final key = 'loyalty_tpl_var_$varName';
  final translated = language.translate(key);
  return translated == key ? varName : translated;
}

String loyaltyModeLabel(LanguageCubit language, String? mode) {
  return language.translate(switch (mode) {
    'earn_burn' => 'loyalty_mode_earn_burn',
    'burn' => 'loyalty_mode_burn',
    _ => 'loyalty_mode_earn',
  });
}

String loyaltyWholesaleLabel(LanguageCubit language, String? flag) {
  return language.translate(switch (flag) {
    'pending' => 'loyalty_wholesale_pending',
    'confirmed' => 'loyalty_wholesale_confirmed',
    'dismissed' => 'loyalty_wholesale_dismissed',
    _ => 'loyalty_wholesale_none',
  });
}

String loyaltySizeCategoryLabel(LanguageCubit language, String category) {
  return language.translate(switch (category) {
    'SHOE' => 'loyalty_size_cat_shoe',
    'PANTS' => 'loyalty_size_cat_pants',
    'TOP' => 'loyalty_size_cat_top',
    _ => 'loyalty_size_cat_shoe',
  });
}

String loyaltyOfferTypeLabel(LanguageCubit language, String type) {
  return language.translate(
    type == 'NEW_ARRIVAL'
        ? 'loyalty_size_type_new_arrival'
        : 'loyalty_size_type_flash_sale',
  );
}

String loyaltyOfferStatusLabel(LanguageCubit language, String status) {
  return language.translate(switch (status) {
    'EXPIRED' => 'loyalty_size_status_expired',
    'SOLD_OUT' => 'loyalty_size_status_sold_out',
    _ => 'loyalty_size_status_active',
  });
}

String loyaltyOfferReasonLabel(LanguageCubit language, String? reason) {
  return language.translate(switch (reason) {
    'issued' => 'loyalty_offer_reason_issued',
    'expired' => 'loyalty_offer_reason_expired',
    'sold_out' => 'loyalty_offer_reason_sold_out',
    _ => 'loyalty_offer_cannot_issue',
  });
}

String loyaltyPriceProblemLabel(
  LanguageCubit language,
  OfferPriceProblem problem,
) {
  return language.translate(switch (problem) {
    OfferPriceProblem.invalid => 'loyalty_size_err_price_invalid',
    OfferPriceProblem.zero => 'loyalty_size_err_price_zero',
    OfferPriceProblem.tooBig => 'loyalty_size_err_price_too_big',
    OfferPriceProblem.required => 'loyalty_size_err_price_required',
    OfferPriceProblem.needOriginal => 'loyalty_size_err_price_need_original',
    OfferPriceProblem.notLower => 'loyalty_size_err_price_not_lower',
  });
}

String loyaltyRaffleStateLabel(LanguageCubit language, String state) {
  return language.translate(switch (state) {
    'upcoming' => 'loyalty_raffle_state_upcoming',
    'active' => 'loyalty_raffle_state_active',
    'ended' => 'loyalty_raffle_state_ended',
    'drawn' => 'loyalty_raffle_state_drawn',
    _ => 'loyalty_raffle_state_upcoming',
  });
}

String loyaltyRaffleCodeStateLabel(LanguageCubit language, String state) {
  return language.translate(switch (state) {
    'won' => 'loyalty_raffle_code_won',
    'cancelled' => 'loyalty_raffle_code_cancelled',
    _ => 'loyalty_raffle_code_active',
  });
}

String loyaltyClaimKindLabel(LanguageCubit language, String kind) {
  return language.translate(switch (kind) {
    'not_mine' => 'loyalty_claim_kind_not_mine',
    'cashback' => 'loyalty_claim_kind_cashback',
    _ => 'loyalty_claim_kind_items',
  });
}

String loyaltyPurchaseCondLabel(LanguageCubit language, String cond) {
  return language.translate(switch (cond) {
    'class_a' => 'loyalty_pf_cond_class_a',
    'regular' => 'loyalty_pf_cond_regular',
    'not_bought' => 'loyalty_pf_cond_not_bought',
    _ => 'loyalty_pf_cond_bought',
  });
}

String loyaltyReferrerSourceLabel(LanguageCubit language, String? source) {
  return language.translate(switch (source) {
    'manual' => 'loyalty_ref_src_manual',
    'link' => 'loyalty_ref_src_link',
    'install' => 'loyalty_ref_src_install',
    'match' => 'loyalty_ref_src_match',
    _ => 'loyalty_ref_src_unknown',
  });
}

String loyaltyMessageKindLabel(LanguageCubit language, String kind) {
  const known = {
    'keep_on_track': 'loyalty_msg_kind_keep_on_track',
    'keep_reachable': 'loyalty_msg_kind_keep_reachable',
    'keep_far': 'loyalty_msg_kind_keep_far',
    'keep_done': 'loyalty_msg_kind_keep_done',
    'up': 'loyalty_msg_kind_up',
    'month_kept': 'loyalty_msg_kind_month_kept',
    'month_down': 'loyalty_msg_kind_month_down',
    'welcome_bonus': 'loyalty_msg_kind_welcome_bonus',
    'raffle_code': 'loyalty_msg_kind_raffle_code',
    'raffle_win': 'loyalty_msg_kind_raffle_win',
    'referral_bonus': 'loyalty_msg_kind_referral_bonus',
    'claim_received': 'loyalty_msg_kind_claim_received',
    'claim_answer': 'loyalty_msg_kind_claim_answer',
    'size_flash': 'loyalty_msg_kind_size_flash',
    'size_new': 'loyalty_msg_kind_size_new',
    'birthday_coupon': 'loyalty_msg_kind_birthday_coupon',
    'birthday_remind': 'loyalty_msg_kind_birthday_remind',
    'dob_bonus': 'loyalty_msg_kind_dob_bonus',
    'broadcast': 'loyalty_msg_kind_broadcast',
    'purchase_earn': 'loyalty_msg_kind_purchase_earn',
    'purchase_earn_burn': 'loyalty_msg_kind_purchase_earn_burn',
    'purchase_burn': 'loyalty_msg_kind_purchase_burn',
    'purchase_return': 'loyalty_msg_kind_purchase_return',
    'status_up': 'loyalty_msg_kind_status_up',
    'expiry_soon': 'loyalty_msg_kind_expiry_soon',
    'test': 'loyalty_msg_kind_test',
  };
  final key = known[kind];
  return key == null ? kind : language.translate(key);
}
