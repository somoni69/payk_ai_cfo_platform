import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/theme/ledger_buttons.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../domain/jobs_models.dart';

/// Собрать тело запроса из полей формы: пустые строки → null, числа → int.
Map<String, dynamic> buildVacancyInput(
  Map<String, dynamic> base, {
  required String title,
  required String salaryFrom,
  required String salaryTo,
  required String hours,
  required String duties,
  required String requirements,
  required String city,
  required String address,
  required String phone,
  required String places,
  required String publishDays,
}) {
  String? text(String v) => v.trim().isEmpty ? null : v.trim();
  int? number(String v) => int.tryParse(v.replaceAll(RegExp(r'\s'), ''));
  final kind = base['salary_kind'];
  return {
    ...base,
    'title': title.trim(),
    'salary_from': kind == 'negotiable' ? null : number(salaryFrom),
    'salary_to': kind == 'range' ? number(salaryTo) : null,
    'hours_text': text(hours),
    'duties': [
      for (final line in duties.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ],
    'requirements_text': requirements.trim(),
    'city': text(city),
    'address': text(address),
    'phone': text(phone),
    'places': (number(places) ?? 1).clamp(1, 999),
    'publish_days': (number(publishDays) ?? 30).clamp(7, 90),
  };
}

/// Форма вакансии (новая или правка). Возвращает тело запроса или null.
Future<Map<String, dynamic>?> showVacancyForm(
  BuildContext context, {
  Vacancy? editing,
}) {
  final language = context.read<LanguageCubit>();
  final input = editing?.toInput() ?? emptyVacancyInput();
  String num(Object? v) => v == null ? '' : '$v';
  final title = TextEditingController(text: '${input['title'] ?? ''}');
  final salaryFrom = TextEditingController(text: num(input['salary_from']));
  final salaryTo = TextEditingController(text: num(input['salary_to']));
  final hours = TextEditingController(text: '${input['hours_text'] ?? ''}');
  final duties = TextEditingController(
    text: (input['duties'] as List? ?? const []).join('\n'),
  );
  final requirements = TextEditingController(
    text: '${input['requirements_text'] ?? ''}',
  );
  final city = TextEditingController(text: '${input['city'] ?? ''}');
  final address = TextEditingController(text: '${input['address'] ?? ''}');
  final phone = TextEditingController(text: '${input['phone'] ?? ''}');
  final places = TextEditingController(text: num(input['places']));
  final publishDays = TextEditingController(text: num(input['publish_days']));
  final perks = <String>{
    for (final p in input['perks'] as List? ?? const []) '$p',
  };
  final languages = <String>{
    for (final p in input['req_languages'] as List? ?? const []) '$p',
  };

  Map<String, dynamic> collect() => buildVacancyInput(
    {...input, 'perks': perks.toList(), 'req_languages': languages.toList()},
    title: title.text,
    salaryFrom: salaryFrom.text,
    salaryTo: salaryTo.text,
    hours: hours.text,
    duties: duties.text,
    requirements: requirements.text,
    city: city.text,
    address: address.text,
    phone: phone.text,
    places: places.text,
    publishDays: publishDays.text,
  );

  return LedgerBottomSheet.show<Map<String, dynamic>>(
    context: context,
    title: language.translate(
      editing == null ? 'jobs_form_titleNew' : 'jobs_form_titleEdit',
    ),
    disposables: [
      title,
      salaryFrom,
      salaryTo,
      hours,
      duties,
      requirements,
      city,
      address,
      phone,
      places,
      publishDays,
    ],
    builder: (ctx, setSheetState) {
      final colors = ctx.colors;
      final textStyles = ctx.textStyles;
      String t(String key) => language.translate(key);
      Widget gap() => const SizedBox(height: 12);
      Widget section(String key) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Text(
          t(key),
          style: textStyles.bodySans.copyWith(fontWeight: FontWeight.w600),
        ),
      );
      Widget field(
        TextEditingController c,
        String label, {
        String? hint,
        bool digits = false,
        int lines = 1,
        Key? key,
      }) => TextField(
        key: key,
        controller: c,
        minLines: lines,
        maxLines: lines == 1 ? 1 : lines + 3,
        keyboardType: digits ? TextInputType.number : null,
        inputFormatters: digits
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
        decoration: InputDecoration(labelText: label, hintText: hint),
      );
      Widget dropdown(String key, String label, List<String> values, String p) {
        final value = input[key];
        return DropdownButtonFormField<String>(
          key: ValueKey('vacancy-$key'),
          initialValue: values.contains(value) ? value as String : null,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final v in values)
              DropdownMenuItem(value: v, child: Text(t('${p}_$v'))),
          ],
          onChanged: (v) => setSheetState(() => input[key] = v),
        );
      }

      final kind = input['salary_kind'];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (editing?.rejectReason != null) ...[
            Text(
              '${t('jobs_form_rejected')}: ${editing!.rejectReason}',
              style: textStyles.captionSans.copyWith(color: colors.accentRed),
            ),
            gap(),
          ],
          Text(
            t('jobs_form_requiredHint'),
            style: textStyles.captionSans.copyWith(color: colors.textSecondary),
          ),
          section('jobs_form_sectionMain'),
          dropdown(
            'category',
            '${t('jobs_field_category')} *',
            kJobCategories,
            'jobs_category',
          ),
          gap(),
          field(
            title,
            '${t('jobs_field_title')} *',
            hint: t('jobs_form_titlePh'),
            key: const ValueKey('vacancy-title'),
          ),
          gap(),
          dropdown(
            'salary_kind',
            t('jobs_field_salary'),
            kJobSalaryKinds,
            'jobs_salary',
          ),
          if (kind != 'negotiable') ...[
            gap(),
            Row(
              children: [
                Expanded(
                  child: field(
                    salaryFrom,
                    t(switch (kind) {
                      'range' => 'jobs_salary_from',
                      'base_plus' => 'jobs_salary_base',
                      _ => 'jobs_salary_amount',
                    }),
                    digits: true,
                  ),
                ),
                if (kind == 'range') ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: field(salaryTo, t('jobs_salary_to'), digits: true),
                  ),
                ],
              ],
            ),
          ],
          gap(),
          dropdown(
            'schedule',
            t('jobs_field_schedule'),
            kJobSchedules,
            'jobs_schedule',
          ),
          gap(),
          field(hours, t('jobs_field_hours'), hint: t('jobs_form_hoursPh')),
          gap(),
          Text(t('jobs_field_perks'), style: textStyles.captionSans),
          Wrap(
            spacing: 6,
            children: [
              for (final p in kJobPerks)
                FilterChip(
                  label: Text(t('jobs_perk_$p')),
                  selected: perks.contains(p),
                  onSelected: (on) =>
                      setSheetState(() => on ? perks.add(p) : perks.remove(p)),
                ),
            ],
          ),
          gap(),
          field(
            duties,
            t('jobs_field_duties'),
            hint: t('jobs_form_dutiesPh'),
            lines: 3,
          ),
          section('jobs_field_requirements'),
          dropdown(
            'req_experience',
            t('jobs_field_experience'),
            kJobExperience,
            'jobs_experience',
          ),
          gap(),
          Text(t('jobs_field_languages'), style: textStyles.captionSans),
          Wrap(
            spacing: 6,
            children: [
              for (final l in kJobLanguages)
                FilterChip(
                  label: Text(t('jobs_language_$l')),
                  selected: languages.contains(l),
                  onSelected: (on) => setSheetState(
                    () => on ? languages.add(l) : languages.remove(l),
                  ),
                ),
            ],
          ),
          gap(),
          field(requirements, t('jobs_field_requirementsText'), lines: 2),
          section('jobs_form_sectionContact'),
          field(city, t('jobs_field_city')),
          gap(),
          field(address, '${t('jobs_field_address')} *'),
          gap(),
          field(phone, t('jobs_field_phone')),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t('jobs_form_showPhone')),
            subtitle: input['show_phone'] == true
                ? null
                : Text(t('jobs_form_chatOnly')),
            value: input['show_phone'] == true,
            onChanged: (v) => setSheetState(() => input['show_phone'] = v),
          ),
          section('jobs_form_sectionPublish'),
          Row(
            children: [
              Expanded(
                child: field(places, t('jobs_field_places'), digits: true),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: field(
                  publishDays,
                  t('jobs_field_publishDays'),
                  digits: true,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              t('jobs_form_publishDaysHint'),
              style: textStyles.captionSans.copyWith(color: colors.textTooltip),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: kLedgerModalButtonHeight,
            child: ElevatedButton(
              key: const ValueKey('vacancy-save'),
              onPressed: () {
                if (title.text.trim().isEmpty) return;
                Navigator.pop(ctx, collect());
              },
              child: Text(t('common_save')),
            ),
          ),
        ],
      );
    },
  );
}

/// Заявка на продвижение: raise или pin на N дней.
Future<({String kind, int days})?> showPromoSheet(
  BuildContext context, {
  required String prices,
}) {
  final language = context.read<LanguageCubit>();
  final days = TextEditingController(text: '7');
  var kind = 'raise';
  return LedgerBottomSheet.show<({String kind, int days})>(
    context: context,
    title: language.translate('jobs_promo_title'),
    disposables: [days],
    builder: (ctx, setSheetState) {
      final colors = ctx.colors;
      String t(String key) => language.translate(key);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'raise', label: Text(t('jobs_promo_raise'))),
              ButtonSegment(value: 'pin', label: Text(t('jobs_promo_pin'))),
            ],
            selected: {kind},
            onSelectionChanged: (v) => setSheetState(() => kind = v.first),
          ),
          if (kind == 'pin') ...[
            const SizedBox(height: 12),
            TextField(
              controller: days,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: t('jobs_promo_days')),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            t('jobs_promo_prices'),
            style: ctx.textStyles.captionSans.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            prices.trim().isEmpty ? t('jobs_promo_noPrices') : prices,
            style: ctx.textStyles.captionSans.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: kLedgerModalButtonHeight,
            child: ElevatedButton(
              key: const ValueKey('promo-send'),
              onPressed: () => Navigator.pop(ctx, (
                kind: kind,
                days: kind == 'pin'
                    ? (int.tryParse(days.text) ?? 7).clamp(1, 30)
                    : 1,
              )),
              child: Text(t('jobs_promo_send')),
            ),
          ),
        ],
      );
    },
  );
}

/// Профиль компании: название, город, о компании.
Future<({String name, String about, String? city})?> showPartnerForm(
  BuildContext context, {
  required JobPartner partner,
}) {
  final language = context.read<LanguageCubit>();
  final name = TextEditingController(text: partner.name);
  final city = TextEditingController(text: partner.city ?? '');
  final about = TextEditingController(text: partner.about);
  return LedgerBottomSheet.show<({String name, String about, String? city})>(
    context: context,
    title: language.translate('jobs_partner_title'),
    disposables: [name, city, about],
    builder: (ctx, setSheetState) {
      String t(String key) => language.translate(key);
      final valid = name.text.trim().length >= 2;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('partner-name'),
            controller: name,
            onChanged: (_) => setSheetState(() {}),
            decoration: InputDecoration(
              labelText: t('jobs_partner_name'),
              errorText: valid ? null : t('jobs_partner_nameRequired'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: city,
            decoration: InputDecoration(labelText: t('jobs_partner_city')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: about,
            minLines: 3,
            maxLines: 8,
            decoration: InputDecoration(labelText: t('jobs_partner_about')),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: kLedgerModalButtonHeight,
            child: ElevatedButton(
              key: const ValueKey('partner-save'),
              onPressed: valid
                  ? () => Navigator.pop(ctx, (
                      name: name.text.trim(),
                      about: about.text.trim(),
                      city: city.text.trim().isEmpty ? null : city.text.trim(),
                    ))
                  : null,
              child: Text(t('common_save')),
            ),
          ),
        ],
      );
    },
  );
}
