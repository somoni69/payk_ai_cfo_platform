import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/confirm_dialog.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../domain/store_chat_models.dart';
import '../domain/store_chat_repository.dart';
import 'loyalty_care_ui.dart';

/// Файл в чат — не больше 20 МБ.
const _kChatFileMaxBytes = 20 * 1024 * 1024;

String storeChatLabelText(LanguageCubit language, String label) =>
    language.translate('loyalty_chat_label_$label');

CareTone _labelTone(String label) => switch (label) {
  'dispute' => CareTone.bad,
  'wait' => CareTone.muted,
  _ => CareTone.info,
};

/// «Лояльность → Чаты»: диалоги клиентов «ПАЙК» со своим магазином.
class LoyaltyStoreChatsTab extends StatefulWidget {
  const LoyaltyStoreChatsTab({
    super.key,
    required this.canAct,
    this.onUnreadChanged,
  });

  final bool canAct;
  final ValueChanged<int>? onUnreadChanged;

  @override
  State<LoyaltyStoreChatsTab> createState() => _LoyaltyStoreChatsTabState();
}

class _LoyaltyStoreChatsTabState extends State<LoyaltyStoreChatsTab> {
  late final StoreChatRepository _repo = context.read<StoreChatRepository>();
  var _filter = 'all';
  var _loading = true;
  var _seq = 0;
  String? _error;
  List<StoreThread> _threads = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _loading = _threads.isEmpty;
      _error = null;
    });
    try {
      final threads = await _repo.threads(_filter);
      if (!mounted || seq != _seq) return;
      setState(() {
        _threads = threads;
        _loading = false;
      });
      _refreshUnread();
    } catch (error) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _refreshUnread() async {
    if (widget.onUnreadChanged == null) return;
    try {
      final n = await _repo.unread();
      if (mounted) widget.onUnreadChanged!(n);
    } catch (_) {}
  }

  Future<void> _open(StoreThread thread) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StoreChatScreen(
          repo: _repo,
          threadId: thread.id,
          canAct: widget.canAct,
        ),
      ),
    );
    if (mounted) await _load();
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in kStoreChatFilters)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(language.translate('loyalty_chat_filter_$f')),
                      selected: _filter == f,
                      onSelected: (_) {
                        setState(() {
                          _filter = f;
                          _threads = const [];
                        });
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          if (widget.canAct)
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () => showChatTemplatesSheet(context, _repo),
                  icon: const Icon(TablerIcons.file_text, size: 18),
                  label: Text(language.translate('loyalty_chat_templates')),
                ),
                TextButton.icon(
                  onPressed: () => showChatSettingsSheet(context, _repo),
                  icon: const Icon(TablerIcons.settings, size: 18),
                  label: Text(language.translate('loyalty_chat_settings')),
                ),
              ],
            ),
          const SizedBox(height: 8),
          if (_loading)
            const CareLoading()
          else if (_error != null)
            CareError(error: _error!, onRetry: _load)
          else if (_threads.isEmpty)
            _filter == 'all'
                ? CareEmpty(
                    title: language.translate('loyalty_chat_no_threads'),
                    hint: language.translate('loyalty_chat_no_threads_hint'),
                  )
                : CareEmpty(
                    title: language.translate('loyalty_chat_no_filtered'),
                  )
          else
            for (final th in _threads)
              ListTile(
                key: ValueKey('storechat-thread-${th.id}'),
                contentPadding: EdgeInsets.zero,
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        th.peerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: th.staffUnread > 0
                            ? const TextStyle(fontWeight: FontWeight.w700)
                            : null,
                      ),
                    ),
                    if (th.lastAt != null)
                      Text(
                        careDate(th.lastAt, withTime: true),
                        style: text.smallSans.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                  ],
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (th.peerPhone != null) Text(th.peerPhone!),
                        if (th.label != null)
                          CarePill(
                            storeChatLabelText(language, th.label!),
                            tone: _labelTone(th.label!),
                          ),
                      ],
                    ),
                    if (th.lastText != null)
                      Text(
                        th.lastText!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (th.assigneeName != null)
                      Text(
                        '${language.translate('loyalty_chat_assignee')}: ${th.assigneeName}',
                        style: text.smallSans.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                  ],
                ),
                trailing: th.staffUnread > 0
                    ? CircleAvatar(
                        radius: 12,
                        backgroundColor: colors.accentRed,
                        child: Text(
                          '${th.staffUnread}',
                          style: TextStyle(color: colors.onBrand, fontSize: 11),
                        ),
                      )
                    : null,
                onTap: () => _open(th),
              ),
        ],
      ),
    );
  }
}

/// «Написать в чат» из карточки клиента: открыть или создать диалог.
Future<void> openStoreChatForMember(
  BuildContext context, {
  required int memberId,
  required bool canAct,
}) async {
  final repo = context.read<StoreChatRepository>();
  final language = context.read<LanguageCubit>();
  final navigator = Navigator.of(context);
  try {
    final thread = await repo.open(memberId);
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            StoreChatScreen(repo: repo, threadId: thread.id, canAct: canAct),
      ),
    );
  } catch (error) {
    if (context.mounted) {
      careSnack(context, language.resolveMessage(error.toString()));
    }
  }
}

/// Окно диалога: лента, ответ текстом, шаблоном, фото или файлом.
class StoreChatScreen extends StatefulWidget {
  const StoreChatScreen({
    super.key,
    required this.repo,
    required this.threadId,
    required this.canAct,
    this.pollInterval = const Duration(seconds: 20),
  });

  final StoreChatRepository repo;
  final int threadId;
  final bool canAct;
  final Duration? pollInterval;

  @override
  State<StoreChatScreen> createState() => _StoreChatScreenState();
}

class _StoreChatScreenState extends State<StoreChatScreen> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  Timer? _poll;
  StoreMessagesPage? _page;
  List<ChatAssignee> _assignees = const [];
  List<ChatTemplate>? _templates;
  String? _error;
  var _sending = false;
  var _closed = false;
  var _reading = false;

  /// Исправляемое сообщение; [_draft] — недописанный ответ, он вернётся в поле
  /// после исправления или отмены.
  StoreMessage? _editing;
  var _draft = '';

  /// Растёт с каждым исправлением: лента, запрошенная раньше, несёт старый текст.
  var _editRev = 0;

  StoreChatRepository get _repo => widget.repo;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.canAct) {
      _repo
          .assignees()
          .then((list) {
            if (mounted) setState(() => _assignees = list);
          })
          .catchError((Object _) {});
    }
    final interval = widget.pollInterval;
    if (interval != null) {
      _poll = Timer.periodic(interval, (_) => _load(silent: true));
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    final rev = _editRev;
    try {
      final page = await _repo.messages(widget.threadId);
      if (!mounted) return;
      if (rev != _editRev) return await _load(silent: silent);
      setState(() {
        _page = page;
        _error = null;
      });
      _markRead(page);
    } catch (error) {
      if (!mounted || silent) return;
      setState(() => _error = error.toString());
    }
  }

  void _markRead(StoreMessagesPage page) {
    if (!widget.canAct || _reading) return;
    final unread =
        page.thread.staffUnread > 0 ||
        page.items.any((m) => m.side == 'member' && m.readAt == null);
    if (!unread) return;
    _reading = true;
    _repo
        .markRead(widget.threadId)
        .catchError((Object _) {})
        .whenComplete(() => _reading = false);
  }

  Future<void> _send() async {
    final value = _text.text.trim();
    if (value.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final msg = await _repo.send(widget.threadId, value);
      if (!mounted) return;
      _text.clear();
      setState(() {
        _page = _page?.append(msg);
        _sending = false;
      });
    } catch (error) {
      _onSendError(error);
    }
  }

  void _setText(String value) {
    _text.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  void _startEdit(StoreMessage message) {
    if (_sending) return;
    setState(() {
      if (_editing == null) _draft = _text.text;
      _editing = message;
    });
    _setText(message.text ?? '');
    _focus.requestFocus();
  }

  void _stopEdit() {
    setState(() => _editing = null);
    _setText(_draft);
    _draft = '';
  }

  Future<void> _saveEdit() async {
    final editing = _editing;
    final value = _text.text.trim();
    if (editing == null || value.isEmpty || _sending) return;
    if (value == editing.text?.trim()) return _stopEdit();
    setState(() => _sending = true);
    try {
      final msg = await _repo.editMessage(widget.threadId, editing.id, value);
      if (!mounted) return;
      setState(() {
        _editRev++;
        _page = _page?.replace(msg);
        _sending = false;
      });
      _stopEdit();
    } catch (error) {
      _onSendError(error);
    }
  }

  void _onSendError(Object error) {
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (error is StoreChatClosedException) _closed = true;
    });
    careSnack(
      context,
      context.read<LanguageCubit>().resolveMessage(error.toString()),
    );
    if (error is StoreChatClosedException) _load();
  }

  Future<void> _attach(String kind) async {
    final language = context.read<LanguageCubit>();
    final result = await FilePicker.platform.pickFiles(
      type: kind == 'photo' ? FileType.image : FileType.any,
      withData: true,
    );
    if (result == null || result.files.isEmpty || !mounted) return;
    final picked = result.files.first;
    var bytes = picked.bytes;
    if (bytes == null && picked.path != null) {
      final file = File(picked.path!);
      if (await file.length() > _kChatFileMaxBytes) {
        if (mounted) {
          careSnack(context, language.translate('loyalty_chat_file_big'));
        }
        return;
      }
      bytes = await file.readAsBytes();
    }
    if (!mounted || bytes == null) return;
    if (bytes.length > _kChatFileMaxBytes) {
      careSnack(context, language.translate('loyalty_chat_file_big'));
      return;
    }
    setState(() => _sending = true);
    try {
      final msg = await _repo.sendFile(
        widget.threadId,
        bytes: bytes,
        fileName: picked.name,
        kind: kind,
      );
      if (!mounted) return;
      setState(() {
        _page = _page?.append(msg);
        _sending = false;
      });
    } catch (error) {
      _onSendError(error);
    }
  }

  Future<void> _assign(int? id) async {
    try {
      final thread = await _repo.assign(widget.threadId, id);
      if (!mounted || _page == null) return;
      setState(
        () => _page = StoreMessagesPage(thread: thread, items: _page!.items),
      );
    } catch (error) {
      if (mounted) {
        careSnack(
          context,
          context.read<LanguageCubit>().resolveMessage(error.toString()),
        );
      }
    }
  }

  Future<void> _pickTemplate() async {
    final language = context.read<LanguageCubit>();
    try {
      _templates ??= await _repo.templates();
    } catch (error) {
      if (mounted) careSnack(context, language.resolveMessage('$error'));
      return;
    }
    // Пока шаблоны грузились, могли начать исправление — в него не вставляем.
    if (!mounted || _editing != null) return;
    final templates = _templates!;
    final picked = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          if (templates.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(language.translate('loyalty_chat_no_templates')),
            ),
          for (final t in templates)
            ListTile(
              title: Text(t.title),
              subtitle: Text(
                t.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => Navigator.pop(ctx, t.text),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final prev = _text.text.trim();
    final next = prev.isEmpty ? picked : '${_text.text.trimRight()}\n$picked';
    _text.text = next.length > kStoreChatTextMax
        ? next.substring(0, kStoreChatTextMax)
        : next;
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final page = _page;
    final thread = page?.thread;
    final blocked =
        thread != null && (thread.gone || !thread.chatOn || _closed);
    final canEdit = widget.canAct && !blocked;
    final now = DateTime.now();

    Widget body;
    if (page == null) {
      body = _error != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: CareError(error: _error!, onRetry: _load),
            )
          : const Padding(padding: EdgeInsets.all(16), child: CareLoading());
    } else {
      final items = page.items.reversed.toList();
      body = items.isEmpty
          ? Center(child: Text(language.translate('loyalty_chat_empty')))
          : ListView.builder(
              reverse: true,
              padding: const EdgeInsets.all(12),
              itemCount: items.length,
              itemBuilder: (_, i) => _Bubble(
                key: ValueKey(items[i].id),
                message: items[i],
                thread: page.thread,
                editing: _editing?.id == items[i].id,
                showEdit: canEdit && items[i].canEditAt(now),
                onEdit: _sending ? null : () => _startEdit(items[i]),
              ),
            );
    }

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        title: thread == null
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(thread.peerName, overflow: TextOverflow.ellipsis),
                  Text(
                    [
                      ?thread.peerPhone,
                      if (thread.label != null)
                        storeChatLabelText(language, thread.label!),
                    ].join(' · '),
                    style: text.smallSans.copyWith(color: colors.textSecondary),
                  ),
                ],
              ),
        actions: [
          IconButton(
            tooltip: language.translate('common_retry'),
            onPressed: _load,
            icon: const Icon(TablerIcons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (thread != null && widget.canAct)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: DropdownButtonFormField<int?>(
                initialValue: thread.assigneeId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: language.translate('loyalty_chat_assignee'),
                ),
                items: [
                  DropdownMenuItem<int?>(
                    value: null,
                    child: Text(language.translate('loyalty_chat_no_assignee')),
                  ),
                  for (final a in _assignees)
                    DropdownMenuItem<int?>(value: a.id, child: Text(a.name)),
                  if (thread.assigneeId != null &&
                      !_assignees.any((a) => a.id == thread.assigneeId))
                    DropdownMenuItem<int?>(
                      value: thread.assigneeId,
                      child: Text(
                        thread.assigneeName ?? '#${thread.assigneeId}',
                      ),
                    ),
                ],
                onChanged: _assign,
              ),
            )
          else if (thread?.assigneeName != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                '${language.translate('loyalty_chat_assignee')}: ${thread!.assigneeName}',
              ),
            ),
          Expanded(child: body),
          if (_editing != null && canEdit)
            _EditingBar(
              text: _editing!.text ?? '',
              onCancel: _sending ? null : _stopEdit,
            ),
          if (thread != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: !widget.canAct
                    ? CareNote(
                        tone: CareTone.muted,
                        child: Text(
                          language.translate('loyalty_chat_read_only'),
                        ),
                      )
                    : blocked
                    ? CareNote(
                        tone: CareTone.muted,
                        icon: TablerIcons.lock,
                        child: Text(
                          language.translate(
                            thread.gone
                                ? 'loyalty_chat_gone'
                                : 'loyalty_chat_off',
                          ),
                        ),
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          // При исправлении меняется только текст.
                          if (_editing == null)
                            PopupMenuButton<String>(
                              tooltip: language.translate(
                                'loyalty_chat_attach',
                              ),
                              icon: const Icon(TablerIcons.paperclip),
                              enabled: !_sending,
                              onSelected: (v) =>
                                  v == 'tpl' ? _pickTemplate() : _attach(v),
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'tpl',
                                  child: Text(
                                    language.translate('loyalty_chat_template'),
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'photo',
                                  child: Text(
                                    language.translate('loyalty_chat_photo'),
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'file',
                                  child: Text(
                                    language.translate('loyalty_chat_file'),
                                  ),
                                ),
                              ],
                            ),
                          Expanded(
                            child: TextField(
                              key: const ValueKey('store-chat-input'),
                              controller: _text,
                              focusNode: _focus,
                              readOnly: _sending && _editing != null,
                              minLines: 1,
                              maxLines: 5,
                              maxLength: kStoreChatTextMax,
                              decoration: InputDecoration(
                                hintText: language.translate(
                                  'loyalty_chat_placeholder',
                                ),
                                counterText: '',
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: language.translate(
                              _editing == null
                                  ? 'loyalty_chat_send'
                                  : 'loyalty_chat_edit_save',
                            ),
                            onPressed: _sending
                                ? null
                                : _editing == null
                                ? _send
                                : _saveEdit,
                            icon: Icon(
                              _editing == null
                                  ? TablerIcons.send
                                  : TablerIcons.check,
                              color: colors.brand,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Плашка над полем: какое сообщение исправляем и крестик отмены.
class _EditingBar extends StatelessWidget {
  const _EditingBar({required this.text, required this.onCancel});

  final String text;

  /// null — правка уходит на сервер, отменить нельзя.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final styles = context.textStyles;
    return Container(
      color: colors.surfaceNested,
      padding: const EdgeInsets.only(left: 16, right: 4),
      child: Row(
        children: [
          Icon(TablerIcons.pencil, size: 18, color: colors.brand),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  language.translate('loyalty_chat_editing'),
                  style: styles.smallSans.copyWith(
                    color: colors.brand,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  text.replaceAll('\n', ' '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: styles.smallSans.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: language.translate('common_cancel'),
            onPressed: onCancel,
            icon: const Icon(TablerIcons.x, size: 20),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    super.key,
    required this.message,
    required this.thread,
    required this.editing,
    required this.showEdit,
    required this.onEdit,
  });

  final StoreMessage message;
  final StoreThread thread;

  /// Это сообщение сейчас исправляют.
  final bool editing;
  final bool showEdit;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final m = message;
    final mine = m.mine;
    final system = m.side == 'system';
    final fg = mine ? colors.onBrand : colors.textPrimary;
    final file = m.file;
    final apiBase = ApiClient().dio.options.baseUrl;

    Widget content;
    if (m.kind == 'card') {
      final card = m.card;
      final done = card?.doneButton;
      final lang = language.state.languageCode;
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (m.text != null) Text(m.text!, style: TextStyle(color: fg)),
          if (card != null && card.buttons.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              language.translate('loyalty_chat_card_buttons'),
              style: text.smallSans.copyWith(color: fg),
            ),
            Wrap(
              spacing: 4,
              children: [
                for (final b in card.buttons)
                  CarePill(
                    b.label(lang),
                    tone: b.id == card.doneAction
                        ? CareTone.ok
                        : CareTone.muted,
                  ),
              ],
            ),
          ],
          if (done != null)
            Text(
              language.translate(
                'loyalty_chat_card_answered',
                params: {'answer': done.label(lang)},
              ),
              style: text.smallSans.copyWith(color: fg),
            ),
        ],
      );
    } else if (file != null && (m.kind == 'photo' || m.kind == 'file')) {
      final url = file.url == null
          ? null
          : resolveJobFileUrl(file.url!, apiBase);
      if (url == null) {
        content = Text(
          language.translate('loyalty_chat_file_gone'),
          style: TextStyle(color: fg, fontStyle: FontStyle.italic),
        );
      } else if (m.kind == 'photo') {
        content = ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            url,
            height: 180,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) =>
                Text(file.name, style: TextStyle(color: fg)),
          ),
        );
      } else {
        content = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(TablerIcons.file, size: 18, color: fg),
            const SizedBox(width: 6),
            Flexible(
              child: SelectableText(file.name, style: TextStyle(color: fg)),
            ),
          ],
        );
      }
    } else {
      content = SelectableText(m.text ?? '', style: TextStyle(color: fg));
    }

    final bubble = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.8,
      ),
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: mine
            ? colors.brand
            : system
            ? colors.surfaceNested
            : colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: editing
            ? Border.all(color: colors.textPrimary, width: 2)
            : mine
            ? null
            : Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mine && (m.isAuto || m.staffName != null))
            Text(
              m.isAuto ? language.translate('loyalty_chat_auto') : m.staffName!,
              style: text.smallSans.copyWith(
                color: fg.withValues(alpha: 0.8),
                fontWeight: FontWeight.w600,
              ),
            ),
          content,
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (m.editedAt != null) ...[
                Tooltip(
                  message: language.translate(
                    m.editedByName == null
                        ? 'loyalty_chat_edited_at'
                        : 'loyalty_chat_edited_by',
                    params: {
                      'at': careDate(m.editedAt, withTime: true),
                      'name': m.editedByName ?? '',
                    },
                  ),
                  triggerMode: TooltipTriggerMode.tap,
                  showDuration: const Duration(seconds: 4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      language.translate('loyalty_chat_edited'),
                      style: text.smallSans.copyWith(
                        color: fg.withValues(alpha: 0.7),
                        fontSize: 11,
                        decoration: TextDecoration.underline,
                        decorationColor: fg.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                careDate(m.createdAt, withTime: true),
                style: text.smallSans.copyWith(
                  color: fg.withValues(alpha: 0.7),
                  fontSize: 11,
                ),
              ),
              if (mine) ...[
                const SizedBox(width: 4),
                Icon(
                  m.readBy(thread) ? TablerIcons.checks : TablerIcons.check,
                  size: 14,
                  color: fg.withValues(alpha: 0.8),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    return Align(
      alignment: system
          ? Alignment.center
          : mine
          ? Alignment.centerRight
          : Alignment.centerLeft,
      child: showEdit
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Карандаш рядом, а не долгое нажатие: оно выделяет текст.
                IconButton(
                  tooltip: language.translate('loyalty_chat_edit'),
                  onPressed: onEdit,
                  icon: Icon(
                    TablerIcons.pencil,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                ),
                Flexible(child: bubble),
              ],
            )
          : bubble,
    );
  }
}

// ---------------------------------------------------------------- шаблоны ответов

Future<void> showChatTemplatesSheet(
  BuildContext context,
  StoreChatRepository repo,
) {
  final language = context.read<LanguageCubit>();
  final titleCtrl = TextEditingController();
  final textCtrl = TextEditingController();
  return LedgerBottomSheet.show<void>(
    context: context,
    title: language.translate('loyalty_chat_tpl_title'),
    disposables: [titleCtrl, textCtrl],
    builder: (ctx, _) =>
        _TemplatesBody(repo: repo, titleCtrl: titleCtrl, textCtrl: textCtrl),
  );
}

class _TemplatesBody extends StatefulWidget {
  const _TemplatesBody({
    required this.repo,
    required this.titleCtrl,
    required this.textCtrl,
  });

  final StoreChatRepository repo;
  final TextEditingController titleCtrl;
  final TextEditingController textCtrl;

  @override
  State<_TemplatesBody> createState() => _TemplatesBodyState();
}

class _TemplatesBodyState extends State<_TemplatesBody> {
  List<ChatTemplate>? _items;
  String? _error;
  int? _editing;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.repo.templates();
      if (mounted) setState(() => _items = items);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  void _edit(ChatTemplate? t) {
    setState(() => _editing = t?.id ?? 0);
    widget.titleCtrl.text = t?.title ?? '';
    widget.textCtrl.text = t?.text ?? '';
  }

  Future<void> _save() async {
    final title = widget.titleCtrl.text.trim();
    final body = widget.textCtrl.text.trim();
    if (title.isEmpty || body.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_editing == 0) {
        await widget.repo.createTemplate(
          title: title,
          text: body,
          sort: _items?.length,
        );
      } else {
        await widget.repo.updateTemplate(_editing!, title: title, text: body);
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _editing = null;
      });
      careSnack(
        context,
        context.read<LanguageCubit>().translate('loyalty_chat_tpl_saved'),
      );
      await _load();
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.toString();
        });
      }
    }
  }

  Future<void> _delete(ChatTemplate t) async {
    final language = context.read<LanguageCubit>();
    final ok = await showConfirmDialog(
      context,
      title: language.translate('loyalty_chat_tpl_delete'),
      message: t.title,
    );
    if (!ok || !mounted) return;
    try {
      await widget.repo.deleteTemplate(t.id);
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final items = _items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) CareError(error: _error!),
        if (items == null && _error == null)
          const CareLoading(rows: 2)
        else if (items != null) ...[
          Text(
            language.translate(
              'loyalty_chat_tpl_count',
              params: {'n': items.length, 'max': kStoreChatTemplatesMax},
            ),
          ),
          if (items.isEmpty)
            CareEmpty(
              title: language.translate('loyalty_chat_no_templates'),
              hint: language.translate('loyalty_chat_tpl_empty_hint'),
            ),
          for (final t in items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.title),
              subtitle: Text(
                t.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => _edit(t),
              trailing: IconButton(
                tooltip: language.translate('common_delete'),
                icon: const Icon(TablerIcons.trash),
                onPressed: () => _delete(t),
              ),
            ),
          const SizedBox(height: 8),
          if (_editing == null)
            OutlinedButton.icon(
              onPressed: items.length >= kStoreChatTemplatesMax
                  ? null
                  : () => _edit(null),
              icon: const Icon(TablerIcons.plus, size: 18),
              label: Text(language.translate('loyalty_chat_tpl_add')),
            )
          else ...[
            TextField(
              controller: widget.titleCtrl,
              maxLength: 80,
              decoration: InputDecoration(
                labelText: language.translate('loyalty_chat_tpl_name'),
              ),
            ),
            TextField(
              controller: widget.textCtrl,
              minLines: 2,
              maxLines: 6,
              maxLength: kStoreChatTextMax,
              decoration: InputDecoration(
                labelText: language.translate('loyalty_chat_tpl_text'),
              ),
            ),
            Row(
              children: [
                TextButton(
                  onPressed: () => setState(() => _editing = null),
                  child: Text(language.translate('common_cancel')),
                ),
                const Spacer(),
                ElevatedButton(
                  onPressed: _busy ? null : _save,
                  child: Text(language.translate('common_save')),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- настройки чата

Future<void> showChatSettingsSheet(
  BuildContext context,
  StoreChatRepository repo,
) {
  final language = context.read<LanguageCubit>();
  final ctrls = List.generate(6, (_) => TextEditingController());
  return LedgerBottomSheet.show<void>(
    context: context,
    title: language.translate('loyalty_chat_settings'),
    disposables: ctrls,
    builder: (ctx, _) => _SettingsBody(repo: repo, ctrls: ctrls),
  );
}

class _SettingsBody extends StatefulWidget {
  const _SettingsBody({required this.repo, required this.ctrls});

  final StoreChatRepository repo;
  final List<TextEditingController> ctrls;

  @override
  State<_SettingsBody> createState() => _SettingsBodyState();
}

class _SettingsBodyState extends State<_SettingsBody> {
  var _loading = true;
  var _busy = false;
  String? _error;

  TextEditingController get _from => widget.ctrls[0];
  TextEditingController get _to => widget.ctrls[1];
  TextEditingController get _replyTj => widget.ctrls[2];
  TextEditingController get _replyRu => widget.ctrls[3];
  TextEditingController get _signTj => widget.ctrls[4];
  TextEditingController get _signRu => widget.ctrls[5];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await widget.repo.settings();
      if (!mounted) return;
      _from.text = s.hoursFrom;
      _to.text = s.hoursTo;
      _replyTj.text = s.autoReplyTjDefault ? '' : s.autoReplyTj;
      _replyRu.text = s.autoReplyRuDefault ? '' : s.autoReplyRu;
      _signTj.text = s.signatureTj;
      _signRu.text = s.signatureRu;
      setState(() => _loading = false);
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = error.toString();
        });
      }
    }
  }

  Future<void> _save() async {
    final language = context.read<LanguageCubit>();
    if (!validChatHours(_from.text, _to.text)) {
      setState(() => _error = language.translate('loyalty_chat_bad_hours'));
      return;
    }
    if (_signTj.text.trim().isEmpty || _signRu.text.trim().isEmpty) {
      setState(() => _error = language.translate('loyalty_chat_sign_empty'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repo.saveSettings(
        hoursFrom: _from.text,
        hoursTo: _to.text,
        autoReplyTj: _replyTj.text,
        autoReplyRu: _replyRu.text,
        signatureTj: _signTj.text,
        signatureRu: _signRu.text,
      );
      if (!mounted) return;
      careSnack(context, language.translate('loyalty_chat_settings_saved'));
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    if (_loading) return const CareLoading(rows: 2);
    InputDecoration deco(String key, {String? hint}) =>
        InputDecoration(labelText: language.translate(key), helperText: hint);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(language.translate('loyalty_chat_hours')),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _from,
                keyboardType: TextInputType.datetime,
                decoration: deco('loyalty_chat_from'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _to,
                keyboardType: TextInputType.datetime,
                decoration: deco('loyalty_chat_to'),
              ),
            ),
          ],
        ),
        Text(
          language.translate('loyalty_chat_hours_hint'),
          style: context.textStyles.smallSans.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _replyTj,
          minLines: 2,
          maxLines: 4,
          decoration: deco(
            'loyalty_chat_reply_tj',
            hint: language.translate('loyalty_chat_reply_hint'),
          ),
        ),
        TextField(
          controller: _replyRu,
          minLines: 2,
          maxLines: 4,
          decoration: deco('loyalty_chat_reply_ru'),
        ),
        TextField(
          controller: _signTj,
          decoration: deco('loyalty_chat_sign_tj'),
        ),
        TextField(
          controller: _signRu,
          decoration: deco('loyalty_chat_sign_ru'),
        ),
        if (_error != null) CareError(error: _error!),
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: _busy ? null : _save,
          child: Text(language.translate('common_save')),
        ),
      ],
    );
  }
}
