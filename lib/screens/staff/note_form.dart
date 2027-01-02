import 'package:flutter/material.dart';

import '../../data/staff/staff_people.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';
import 'reason_form.dart';

/// Заметка о человеке или заказе. Видят её только сотрудники, в журнале.
Future<void> showNoteForm(
  BuildContext context, {
  required bool isBooking,
  required int id,
}) {
  final t = context.t;
  return showAppFormSheet(
    context,
    title: t('staff.addNote'),
    builder: (_) => ReasonForm(
      about: t('staff.noteAbout'),
      reasonLabel: t('staff.noteLabel'),
      reasonHint: '',
      button: t('common.save'),
      send: (text) async {
        await addStaffNote(isBooking: isBooking, id: id, text: text);
        return t('staff.done');
      },
    ),
  );
}
