import 'package:flutter/material.dart';

import '../../data/places.dart';
import '../../data/session.dart';
import '../../l10n/translations.dart';
import '../../models/place.dart';
import '../../ui_kit/ui_kit.dart';
import 'place_screen.dart';

/// Даёт выбрать место: из своих, а если их ещё нет, сразу добавить первое.
/// null: ничего не выбрали. [address]: что человек уже успел написать.
Future<Place?> openPlaces(BuildContext context, {String address = ''}) =>
    Navigator.of(context).push(
      MaterialPageRoute<Place>(
        builder: (_) => places.list.isEmpty
            ? PlaceScreen(address: address)
            : const PlacesScreen(),
      ),
    );

/// «Мои места». Нажатие выбирает место и закрывает экран с ним.
/// Макета нет.
class PlacesScreen extends StatelessWidget {
  const PlacesScreen({super.key});

  Future<void> _add(BuildContext context) async {
    final navigator = Navigator.of(context);
    final added = await navigator.push(
      MaterialPageRoute<Place>(builder: (_) => const PlaceScreen()),
    );
    // Новое место уже выбрано, возвращаться в список незачем.
    if (added != null && context.mounted) navigator.pop(added);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([places, session]),
    builder: (context, _) {
      final t = context.t;
      return AppPage(
        title: t('place.title'),
        gap: AppSpacing.lg,
        bottom: AppButton(
          label: t('place.add'),
          icon: AppIcons.plus,
          onPressed: () => _add(context),
        ),
        children: [
          Text(
            t(session.isSignedIn ? 'place.hint' : 'place.guestHint'),
            style: context.text.caption,
          ),
          for (final place in places.list) _row(context, place),
        ],
      );
    },
  );

  Widget _row(BuildContext context, Place place) {
    final t = context.t;
    final isCurrent = place == places.current;
    return Semantics(
      selected: isCurrent,
      child: AppCard(
        selected: isCurrent,
        onTap: () {
          places.choose(place);
          Navigator.of(context).pop(place);
        },
        child: AppListRow(
          leading: AppIcon(
            isCurrent ? AppIcons.check : AppIcons.pin,
            color: context.colors.onPrimarySoft,
          ),
          title: place.label,
          subtitle: [
            if (place.title.isNotEmpty) place.address,
            if (place.details.isNotEmpty) place.details,
            if (place.point == null) t('place.noPointHint'),
          ].join(', '),
          trailing: AppIconButton(
            icon: AppIcons.edit,
            kind: AppIconButtonKind.muted,
            label: t('place.editNamed', {'name': place.label}),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PlaceScreen(place: place),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
