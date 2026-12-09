import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_date_time_format.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/confirm_dialog.dart';
import '../domain/jobs_models.dart';
import '../domain/jobs_repository.dart';
import 'jobs_widgets.dart';

const _imageExtensions = {'jpg', 'jpeg', 'png', 'webp', 'heic', 'gif'};

/// Диалог с соискателем: сообщения, файлы с выжимкой, жалоба и блокировка.
class JobChatScreen extends StatefulWidget {
  const JobChatScreen({super.key, required this.threadId, this.title = ''});

  final int threadId;
  final String title;

  @override
  State<JobChatScreen> createState() => _JobChatScreenState();
}

class _JobChatScreenState extends State<JobChatScreen> {
  final _input = TextEditingController();
  var _loading = true;
  String? _error;
  JobMessagesPage? _page;
  var _sending = false;

  JobsRepository get _repo => context.read<JobsRepository>();

  @override
  void initState() {
    super.initState();
    _load(markRead: true);
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load({bool markRead = false}) async {
    try {
      final page = await _repo.messages(widget.threadId);
      if (!mounted) return;
      setState(() {
        _page = page;
        _loading = false;
        _error = null;
      });
      if (markRead && page.thread.staffUnread > 0) {
        await _repo.readChat(widget.threadId);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _repo.sendMessage(widget.threadId, text);
      if (preset == null) _input.clear();
      await _load();
    } catch (error) {
      if (mounted) jobsToast(context, error.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attach() async {
    final result = await FilePicker.platform.pickFiles(withData: true);
    final file = result?.files.singleOrNull;
    final bytes = file?.bytes;
    if (file == null || bytes == null || !mounted) return;
    final ext = (file.extension ?? '').toLowerCase();
    setState(() => _sending = true);
    try {
      await _repo.sendFile(
        widget.threadId,
        bytes: bytes,
        filename: file.name,
        kind: _imageExtensions.contains(ext) ? 'photo' : 'file',
      );
      await _load();
    } catch (error) {
      if (mounted) jobsToast(context, error.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openFile(JobChatFile file) async {
    final url = file.url;
    if (url == null) {
      jobsToast(context, 'jobs_file_expired');
      return;
    }
    try {
      final bytes = await _repo.downloadFile(url);
      final dir = await getTemporaryDirectory();
      final safe = file.name.replaceAll(RegExp(r'[^\w.\-]'), '_');
      final path = '${dir.path}/job_${file.id}_$safe';
      await File(path).writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
    } catch (error) {
      if (mounted) jobsToast(context, error.toString());
    }
  }

  Future<void> _summary(JobChatFile file) async {
    final language = context.read<LanguageCubit>();
    try {
      final res = await _repo.fileSummary(file.id);
      if (!mounted) return;
      final text =
          res.summary ??
          language.translate('hrcard_summaryNo_${res.reason ?? 'no_text'}');
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(language.translate('hrcard_summary')),
          content: SingleChildScrollView(child: Text(text)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(language.translate('common_close')),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) jobsToast(context, error.toString());
    }
  }

  Future<void> _menu(String action) async {
    final thread = _page?.thread;
    if (thread == null) return;
    final language = context.read<LanguageCubit>();
    if (action == 'complain') {
      final reason = await askJobsText(
        context,
        title: language.translate('jobs_chat_complainTitle'),
        label: language.translate('jobs_chat_complainReason'),
        submit: language.translate('jobs_chat_complainSend'),
      );
      if (reason == null || !mounted) return;
      try {
        await _repo.complainChat(thread.id, reason);
        if (mounted) jobsToast(context, 'jobs_chat_complaintSent');
      } catch (error) {
        if (mounted) jobsToast(context, error.toString());
      }
      return;
    }
    final block = !thread.blocked;
    if (block) {
      final ok = await showConfirmDialog(
        context,
        title: language.translate('jobs_chat_blockTitle'),
        message: language.translate('jobs_chat_blockMsg'),
        confirmLabel: language.translate('jobs_chat_block'),
      );
      if (!ok || !mounted) return;
    }
    try {
      await _repo.blockMember(thread.memberId, blocked: block);
      if (!mounted) return;
      jobsToast(context, block ? 'jobs_chat_blocked' : 'jobs_chat_unblocked');
      await _load();
    } catch (error) {
      if (mounted) jobsToast(context, error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final page = _page;
    final thread = page?.thread;
    String t(String key) => language.translate(key);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(thread?.peerName ?? widget.title),
            if (thread != null)
              Text(
                thread.vacancyTitle,
                style: context.textStyles.captionSans.copyWith(
                  color: colors.textSecondary,
                ),
              ),
          ],
        ),
        actions: [
          if (thread != null)
            PopupMenuButton<String>(
              key: const ValueKey('job-chat-menu'),
              onSelected: _menu,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'complain',
                  child: Text(t('jobs_chat_complain')),
                ),
                PopupMenuItem(
                  value: 'block',
                  child: Text(
                    thread.blocked
                        ? t('jobs_chat_unblock')
                        : t('jobs_chat_block'),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: JobsAsync(
        loading: _loading,
        error: page == null ? _error : null,
        onRetry: _load,
        child: Column(
          children: [
            Expanded(
              child: page == null || page.items.isEmpty
                  ? Center(child: Text(t('jobs_chat_empty')))
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(12),
                      itemCount: page.items.length,
                      itemBuilder: (context, i) {
                        final m = page.items[page.items.length - 1 - i];
                        return _Bubble(
                          message: m,
                          onOpenFile: _openFile,
                          onSummary: _summary,
                        );
                      },
                    ),
            ),
            if (page != null && page.quick.isNotEmpty && !thread!.blocked)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final q in page.quick)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          label: Text(
                            language.translate('jobs_chat_quick_$q') ==
                                    'jobs_chat_quick_$q'
                                ? q
                                : language.translate('jobs_chat_quick_$q'),
                          ),
                          onPressed: _sending
                              ? null
                              : () => _send(
                                  language.translate('jobs_chat_quick_$q') ==
                                          'jobs_chat_quick_$q'
                                      ? q
                                      : language.translate(
                                          'jobs_chat_quick_$q',
                                        ),
                                ),
                        ),
                      ),
                  ],
                ),
              ),
            if (thread != null && thread.blocked)
              Padding(
                padding: const EdgeInsets.all(12),
                child: JobsBanner(
                  t('jobs_chat_blockedBadge'),
                  tone: JobsTone.bad,
                ),
              )
            else
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    border: Border(top: BorderSide(color: colors.border)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: t('jobs_chat_file'),
                        onPressed: _sending ? null : _attach,
                        icon: const Icon(TablerIcons.paperclip),
                      ),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('job-chat-input'),
                          controller: _input,
                          minLines: 1,
                          maxLines: 4,
                          decoration: InputDecoration(
                            hintText: t('jobs_chat_placeholder'),
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('job-chat-send'),
                        tooltip: t('jobs_chat_send'),
                        onPressed: _sending ? null : () => _send(),
                        icon: Icon(TablerIcons.send, color: colors.brand),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.onOpenFile,
    required this.onSummary,
  });

  final JobMessage message;
  final ValueChanged<JobChatFile> onOpenFile;
  final ValueChanged<JobChatFile> onSummary;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final m = message;
    if (m.side == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: Text(
            m.text ?? '',
            textAlign: TextAlign.center,
            style: textStyles.captionSans.copyWith(color: colors.textTooltip),
          ),
        ),
      );
    }
    final file = m.file;
    return Align(
      alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        constraints: const BoxConstraints(maxWidth: 300),
        decoration: BoxDecoration(
          color: m.mine ? colors.brand.withValues(alpha: 0.1) : colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (file != null) ...[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    file.kind == 'photo'
                        ? TablerIcons.photo
                        : file.kind == 'voice'
                        ? TablerIcons.microphone
                        : TablerIcons.file,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      file.name,
                      style: textStyles.captionSans.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                children: [
                  TextButton(
                    onPressed: () => onOpenFile(file),
                    child: Text(language.translate('jobs_file_download')),
                  ),
                  if (file.kind == 'file')
                    TextButton(
                      key: ValueKey('job-file-summary-${file.id}'),
                      onPressed: () => onSummary(file),
                      child: Text(language.translate('hrcard_summary')),
                    ),
                ],
              ),
            ] else if (m.kind == 'file' || m.kind == 'photo')
              Text(
                language.translate('jobs_chat_fileGone'),
                style: textStyles.captionSans.copyWith(
                  color: colors.textTooltip,
                ),
              ),
            if (m.text != null) Text(m.text!, style: textStyles.bodySans),
            const SizedBox(height: 2),
            Text(
              formatLocalizedDateTime(
                context,
                m.createdAt,
                style: LocalizedDateTimeStyle.dayMonthTime,
              ),
              style: textStyles.smallMono.copyWith(
                color: colors.textTooltip,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
