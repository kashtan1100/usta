import 'package:flutter/material.dart';

import '../../data/paged.dart';
import '../../data/staff/staff_bookings.dart';
import '../../l10n/formats.dart';
import '../../l10n/staff_labels.dart';
import '../../l10n/translations.dart';
import '../../models/staff/staff_booking.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/paged_view.dart';
import 'staff_gate.dart';

/// Первая страница, которую открыли с причиной [reason].
typedef PairMessages = ({String reason, ListPage<PairMessage> first});

/// Переписка клиента и мастера, сначала новые. Только читать: писать в неё
/// сотрудник не может.
class PairMessagesScreen extends StatefulWidget {
  const PairMessagesScreen(this.booking, this.messages, {super.key});

  final StaffBooking booking;
  final PairMessages messages;

  @override
  State<PairMessagesScreen> createState() => _PairMessagesScreenState();
}

class _PairMessagesScreenState extends State<PairMessagesScreen> {
  late final _list = PagedList<PairMessage>(
    (before) async => before == null
        ? widget.messages.first
        : await openPairMessages(
            widget.booking.id,
            before,
            reason: widget.messages.reason,
          ),
  );

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return StaffGate(
      child: AppPage(
        title: t('staff.private.messages'),
        gap: AppSpacing.lg,
        children: [
          Text(t('staff.private.newFirst'), style: context.text.caption),
          PagedView<PairMessage>(
            list: _list,
            minItemWidth: AppWidth.form,
            itemBuilder: _message,
            empty: AppEmpty(
              icon: AppIcons.chat,
              title: t('chat.empty'),
              hint: '',
            ),
          ),
        ],
      ),
    );
  }

  Widget _message(PairMessage message) {
    final t = context.t;
    final booking = widget.booking;
    final person = message.byMaster ? booking.master : booking.client;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xxs,
        children: [
          Text(
            [
              t(message.byMaster ? 'booking.master' : 'booking.client'),
              t.personName(person),
              t.staffTime(message.at),
            ].join(', '),
            style: context.text.small,
          ),
          if (message.photo case final photo?)
            SizedBox(
              width: 200,
              child: AppImage(photo, height: 150, radius: AppRadius.control),
            ),
          if (message.isCall)
            Text(
              message.callSeconds == 0
                  ? t('chat.callMissed')
                  : t('chat.callLog', {
                      'duration': t.clock(
                        Duration(seconds: message.callSeconds),
                      ),
                    }),
              style: context.text.body,
            )
          else if (message.text.isNotEmpty)
            Text(message.text, style: context.text.body),
        ],
      ),
    );
  }
}
