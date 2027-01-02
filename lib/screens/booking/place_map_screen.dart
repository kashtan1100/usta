import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../data/bookings.dart';
import '../../data/location.dart';
import '../../data/session.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/trip.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/live_bookings.dart';
import 'booking_map.dart';
import 'booking_place.dart';
import 'place_facts.dart';

/// Куда ехать, на весь экран: место клиента, сам мастер, его зона и другие
/// записи этого дня. Макета нет.
///
/// До ответа место примерное, точного сервер не присылает. Мастер отмечен
/// там, где в анкете, а по кнопке там, где он сейчас: это место никуда
/// не отправляется.
class PlaceMapScreen extends StatefulWidget {
  const PlaceMapScreen(this.booking, {super.key});

  /// Какой она была, когда открывали.
  final Booking booking;

  @override
  State<PlaceMapScreen> createState() => _PlaceMapScreenState();
}

class _PlaceMapScreenState extends State<PlaceMapScreen> {
  final _map = MapController();
  late Booking _booking = widget.booking;
  FoundLocation? _here;
  bool _locating = false;
  bool _failed = false;

  /// Метров. Ошибка больше уже меняет расстояние, о ней говорим.
  static const _exact = 500.0;

  /// Справа от карты, на широком экране.
  static const _panelWidth = 360.0;

  /// Сверху кнопка «Назад», справа масштаб.
  static const _fitPadding = EdgeInsets.fromLTRB(48, 84, 84, 48);

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _failed = false;
    });
    FoundLocation? found;
    try {
      found = await findLocation();
    } on LocationException {
      found = null;
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      _failed = found == null;
      _here = found ?? _here;
    });
    if (found == null || _booking.place == null) return;
    _map.fitCamera(
      CameraFit.coordinates(
        coordinates: BookingMap.bounds(_booking, found.point, const []),
        padding: _fitPadding,
        maxZoom: 15,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LiveBookings(
    child: ListenableBuilder(
      listenable: Listenable.merge([bookings, session]),
      builder: (context, _) {
        _booking = bookings.byId(_booking.id) ?? _booking;
        final visits = dayVisits(_booking, bookings.list ?? const []);
        final map = Stack(
          children: [
            Positioned.fill(
              child: BookingMap(
                _booking,
                me: _here?.point ?? session.ownMaster?.point,
                visits: visits,
                controller: _map,
                fitPadding: _fitPadding,
              ),
            ),
            Positioned(
              left: AppSpacing.page,
              top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
              child: const SafeArea(
                top: false,
                right: false,
                bottom: false,
                child: AppBackButton(),
              ),
            ),
          ],
        );
        final panel = _panel(visits);
        return AnnotatedRegion(
          value: AppSystemBars.of(context),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // И телефон на боку: снизу панель закрыла бы всю карту.
              // А планшету стоймя сбоку тесно.
              final isWide =
                  constraints.maxWidth >= _panelWidth * 2 &&
                  constraints.maxWidth > constraints.maxHeight;
              return isWide
                  ? Scaffold(
                      body: Row(
                        children: [
                          Expanded(child: map),
                          Material(
                            color: context.colors.surface,
                            child: SafeArea(
                              left: false,
                              child: SizedBox(
                                width: _panelWidth,
                                height: double.infinity,
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.all(AppSpacing.xxl),
                                  child: panel,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Scaffold(
                      body: map,
                      bottomNavigationBar: AppBottomBar(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: constraints.maxHeight * 0.5,
                          ),
                          child: SingleChildScrollView(child: panel),
                        ),
                      ),
                    );
            },
          ),
        );
      },
    ),
  );

  Widget _panel(List<DayVisit> visits) {
    final t = context.t;
    final here = _here;
    final isOpen = _booking.status.isActive;
    final problem = _failed
        ? t('trip.locateFailed')
        : here != null && here.accuracy > _exact
        ? t('trip.rough', {'distance': t.accuracy(here.accuracy)})
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.lg,
      children: [
        Text(
          _booking.isMoving ? t('trip.title') : t.bookingWhen(_booking),
          style: context.text.section,
        ),
        if (!isOpen)
          Text(t('trip.closed'), style: context.text.body)
        else ...[
          PlaceFacts(
            _booking,
            trip: tripTo(_booking, here?.point ?? session.ownMaster?.point),
            isNow: here != null,
            visits: visits,
          ),
          if (problem != null) AppErrorText(problem),
          if (RouteButton.isNeeded(_booking))
            RouteButton(_booking, kind: AppButtonKind.primary),
          AppButton(
            label: t('map.locate'),
            icon: AppIcons.locate,
            kind: AppButtonKind.secondary,
            loading: _locating,
            onPressed: _locate,
          ),
        ],
      ],
    );
  }
}
