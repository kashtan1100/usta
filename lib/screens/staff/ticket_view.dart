import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/photos.dart';
import '../../data/staff/staff.dart';
import '../../data/staff/staff_support.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/staff_labels.dart';
import '../../l10n/support_labels.dart';
import '../../l10n/translations.dart';
import '../../models/chat.dart';
import '../../models/staff/staff_role.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/conversation_view.dart';
import '../../widgets/device_photo.dart';
import '../../widgets/master_avatar.dart';
import 'booking_view.dart';
import 'person_view.dart';
import 'staff_gate.dart';
import 'staff_layout.dart';
import 'staff_rows.dart';

/// Обращение отдельным экраном. Шапка у переписки своя.
class StaffTicketScreen extends StatelessWidget {
  const StaffTicketScreen(this.id, {super.key});

  final int id;

  @override
  Widget build(BuildContext context) => StaffGate(
    child: AnnotatedRegion(
      value: AppSystemBars.of(context),
      child: Scaffold(body: TicketView(id, hasBack: true)),
    ),
  );
}

/// Переписка с человеком и всё, что нужно для ответа. На широком месте
/// сведения справа, иначе по кнопке в шапке.
class TicketView extends StatelessWidget {
  const TicketView(this.id, {super.key, this.hasBack = false});

  final int id;

  /// Открыта отдельным экраном.
  final bool hasBack;

  @override
  Widget build(BuildContext context) => StaffLoader<StaffTicket>(
    load: () => staffSupport.open(id),
    builder: (context, ticket) =>
        _Ticket(ticket, key: ValueKey(ticket), hasBack: hasBack),
  );
}

class _Ticket extends StatefulWidget {
  const _Ticket(this.ticket, {super.key, required this.hasBack});

  final StaffTicket ticket;
  final bool hasBack;

  @override
  State<_Ticket> createState() => _TicketState();
}

class _TicketState extends State<_Ticket> {
  bool _isBusy = false;

  /// Уже этого сведения справа не помещаются.
  static const _withDetails = 960.0;

  StaffTicket get _ticket => widget.ticket;

  /// Взять, передать или закрыть. Отказ показываем словами: обращение могли
  /// взять раньше, или человек успел написать ещё.
  Future<void> _change(Future<void> Function() change) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await change();
    } on ApiException catch (error) {
      if (mounted) showAppMessage(context, context.t.error(error));
      try {
        await staffSupport.open(_ticket.info.id);
      } on ApiException {
        // Прежнее остаётся на экране.
      }
    }
    if (mounted) setState(() => _isBusy = false);
  }

  Future<void> _transfer() => showAppSheet<void>(
    context,
    title: context.t('staff.ticket.transfer'),
    builder: (_) => _TransferForm(_ticket),
  );

  Future<bool> _sendPhoto(StaffTicket ticket) async {
    final bytes = await chooseDevicePhoto(context);
    if (bytes == null) return false;
    staffSupport.sendPhoto(ticket, bytes);
    return true;
  }

  static ImageProvider _photoOf(Message message, {bool isLarge = false}) {
    // Только что выбранное показываем сразу, не дожидаясь сервера.
    if (message.bytes case final bytes?) {
      return isLarge ? MemoryImage(bytes) : smallPhoto(bytes);
    }
    return supportImage(message.photo!, isLarge: isLarge);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final isWide = constraints.maxWidth >= _withDetails;
      final conversation = ConversationView<StaffTicket>(
        store: staffSupport,
        find: () => _ticket,
        maxLength: 4000,
        header: (ticket) => _header(ticket, isWide: isWide),
        empty: () => const SizedBox.shrink(),
        hint: (ticket) => context.t(
          ticket.isNote
              ? 'staff.ticket.notePlaceholder'
              : 'staff.ticket.answerPlaceholder',
        ),
        bar: _bar,
        note: _mode,
        photoOf: _photoOf,
        onSend: (ticket) async {
          staffSupport.sendDraft(ticket);
          return true;
        },
        onPhoto: _sendPhoto,
      );
      if (!isWide) return conversation;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: conversation),
          SizedBox(
            width: 340,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.page),
              child: _details(),
            ),
          ),
        ],
      );
    },
  );

  Widget _header(StaffTicket ticket, {required bool isWide}) {
    final t = context.t;
    final info = ticket.info;
    final name = t.nameOr(info.userName, info.userId);
    return ConversationHeader(
      leading: widget.hasBack ? const AppBackButton() : null,
      picture: MasterAvatar.person(
        id: info.userId,
        name: name,
        avatar: null,
        size: 44,
      ),
      title: name,
      subtitle: [t(info.topic.labelKey), t.staffTicketState(info)].join('. '),
      action: isWide
          ? null
          : AppIconButton(
              icon: AppIcons.more,
              label: t('staff.ticket.about'),
              kind: AppIconButtonKind.muted,
              onPressed: () => showAppSheet<void>(
                context,
                title: t('staff.ticket.about'),
                builder: (sheet) =>
                    _details(onLeave: () => Navigator.of(sheet).pop()),
              ),
            ),
    );
  }

  /// Вместо поля ввода, пока отвечать нельзя: не взяли, взял другой, закрыто.
  Widget? _bar(StaffTicket ticket) {
    final t = context.t;
    final info = ticket.info;
    if (ticket.isNote || ticket.isMine && !info.isClosed) return null;
    final assignee = info.assignee;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        if (info.isClosed)
          Text(t('staff.ticket.closedHint'), style: context.text.caption)
        else if (assignee != null)
          Text(
            t('staff.ticket.takenBy', {'name': assignee.name}),
            style: context.text.caption,
          )
        else
          AppButton(
            label: t('staff.ticket.take'),
            loading: _isBusy,
            onPressed: () => _change(() => staffSupport.take(ticket)),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: AppLinkButton(
            label: t('staff.ticket.writeNote'),
            onTap: () => staffSupport.setNote(ticket, isNote: true),
          ),
        ),
      ],
    );
  }

  /// Кому пишем. Заметка медовая, и над полем сказано, что человек её
  /// не увидит.
  Widget _mode(StaffTicket ticket) {
    final t = context.t;
    final canAnswer = ticket.isMine && !ticket.info.isClosed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        if (canAnswer)
          AppSegmented(
            labels: [t('staff.ticket.toUser'), t('staff.ticket.toStaff')],
            selected: ticket.isNote ? 1 : 0,
            onChanged: (index) =>
                staffSupport.setNote(ticket, isNote: index == 1),
          ),
        if (ticket.isNote) AppNotice(title: t('staff.ticket.noteHint')),
        if (!canAnswer)
          Align(
            alignment: Alignment.centerLeft,
            child: AppLinkButton(
              label: t('common.cancel'),
              onTap: () => staffSupport.setNote(ticket, isNote: false),
            ),
          ),
      ],
    );
  }

  /// Человек, заказ, что сделать с обращением и его история.
  /// [onLeave]: сначала закрыть панель снизу, в которой сведения открыты.
  /// Иначе ответ на действие останется под ней.
  Widget _details({VoidCallback? onLeave}) => ListenableBuilder(
    listenable: staffSupport,
    builder: (context, _) {
      final t = context.t;
      final info = _ticket.info;
      final details = _ticket.details;
      final booking = info.booking;
      final canManage = !info.isClosed && (_ticket.isMine || staff.isAdmin);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          AppLinkCard(
            icon: AppIcons.profile,
            title: t.nameOr(info.userName, info.userId),
            hint: t(info.byMaster ? 'booking.master' : 'booking.client'),
            onTap: () => openScreen(context, StaffPersonScreen(info.userId)),
          ),
          if (booking != null)
            AppLinkCard(
              icon: AppIcons.calendar,
              title: t('staff.bookingTitle', {'id': '${booking.id}'}),
              hint: [
                t.bookingLine(booking.task, booking.startsAt),
                t.bookingState(booking.status),
                if (details?.hasDispute ?? false) t('staff.decision.noShow'),
                if (details?.hasProblem ?? false) t('staff.decision.work'),
              ].join(', '),
              selected:
                  (details?.hasDispute ?? false) ||
                  (details?.hasProblem ?? false),
              onTap: () => openScreen(context, StaffBookingScreen(booking.id)),
            ),
          if (canManage)
            AppButton(
              label: t('staff.ticket.transfer'),
              kind: AppButtonKind.secondary,
              onPressed: () {
                onLeave?.call();
                _transfer();
              },
            ),
          if (_ticket.isMine && !info.isClosed)
            AppButton(
              label: t('staff.ticket.close'),
              kind: AppButtonKind.secondary,
              loading: _isBusy,
              onPressed: () {
                onLeave?.call();
                _change(() => staffSupport.close(_ticket));
              },
            ),
          if (details != null && details.others.isNotEmpty)
            StaffCard(
              title: t('staff.ticket.others'),
              children: [
                for (final other in details.others)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppLinkButton(
                      label: [
                        t(other.topic.labelKey),
                        t.staffDay(other.createdAt),
                      ].join(', '),
                      onTap: () =>
                          openScreen(context, StaffTicketScreen(other.id)),
                    ),
                  ),
              ],
            ),
          if (details != null)
            StaffCard(
              title: t('staff.history'),
              children: [
                Text(
                  t('staff.ticket.createdAt', {
                    'time': t.staffTime(info.createdAt),
                  }),
                  style: context.text.caption,
                ),
                for (final event in details.events)
                  Text(t.ticketEvent(event), style: context.text.caption),
              ],
            ),
        ],
      );
    },
  );
}

/// Передать другому сотруднику или вернуть в очередь.
class _TransferForm extends StatefulWidget {
  const _TransferForm(this.ticket);

  final StaffTicket ticket;

  @override
  State<_TransferForm> createState() => _TransferFormState();
}

class _TransferFormState extends State<_TransferForm> {
  final _note = TextEditingController();
  List<StaffMember>? _agents;

  /// null: ещё не выбрали, 0: в общую очередь.
  int? _to;
  String? _error;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final t = context.t;
    setState(() => _error = null);
    List<StaffMember>? agents;
    String? error;
    try {
      agents = await staffSupport.agents();
    } on ApiException catch (failure) {
      error = t.error(failure);
    }
    if (!mounted) return;
    setState(() {
      _agents = agents;
      _error = error;
    });
  }

  Future<void> _send() async {
    final to = _to;
    final t = context.t;
    if (to == null) {
      setState(() => _error = t('staff.chooseError'));
      return;
    }
    final navigator = Navigator.of(context);
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await staffSupport.transfer(
        widget.ticket,
        to == 0 ? null : to,
        note: _note.text.trim(),
      );
      if (mounted) navigator.pop();
    } on ApiException catch (failure) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = t.error(failure);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final agents = _agents;
    final error = _error;
    final assignee = widget.ticket.info.assignee?.id;
    Widget option(int id, String title, String subtitle) => AppOptionRow(
      title: title,
      subtitle: subtitle,
      selected: id == _to,
      inCard: false,
      onTap: () => setState(() {
        _to = id;
        _error = null;
      }),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        if (agents == null && error == null)
          AppLoading(label: t('common.loading')),
        if (agents != null) ...[
          if (assignee != null)
            option(0, t('staff.ticket.toQueue'), t('staff.ticket.toQueueHint')),
          for (final agent in agents)
            if (agent.id != assignee)
              option(
                agent.id,
                agent.name,
                [
                  t(agent.role.labelKey),
                  t('staff.ticket.openCount', {'count': agent.openTickets}),
                ].join(', '),
              ),
          AppTextField(
            label: t('staff.ticket.transferNote'),
            hint: t('staff.ticket.transferNoteHint'),
            controller: _note,
            maxLines: 2,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
          ),
        ],
        if (error != null) AppErrorText(error),
        AppButton(
          label: t(agents == null ? 'common.retry' : 'staff.ticket.transfer'),
          loading: _sending,
          onPressed: agents == null ? _load : _send,
        ),
      ],
    );
  }
}
