import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/image_cache_extent.dart';
import '../../../presentation/widgets/ledger_barcode_scanner.dart';
import '../domain/loyalty_models.dart';
import '../domain/loyalty_repository.dart';
import '../domain/loyalty_sizes.dart';
import 'loyalty_format.dart';

String _newOfferRequestId() {
  final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
  final salt = Object().hashCode.toUnsigned(32).toRadixString(16);
  return 'so-$ts-$salt';
}

// ---------------------------------------------------------------- вкладка «Акции по размерам»

class LoyaltySizeOffersTab extends StatefulWidget {
  const LoyaltySizeOffersTab({super.key});

  @override
  State<LoyaltySizeOffersTab> createState() => _LoyaltySizeOffersTabState();
}

class _LoyaltySizeOffersTabState extends State<LoyaltySizeOffersTab> {
  String _status = 'ACTIVE';
  var _loading = true;
  var _loadingMore = false;
  var _loadSeq = 0;
  String? _error;
  List<SizeOfferRow> _items = const [];
  int? _nextBeforeId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await context.read<LoyaltyRepository>().sizeOffers(
        status: _status,
      );
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _items = page.items;
        _nextBeforeId = page.nextBeforeId;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final before = _nextBeforeId;
    if (before == null || _loadingMore) return;
    final seq = _loadSeq;
    setState(() => _loadingMore = true);
    try {
      final page = await context.read<LoyaltyRepository>().sizeOffers(
        status: _status,
        beforeId: before,
      );
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _items = [..._items, ...page.items];
        _nextBeforeId = page.nextBeforeId;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = error.toString();
        _loadingMore = false;
      });
    }
  }

  Future<void> _create() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _CreateSizeOfferSheet(),
    );
    if (created == true && mounted) {
      setState(() => _status = 'ACTIVE');
      await _load();
    }
  }

  Future<void> _openDetail(SizeOfferRow row) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SizeOfferDetailSheet(id: row.id),
    );
    if (changed == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final status in kSizeOfferStatuses)
                      ChoiceChip(
                        label: Text(loyaltyOfferStatusLabel(language, status)),
                        selected: _status == status,
                        onSelected: (_) {
                          if (_status == status) return;
                          setState(() => _status = status);
                          _load();
                        },
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: language.translate('loyalty_size_create'),
                onPressed: _create,
                icon: const Icon(TablerIcons.plus),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: _create,
            icon: const Icon(TablerIcons.shirt, size: 18),
            label: Text(language.translate('loyalty_size_create')),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Text(
              language.resolveMessage(_error!),
              style: TextStyle(color: colors.accentRed),
            )
          else if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Text(language.translate('loyalty_size_empty')),
            )
          else ...[
            for (final item in _items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: item.imageUrl != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          ApiClient().mediaUrl(item.imageUrl),
                          width: 48,
                          height: 48,
                          cacheWidth: thumbCacheExtent(context, 48),
                          cacheHeight: thumbCacheExtent(context, 48),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const Icon(TablerIcons.photo),
                        ),
                      )
                    : const Icon(TablerIcons.shirt),
                title: Text(item.title),
                subtitle: Text(
                  [
                    loyaltyOfferTypeLabel(language, item.type),
                    loyaltySizeCategoryLabel(language, item.category),
                    item.targetSizes.join(', '),
                    if (item.discountPrice != null)
                      '${item.discountPrice} ${item.currency}'
                    else if (item.originalPrice != null)
                      '${item.originalPrice} ${item.currency}',
                    '${language.translate('loyalty_size_sent')} ${item.sentCount} · '
                        '${language.translate('loyalty_size_claimed')} ${item.claimedCount} · '
                        '${language.translate('loyalty_size_issued')} ${item.issuedCount}',
                  ].join(' · '),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(
                  loyaltyOfferStatusLabel(language, item.status),
                  style: text.captionSans.copyWith(
                    color: item.status == 'ACTIVE'
                        ? colors.accentGreen
                        : colors.textSecondary,
                  ),
                ),
                onTap: () => _openDetail(item),
              ),
            if (_nextBeforeId != null)
              TextButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: Text(language.translate('loyalty_more')),
              ),
          ],
        ],
      ),
    );
  }
}

class _SizeOfferDetailSheet extends StatefulWidget {
  const _SizeOfferDetailSheet({required this.id});

  final int id;

  @override
  State<_SizeOfferDetailSheet> createState() => _SizeOfferDetailSheetState();
}

class _SizeOfferDetailSheetState extends State<_SizeOfferDetailSheet> {
  var _loading = true;
  var _busy = false;
  var _changed = false;
  String? _error;
  SizeOfferDetail? _detail;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final detail = await context.read<LoyaltyRepository>().sizeOffer(
        widget.id,
      );
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _markSoldOut() async {
    final language = context.read<LanguageCubit>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(language.translate('loyalty_size_sold_out')),
        content: Text(language.translate('loyalty_size_sold_out_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg, false),
            child: Text(language.translate('common_cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dlg, true),
            child: Text(language.translate('loyalty_size_sold_out')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<LoyaltyRepository>().soldOutSizeOffer(widget.id);
      _changed = true;
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final detail = _detail;
    final offer = detail?.offer;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: _loading
          ? const SizedBox(
              height: 160,
              child: Center(child: CircularProgressIndicator()),
            )
          : offer == null
          ? Text(language.resolveMessage(_error ?? ''))
          : ListView(
              shrinkWrap: true,
              children: [
                if (offer.imageUrl != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      ApiClient().mediaUrl(offer.imageUrl),
                      height: 180,
                      width: double.infinity,
                      cacheWidth: thumbCacheExtent(
                        context,
                        MediaQuery.sizeOf(context).width,
                      ),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Text(offer.title, style: text.h2Sans),
                const SizedBox(height: 4),
                Text(
                  [
                    loyaltyOfferTypeLabel(language, offer.type),
                    loyaltySizeCategoryLabel(language, offer.category),
                    loyaltyOfferStatusLabel(language, offer.status),
                  ].join(' · '),
                  style: text.captionSans.copyWith(color: colors.textSecondary),
                ),
                const SizedBox(height: 6),
                Text(
                  '${language.translate('loyalty_size_sizes')}: ${offer.targetSizes.join(', ')}',
                ),
                if (offer.originalPrice != null || offer.discountPrice != null)
                  Text(
                    [
                      if (offer.originalPrice != null)
                        '${language.translate('loyalty_size_price_original')}: ${offer.originalPrice} ${offer.currency}',
                      if (offer.discountPrice != null)
                        '${language.translate('loyalty_size_price_discount')}: ${offer.discountPrice} ${offer.currency}',
                    ].join(' · '),
                  ),
                if (offer.description != null) ...[
                  const SizedBox(height: 6),
                  Text(offer.description!),
                ],
                const SizedBox(height: 8),
                Text(
                  '${language.translate('loyalty_size_sent')}: ${offer.sentCount} · '
                  '${language.translate('loyalty_size_read')}: ${offer.readCount} · '
                  '${language.translate('loyalty_size_claimed')}: ${offer.claimedCount} · '
                  '${language.translate('loyalty_size_issued')}: ${offer.issuedCount}',
                  style: text.captionSans,
                ),
                if (offer.status == 'ACTIVE') ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: _busy ? null : _markSoldOut,
                    child: Text(language.translate('loyalty_size_sold_out')),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    language.resolveMessage(_error!),
                    style: TextStyle(color: colors.accentRed),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  '${language.translate('loyalty_size_claims_title')} (${detail!.claims.length})',
                  style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
                ),
                if (detail.claims.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      language.translate('loyalty_size_claims_empty'),
                      style: text.captionSans.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  )
                else
                  for (final claim in detail.claims)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${claim.memberName} · ${claim.phone}'),
                      subtitle: Text(
                        [
                          if (claim.size != null) claim.size!,
                          if (claim.promoCode != null) claim.promoCode!,
                          if (claim.issuedAt != null)
                            '${language.translate('loyalty_size_issued')}${claim.issuedByName != null ? ' (${claim.issuedByName})' : ''}',
                        ].join(' · '),
                      ),
                    ),
                TextButton(
                  onPressed: () => Navigator.pop(context, _changed),
                  child: Text(language.translate('common_cancel')),
                ),
              ],
            ),
    );
  }
}

class _CreateSizeOfferSheet extends StatefulWidget {
  const _CreateSizeOfferSheet();

  @override
  State<_CreateSizeOfferSheet> createState() => _CreateSizeOfferSheetState();
}

class _CreateSizeOfferSheetState extends State<_CreateSizeOfferSheet> {
  String _type = 'FLASH_SALE';
  String _category = 'SHOE';
  List<String> _sizes = const [];
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _originalPrice = TextEditingController();
  final _discountPrice = TextEditingController();
  final _hours = TextEditingController(text: '24');
  List<int>? _fileBytes;
  String? _fileName;
  int? _matchedCount;
  var _previewing = false;
  var _busy = false;
  String? _error;
  String _requestId = _newOfferRequestId();
  Timer? _previewDebounce;
  var _previewSeq = 0;

  @override
  void dispose() {
    _previewDebounce?.cancel();
    _title.dispose();
    _desc.dispose();
    _originalPrice.dispose();
    _discountPrice.dispose();
    _hours.dispose();
    super.dispose();
  }

  void _touchForm() {
    _requestId = _newOfferRequestId();
  }

  void _refreshPreview() {
    _previewDebounce?.cancel();
    if (_sizes.isEmpty) {
      _previewSeq++;
      setState(() {
        _matchedCount = 0;
        _previewing = false;
      });
      return;
    }
    setState(() => _previewing = true);
    _previewDebounce = Timer(const Duration(milliseconds: 300), () async {
      final seq = ++_previewSeq;
      try {
        final count = await context.read<LoyaltyRepository>().previewSizeOffer(
          category: _category,
          targetSizes: _sizes,
        );
        if (!mounted || seq != _previewSeq) return;
        setState(() {
          _matchedCount = count;
          _previewing = false;
        });
      } catch (_) {
        if (mounted && seq == _previewSeq) setState(() => _previewing = false);
      }
    });
  }

  Future<void> _pickPhoto() async {
    final language = context.read<LanguageCubit>();
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: false,
    );
    if (result == null || result.files.isEmpty || !mounted) return;
    final picked = result.files.first;
    if (picked.size > kOfferImageMaxBytes) {
      setState(() => _error = language.translate('loyalty_size_err_photo_big'));
      return;
    }
    var bytes = picked.bytes;
    if (bytes == null && picked.path != null) {
      final file = File(picked.path!);
      if (await file.length() > kOfferImageMaxBytes) {
        if (mounted) {
          setState(
            () => _error = language.translate('loyalty_size_err_photo_big'),
          );
        }
        return;
      }
      bytes = await file.readAsBytes();
    }
    if (!mounted || bytes == null) return;
    if (bytes.length > kOfferImageMaxBytes) {
      setState(() => _error = language.translate('loyalty_size_err_photo_big'));
      return;
    }
    _touchForm();
    setState(() {
      _fileBytes = bytes;
      _fileName = picked.name;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final language = context.read<LanguageCubit>();
    if (_fileBytes == null || _fileName == null) {
      setState(() => _error = language.translate('loyalty_size_err_photo'));
      return;
    }
    if (_sizes.isEmpty) {
      setState(() => _error = language.translate('loyalty_size_err_sizes'));
      return;
    }
    final title = _title.text.trim();
    if (title.isEmpty || title.length > kOfferTitleMax) {
      setState(() => _error = language.translate('loyalty_size_err_title'));
      return;
    }
    final problems = offerPriceProblems(
      _type,
      _originalPrice.text,
      _discountPrice.text,
    );
    if (problems.original != null) {
      setState(
        () => _error = loyaltyPriceProblemLabel(language, problems.original!),
      );
      return;
    }
    if (problems.discount != null) {
      setState(
        () => _error = loyaltyPriceProblemLabel(language, problems.discount!),
      );
      return;
    }
    final hours = int.tryParse(_hours.text.trim()) ?? 24;
    if (_type == 'FLASH_SALE' && !validHoursOk(hours)) {
      setState(() => _error = language.translate('loyalty_size_err_hours'));
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await context.read<LoyaltyRepository>().createSizeOffer(
        fileBytes: _fileBytes!,
        fileName: _fileName!,
        type: _type,
        category: _category,
        targetSizes: _sizes,
        title: title,
        description: _desc.text,
        originalPrice: parseOfferPrice(_originalPrice.text) ?? '',
        discountPrice: parseOfferPrice(_discountPrice.text) ?? '',
        validHours: _type == 'FLASH_SALE' ? hours : 24,
        requestId: _requestId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            language.translate(
              'loyalty_size_created',
              params: {'n': res.sentCount},
            ),
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final groups = kSizeGroups[_category] ?? const <List<String>>[];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(language.translate('loyalty_size_create'), style: text.h2Sans),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final t in kSizeOfferTypes)
                ChoiceChip(
                  label: Text(loyaltyOfferTypeLabel(language, t)),
                  selected: _type == t,
                  onSelected: (_) {
                    _touchForm();
                    setState(() => _type = t);
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final cat in kSizeCategories)
                ChoiceChip(
                  label: Text(loyaltySizeCategoryLabel(language, cat)),
                  selected: _category == cat,
                  onSelected: (_) {
                    if (_category == cat) return;
                    _touchForm();
                    setState(() {
                      _category = cat;
                      _sizes = const [];
                      _matchedCount = null;
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${language.translate('loyalty_size_sizes')} (${_sizes.length}/$kMaxTargetSizes)',
            style: text.captionSans.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 4),
          for (final row in groups) ...[
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final size in row)
                  FilterChip(
                    label: Text(size),
                    selected: _sizes.contains(size),
                    onSelected: (_) {
                      _touchForm();
                      setState(
                        () => _sizes = toggleSize(_sizes, size, _category),
                      );
                      _refreshPreview();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 4),
          ],
          if (_previewing)
            Text(
              '...',
              style: text.captionSans.copyWith(color: colors.textSecondary),
            )
          else if (_matchedCount != null)
            Text(
              language.translate(
                'loyalty_size_matched',
                params: {'n': _matchedCount!},
              ),
              style: text.captionSans.copyWith(
                color: _matchedCount! > 0 ? colors.brand : colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickPhoto,
            icon: const Icon(TablerIcons.photo, size: 18),
            label: Text(
              _fileName ?? language.translate('loyalty_size_pick_photo'),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            maxLength: kOfferTitleMax,
            onChanged: (_) => _touchForm(),
            decoration: InputDecoration(
              labelText: language.translate('loyalty_size_title_field'),
            ),
          ),
          TextField(
            controller: _desc,
            maxLength: kOfferTextMax,
            minLines: 2,
            maxLines: 4,
            onChanged: (_) => _touchForm(),
            decoration: InputDecoration(
              labelText: language.translate('loyalty_size_desc_field'),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _originalPrice,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => _touchForm(),
                  decoration: InputDecoration(
                    labelText: language.translate(
                      'loyalty_size_price_original',
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _discountPrice,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => _touchForm(),
                  decoration: InputDecoration(
                    labelText: language.translate(
                      'loyalty_size_price_discount',
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_type == 'FLASH_SALE') ...[
            const SizedBox(height: 8),
            Text(
              language.translate('loyalty_size_valid_hours'),
              style: text.captionSans.copyWith(color: colors.textSecondary),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final h in kValidHoursPresets)
                  ChoiceChip(
                    label: Text('$hч'),
                    selected: _hours.text.trim() == '$h',
                    onSelected: (_) {
                      _touchForm();
                      setState(() => _hours.text = '$h');
                    },
                  ),
              ],
            ),
            TextField(
              controller: _hours,
              keyboardType: TextInputType.number,
              onChanged: (_) => _touchForm(),
              decoration: InputDecoration(
                labelText: language.translate('loyalty_size_valid_hours'),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              language.resolveMessage(_error!),
              style: TextStyle(color: colors.accentRed),
            ),
          ],
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(language.translate('loyalty_size_send')),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- проверка и выдача кода акции на кассе

Future<void> showOfferCodeSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _OfferCodeSheet(),
  );
}

class _OfferCodeSheet extends StatefulWidget {
  const _OfferCodeSheet();

  @override
  State<_OfferCodeSheet> createState() => _OfferCodeSheetState();
}

class _OfferCodeSheetState extends State<_OfferCodeSheet> {
  final _code = TextEditingController();
  var _busy = false;
  String? _error;
  OfferCodeView? _view;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    if (_busy) return;
    final language = context.read<LanguageCubit>();
    final norm = normalizeOfferCode(_code.text);
    if (!isOfferCode(norm)) {
      setState(() => _error = language.translate('loyalty_offer_code_invalid'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final view = await context.read<LoyaltyRepository>().fetchOfferCode(norm);
      if (!mounted) return;
      setState(() {
        _view = view;
        _code.text = norm;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _busy = false;
      });
    }
  }

  Future<void> _issue() async {
    final view = _view;
    if (view == null || !view.canIssue) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await context.read<LoyaltyRepository>().issueOfferCode(
        view.promoCode,
      );
      if (!mounted) return;
      setState(() {
        _view = next;
        _busy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.read<LanguageCubit>().translate('loyalty_offer_issued_ok'),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _busy = false;
      });
    }
  }

  Future<void> _scan() async {
    final scanned = await LedgerBarcodeScanner.open(context);
    if (scanned == null || !mounted) return;
    _code.text = scanned;
    await _lookup();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final view = _view;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(
            language.translate('loyalty_offer_code_title'),
            style: text.h2Sans,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: language.translate('loyalty_offer_code_hint'),
                  ),
                  onSubmitted: (_) => _lookup(),
                ),
              ),
              IconButton(
                onPressed: _busy ? null : _scan,
                icon: const Icon(TablerIcons.scan),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _busy ? null : _lookup,
            child: Text(language.translate('loyalty_offer_code_check')),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              language.resolveMessage(_error!),
              style: TextStyle(color: colors.accentRed),
            ),
          ],
          if (view != null) ...[
            const Divider(height: 24),
            if (view.imageUrl != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  ApiClient().mediaUrl(view.imageUrl),
                  height: 150,
                  width: double.infinity,
                  cacheWidth: thumbCacheExtent(
                    context,
                    MediaQuery.sizeOf(context).width,
                  ),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              view.offerTitle,
              style: text.bodySans.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(
              [
                loyaltyOfferTypeLabel(language, view.offerType),
                loyaltySizeCategoryLabel(language, view.offerCategory),
                if (view.size != null)
                  '${language.translate('loyalty_size_one')}: ${view.size}',
              ].join(' · '),
            ),
            if (view.originalPrice != null || view.discountPrice != null)
              Text(
                [
                  if (view.originalPrice != null)
                    '${view.originalPrice} ${view.currency}',
                  if (view.discountPrice != null)
                    '→ ${view.discountPrice} ${view.currency}',
                ].join(' '),
                style: text.bodyMono.copyWith(fontWeight: FontWeight.w600),
              ),
            const SizedBox(height: 6),
            Text('${view.memberName} · ${view.memberPhone}'),
            const SizedBox(height: 10),
            if (view.canIssue)
              ElevatedButton(
                onPressed: _busy ? null : _issue,
                child: Text(language.translate('loyalty_offer_issue_action')),
              )
            else
              Text(
                loyaltyOfferReasonLabel(language, view.reason),
                style: TextStyle(
                  color: view.reason == 'issued'
                      ? colors.accentGreen
                      : colors.accentAmber,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(language.translate('common_cancel')),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- размеры клиента (касса + карточка участника)

class MemberSizesSection extends StatelessWidget {
  const MemberSizesSection({
    super.key,
    required this.member,
    required this.canEdit,
    this.onSaved,
  });

  final LoyaltyMember member;
  final bool canEdit;
  final ValueChanged<LoyaltyMember>? onSaved;

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final parts = <String>[
      if (member.shoeSize != null)
        '${language.translate('loyalty_size_cat_shoe')}: ${member.shoeSize}',
      if (member.pantsSize != null)
        '${language.translate('loyalty_size_cat_pants')}: ${member.pantsSize}',
      if (member.topSize != null)
        '${language.translate('loyalty_size_cat_top')}: ${member.topSize}',
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  language.translate('loyalty_member_sizes'),
                  style: text.captionSans.copyWith(color: colors.textSecondary),
                ),
                const SizedBox(height: 2),
                Text(
                  parts.isEmpty
                      ? language.translate('loyalty_member_sizes_empty')
                      : parts.join(' · '),
                  style: text.bodySans,
                ),
              ],
            ),
          ),
          if (canEdit)
            TextButton(
              onPressed: () async {
                final updated = await showMemberSizesSheet(context, member);
                if (updated != null) onSaved?.call(updated);
              },
              child: Text(language.translate('loyalty_member_sizes_edit')),
            ),
        ],
      ),
    );
  }
}

Future<LoyaltyMember?> showMemberSizesSheet(
  BuildContext context,
  LoyaltyMember member,
) {
  return showModalBottomSheet<LoyaltyMember>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _MemberSizesSheet(member: member),
  );
}

class _MemberSizesSheet extends StatefulWidget {
  const _MemberSizesSheet({required this.member});

  final LoyaltyMember member;

  @override
  State<_MemberSizesSheet> createState() => _MemberSizesSheetState();
}

class _MemberSizesSheetState extends State<_MemberSizesSheet> {
  String? _shoe;
  String? _pants;
  String? _top;
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _shoe = widget.member.shoeSize;
    _pants = widget.member.pantsSize;
    _top = widget.member.topSize;
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await context.read<LoyaltyRepository>().saveMemberSizes(
        widget.member.id,
        shoeSize: _shoe,
        pantsSize: _pants,
        topSize: _top,
      );
      if (!mounted) return;
      Navigator.pop(
        context,
        widget.member.copyWithSizes(
          shoeSize: saved.shoeSize ?? _shoe,
          pantsSize: saved.pantsSize ?? _pants,
          topSize: saved.topSize ?? _top,
          sizesUpdatedAt: saved.sizesUpdatedAt,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;

    Widget picker(
      String category,
      String? selected,
      ValueChanged<String?> onPick,
    ) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            loyaltySizeCategoryLabel(language, category),
            style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final size in sizesOf(category))
                ChoiceChip(
                  label: Text(size),
                  selected: selected == size,
                  onSelected: (v) => onPick(v ? size : null),
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(
            '${language.translate('loyalty_member_sizes')} · ${widget.member.name}',
            style: text.h2Sans,
          ),
          const SizedBox(height: 12),
          picker('SHOE', _shoe, (v) => setState(() => _shoe = v)),
          picker('PANTS', _pants, (v) => setState(() => _pants = v)),
          picker('TOP', _top, (v) => setState(() => _top = v)),
          if (_error != null)
            Text(
              language.resolveMessage(_error!),
              style: TextStyle(color: colors.accentRed),
            ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _busy ? null : _save,
            child: Text(language.translate('common_save')),
          ),
        ],
      ),
    );
  }
}
