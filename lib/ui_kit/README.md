# UI kit Usta

Здесь стили и готовые компоненты. Экраны собираются из них, поэтому везде выглядят одинаково.

Посмотреть всё вживую:

```
flutter run -d chrome -t lib/gallery.dart
```

## Правила

1. В экранах один импорт кита: `import '../../ui_kit/ui_kit.dart';`
2. Цвета только `context.colors`, стили текста `context.text`, отступы из `AppSpacing`. Подробнее в разделе «Цвета и темы».
3. Тексты интерфейса только по ключу: `context.t('master.call')`. Ключи в `design/locales/ru.json`.
4. Главная кнопка (`primary`) на экране одна, остальные `secondary`.
5. Нажимаемое не меньше 44 в высоту. Ширину кнопкам и чипам не задавать: перевод может быть длиннее.
6. Нужно что-то похожее на готовый компонент: сначала добавить ему параметр, а не делать копию.
7. Текст не мельче 13: на обычном мониторе мелкая кириллица размывается.

## Что взять

| Нужно | Компонент |
|---|---|
| Экран с «Назад», заголовком и кнопкой внизу | `AppPage` |
| Раздел главного меню: крупный заголовок, без «Назад» | `AppTabPage` |
| Только шапка: «Назад» и заголовок, содержимое прокручивается само | `AppPageHeader`, без отступов `AppTitleRow` |
| Раздел с заголовком и ссылкой справа | `AppSection` |
| Кнопка: главная, вторая, опасная, на цветном фоне, ожидание | `AppButton` |
| Кнопка с одной иконкой, «Назад» | `AppIconButton`, `AppBackButton` |
| Действие словом: «Повторить», «Удалить» | `AppLinkButton` |
| Сообщение внизу: «Сохранено» | `showAppMessage` |
| Вопрос перед удалением или выходом | `showAppConfirm` |
| Короткая форма или выбор в панели снизу | `showAppSheet` |
| Форма в панели снизу, после отправки показать сообщение | `showAppFormSheet` |
| Панель внизу | `AppBottomBar` |
| Выбор из списка чипами, одного или нескольких | `AppChoiceChips` |
| Один чип, чипы в одну строку | `AppChip`, `AppChipRow` |
| Включённый фильтр с крестиком | `AppFilterChip` |
| Вкладки | `AppSegmented` |
| Поле, под которым открываются варианты | `AppSelectField` |
| Поле ввода, сумма, поиск | `AppTextField`, `AppAmountField`, `AppSearchField` |
| Чипы, фото или звёзды в форме: подпись и ошибка | `AppField`, `AppErrorText` |
| Прокрутить форму к полю с ошибкой | `scrollToField` |
| Номер телефона с +998, код из СМС | `AppPhoneField`, `AppCodeField` |
| Поле сообщения в чате | `AppMessageField` |
| Поле поиска, которое открывает экран поиска | `AppSearchButton` |
| Да или нет | `AppSwitchRow` |
| Число ползунком, с кнопками «меньше» и «больше» | `AppSliderRow` |
| От и до ползунком с двумя ручками | `AppRangeSlider` |
| Крупный выбор (роль, язык) | `AppOptionCard` |
| Один из нескольких в столбик, занятый красным | `AppOptionRow`. Время из записи: `TimeOptionRow` |
| Карточка | `AppCard` |
| Карточка с заголовком и меткой состояния | `AppTitledCard`, одна строка заголовка `AppCardTitle` |
| Ссылка на другой экран: иконка, название, сколько там ждёт, стрелка | `AppLinkCard`, одна стрелка `AppNextArrow` |
| Плитка с иконкой и подписью | `AppIconTile` |
| Пункт главного меню с числом | `AppMenuItem` |
| Кнопка на экране звонка | `AppCallButton` |
| Строка с аватаром | `AppListRow`, `AppAvatar`: фото, готовая картинка или буква. Человек из данных: `MasterAvatar` |
| Пусто: чатов нет | `AppEmpty`. Ждём сервер или нет связи: `NotLoaded` в `lib/widgets` |
| Ждём ответа, показать пока нечего | `AppLoading` |
| Рейтинг, звёзды, поставить оценку | `AppRating`, `AppStars`, `AppStarsInput` |
| Сколько каких оценок, с выбором | `AppRatingBars` |
| Показатель «48 работ» | `AppStat` |
| Число в кружке, метка «До» и «После» | `AppCountBadge`, `AppPhotoLabel` |
| Состояние: «Ждёт ответа», «Подтверждена» | `AppStatusLabel` |
| Строка счёта: «Работа 400 000 сум», итог | `AppAmountRow` |
| Предупреждение, которое нельзя пропустить | `AppNotice` |
| Выбор дня, одного или нескольких | `AppCalendar`, занятые дни красные: `isBusy` |
| Занятое окно | `AppChip(busy: true)`, само пишет «Занято» |
| Карта: выбрать точку, показать место | `AppMap`, источник карты в `AppMapTiles` |
| Зона на карте: показать, изменить, объяснить цвета | `AppMap(zone: AppMapZone(...))`, бледная для справки `zone.asBackground`, `AppZoneMap`, `AppZoneMark` |
| Картинка, картинка-кнопка, добавить фото | `AppImage`, `AppImageButton`, `AppPhotoButton` |
| Настоящее фото с сервера или с устройства | `AppPhoto` |
| Подвинуть и обрезать фото под квадрат | `AppPhotoCrop`, выбранное место в `AppCrop` |
| Несколько фото, которые листают | `AppGallery` |
| Шаги анкеты | `AppSteps` |
| Сетка, колонки по ширине экрана | `AppGrid` |
| Страница с фото вверху | `AppCoverScroll` |
| Открыть экран и получить ответ | `openScreen(context, экран)` |
| Содержимое по центру на большом экране | `AppContent` |
| Телефон, планшет или компьютер | `AppLayout.of(context)` |
| Иконка | `AppIcon(AppIcons.phone)` |
| Значки строки состояния телефона | `AppSystemBars` |

## Цвета и темы

Тем две: светлая и тёмная. Экран не знает, какая включена, он берёт цвет по смыслу:

```dart
Container(
  color: context.colors.surface,
  child: Text(name, style: context.text.title),
)
```

При смене темы всё перерисуется само. Поэтому:

- Не писать `AppColors.light` в экранах, не проверять, тёмная ли тема, и не хранить цвет в поле класса.
- `const` у виджета с цветом из `context` не поставить, это нормально.
- Цвет брать по тому, что он значит, а не по тому, как выглядит в светлой теме. На каждой заливке свой цвет текста:

| Заливка | Текст и значки на ней | Где |
|---|---|---|
| `background`, `surface` | `ink`, `textSecondary`, `primary`, `danger` | фон экрана, карточка |
| `primary` | `onPrimary` | главная кнопка |
| `primarySoft` | `onPrimarySoft` | вторая кнопка, мягкая метка |
| `accent` | `onAccent` | «Добавить», метка «Новая» |
| `brand`, `brandDark`, `brandButton` | `onBrand`, `onBrandSoft` | шапка главной, звонок, своё сообщение |
| `inverse` | `onInverse` | выбранный чип и день, сообщение внизу |
| `dangerFill` | `onDanger` | опасная кнопка |
| `busy` | `onBusy` | занятый день и занятое окно |
| `zone` | `onZone` | куда мастер ездит, только на карте |
| `photoLabel` | `onPhotoLabel` | метка поверх фото, в обеих темах одна |

`surface` это карточка, а не «белый»: в тёмной теме он тёмный. Для светлого текста на заливке есть цвета `on…`.

Рисунки работ и логотип не перекрашиваются. Плитки OpenStreetMap затемняет сам `AppMap`, карту Яндекса по его условиям менять нельзя.

**Строка состояния.** `AppPage` ставит значки под тему сам. Экран без `AppPage` обернуть в `AnnotatedRegion` со значением `AppSystemBars.of(context)`, для цветной шапки взять `header`, для фото вверху `photo`.

**Проверка.** Новый экран посмотреть в обеих темах. `test/screens_test.dart` открывает экраны в обеих, `test/theme_test.dart` проверяет контраст палитры: 4,5:1 для текста, 3:1 для крупного текста и значков.

Выбор темы хранит `lib/data/appearance.dart`, раздел «Оформление» лежит в `lib/widgets/theme_chooser.dart`.

## Телефон, планшет, компьютер

Экран должен хорошо выглядеть при любой ширине.

- `AppPage` уже всё делает сам: на компьютере содержимое стоит по центру.
- Если экран без `AppPage`, оборачивать содержимое в `AppContent`.
- Списки карточек класть в `AppGrid`: на телефоне одна колонка, на компьютере несколько.
- Если на компьютере нужна другая раскладка: `if (AppLayout.of(context).isDesktop)`. Пример в `screens/master/master_screen.dart`.
- Ширину числом не задавать.

Проверка: в Chrome потянуть край окна. Новый экран добавить в `test/screens_test.dart`, он открывает экраны на размерах от маленького телефона до большого монитора.

## Новый экран

Упрощённый экран отзыва (настоящий в `lib/screens/review/review_screen.dart`):

```dart
import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  int _stars = 0;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t('review.title'),
      bottom: AppButton(
        label: t('review.submit'),
        // Пока нет оценки, кнопка неактивна.
        onPressed: _stars == 0 ? null : () => Navigator.of(context).pop(),
      ),
      children: [
        AppSection(
          title: t('review.question'),
          child: Center(
            child: AppStarsInput(
              value: _stars,
              onChanged: (value) => setState(() => _stars = value),
            ),
          ),
        ),
        AppTextField(label: t('field.comment'), maxLines: 3),
      ],
    );
  }
}
```

Открыть его:

```dart
openScreen(context, const ReviewScreen());

// Экран может вернуть ответ. null: нажали «Назад».
final place = await openScreen<Place>(context, const PlaceScreen());
```

## Добавить своё

**Иконка.** Положить `имя.svg` (24×24) в `assets/icons`, добавить `имя` в `AppIcons` в `components/app_icon.dart`.

**Цвет.** Добавить в `foundation/app_colors.dart` в обе палитры, `light` и `dark`, с комментарием, где он нужен, и в проверку контраста в `test/theme_test.dart`. Поменять цвет во всём приложении можно там же, одной строкой. Фон приложения записан ещё в заставках: `android/app/src/main/res/values*/colors.xml`, `ios/Runner/Assets.xcassets/Background.colorset`, `web/index.html`.

**Стиль текста.** Добавить в `foundation/app_text.dart` с комментарием, где он нужен.

**Шрифт.** Сейчас Inter (в макетах был Onest). Чтобы сменить: положить файл в `assets/fonts`, поправить `fonts` в `pubspec.yaml` и `AppText.family` в `foundation/app_text.dart`. Проверить, что в шрифте есть ў, қ, ғ, ҳ.

**Компонент.**
1. Создать файл в `components/`, название начинать с `App`.
2. Добавить `export` в `ui_kit.dart`.
3. Показать его в `gallery/gallery_screen.dart`.

Кит не знает про мастеров и заказы, он получает готовые строки. Виджет, которому нужна модель (например `MasterAvatar`), кладут в `lib/widgets`, а если он нужен одному экрану, то рядом с этим экраном.

После изменений запустить `flutter analyze` и `flutter test`.
