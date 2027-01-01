import '../models/schedule.dart';
import '../models/support.dart';
import '../ui_kit/ui_kit.dart';
import 'formats.dart';
import 'translations.dart';

/// Обращение в поддержку словами.
extension SupportLabels on Translations {
  String ticketState(TicketInfo info) =>
      this('support.state.${info.state.name}');

  /// Запись в одну строку: «Течёт кран, 5 января».
  String bookingLine(String task, DateTime startsAt) => [
    task,
    date(toTashkent(startsAt), now: toTashkent(DateTime.now())),
  ].join(', ');
}

extension TicketTone on TicketInfo {
  AppStatusTone get tone => switch (state) {
    TicketState.support => AppStatusTone.good,
    // Медовый: ход за самим человеком.
    TicketState.user => AppStatusTone.waiting,
    TicketState.closed => AppStatusTone.neutral,
  };
}
