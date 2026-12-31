# Usta

Каталог мастеров (сантехники, электрики, отделка). Вместо товаров у каждого мастера коллекции его реальных работ. Flutter: Android, iPhone, браузер, Windows. Сервер на Dart и PostgreSQL, пока только на компьютере разработчика: папка `server`.

С пользователем говорить по-русски.

## Дизайн

- Макеты в `design/html`, правила в `design/README.md`. Перед новым экраном открыть его HTML и сверяться с ним.
- Макеты нарисованы под ширину 390. Для планшета и компьютера раскладку делаем сами в том же стиле.
- Шрифт приложения Inter, хотя в макетах Onest. Так решил пользователь, не менять.
- Папку `design` не менять. Исключение: новые ключи в `design/locales/ru.json`.

## Правила

- Цвета, шрифт и отступы только из UI kit: `context.colors`, `context.text`, `AppSpacing`, `AppRadius`. В экраны не вписывать.
- Тем две, светлая и тёмная. `AppColors.light` и `AppColors.dark` в экранах не брать: цвет не сменится вместе с темой. Новый экран смотреть в обеих.
- Сначала искать готовый виджет в `lib/ui_kit` (таблица в `lib/ui_kit/README.md`). Новый делать, только если подходящего нет. Общий класть в кит и показывать в витрине.
- Тексты только по ключам: `context.t('master.call')`. Сначала искать существующий ключ, новый добавлять, только если подходящего нет. Числа с формами слов: `t('common.works', {'count': n})`.
- Цены, рейтинг и сроки форматировать через `lib/l10n/formats.dart`.
- Экран должен хорошо выглядеть на любой ширине: `AppPage`, `AppContent`, `AppGrid`, `AppLayout`.
- Текст не мельче 13, нажимаемое не ниже 44.
- Кнопка, которой пока некуда вести, получает `// TODO` с названием макета. Сделали экран: найти такие TODO и связать.

## Сервер

- Запуск, адреса и правила записи и рейтинга: `server/README.md`. Прочитать перед работой с данными.
- Приложение в базу напрямую не ходит. Всё, от чего зависят деньги, время и рейтинг, проверяет сервер, а не экран.
- Выполненный файл в `server/migrations` не менять, добавлять следующий номер.
- Пароли и ключи только в `server/.env`. В код, git и переписку не писать.
- Тесты приложения работают без сервера: за него отвечает `test/fake_server.dart`. Новый адрес добавлять и туда.
- Какие кнопки показать у записи, говорит сервер (`server/lib/visits.dart`). Сроки и условия в экранах не повторять.

## Где что лежит

- `server/`: сервер и база
- `lib/main.dart`, `lib/app.dart`: запуск и настройка приложения
- `lib/ui_kit/`: стили, компоненты, инструкция. Витрина: `flutter run -d chrome -t lib/gallery.dart`
- `lib/screens/<экран>/`: экран и виджеты, нужные только ему
- `lib/models/`: модели. `nearby.dart`: расстояние и порядок «рядом»
- `lib/l10n/`: переводы и форматы, сами тексты в `design/locales/ru.json`
- `assets/`: шрифт, иконки, рисунки (взяты из SVG в макетах)
- `test/screens_test.dart`: открывает экраны на разных размерах, новые добавлять сюда

`lib/data/`, данные с сервера:

- `api.dart`: все запросы, `json.dart`: ответы в модели, `paged.dart`: длинные списки по страницам
- `session.dart`: кто вошёл, роль, анкета и работы мастера. `auth.dart`: вход по телефону, через Telegram и Google
- `catalog.dart`: мастера, `favorites.dart`: избранное, `reviews.dart`: отзывы и из чего сложился рейтинг
- `bookings.dart`: записи и всё, что с ними делают, `schedule.dart`: свободное время и расписание мастера
- `places.dart`: места клиента

`lib/data/`, остальное:

- `location.dart`: где человек сейчас, `links.dart`: ссылки и маршрут, `appearance.dart`: выбранная тема, лежит на устройстве
- `chats.dart`: переписки, пока в памяти, `test_chats.dart`: тестовые. `calls.dart`: заглушка звонка
- `test_data.dart`: тестовые мастера для тестов и тестовых переписок

`lib/widgets/`, общие виджеты, которым нужны модели или данные:

- `catalog_view.dart`, `paged_view.dart`: сами показывают загрузку и «нет связи»
- `live_bookings.dart`: обновляет записи, пока экран открыт. `booking_card.dart`: запись в списке, `booking_answer.dart`: «Принять» и «Отказать»
- `rating_summary.dart`: из чего сложился рейтинг, `review_card.dart`: отзыв, `favorite_button.dart`: сердечко
- `point_field.dart`: точка на карте в форме. Сама карта `AppMap` в ките, её источник только в `lib/ui_kit/foundation/app_map_tiles.dart`
- `login_methods.dart`: способы входа, `account_actions.dart`: смена роли и выход, `theme_chooser.dart`: выбор темы
- `cover_scroll_view.dart`: прокрутка страницы с фото вверху, `photo_tiles.dart`: фото в формах, `photo_picker.dart`: заглушка выбора фото

## После работы

1. `flutter analyze` и `flutter test` без ошибок. Менялся сервер: ещё `dart test` в папке `server`.
2. Сравнить экран с макетом в браузере на ширине 390, посмотреть на 768 и 1440, в обеих темах.
3. Обновить список экранов ниже.

## Экраны

| Экран | Макет | Готов |
|---|---|---|
| Главная | `Main.html` | да |
| Страница мастера | `Master.html` | да |
| Работа | `Work.html` | да |
| Поиск | `Search.html` | да |
| Фильтры | `Filters.html` | да |
| Выбор роли | `Role.html` | да |
| Вход | `Phone.html` | да |
| Код из СМС | `Code.html` | да |
| Анкета мастера | `MasterStep.html` | да |
| Кабинет мастера | `Profile.html` | да |
| Новая работа | `NewWork.html` | да |
| Чаты | `Chats.html` | да |
| Чат | `Chat.html` | да |
| Звонок | `Call.html` | да |
| Заявка | `Order.html` | да |
| Отзыв | `Review.html` | да |

Макетов нет, сделаны в том же стиле:

| Экран | Файл в `lib/screens` |
|---|---|
| Профиль клиента | `account/account_screen.dart` |
| Записи, с календарём | `bookings/bookings_screen.dart` |
| Запись | `booking/booking_screen.dart` |
| История | `history/history_screen.dart` |
| Моё расписание | `schedule/schedule_screen.dart` |
| Мой рейтинг | `rating/rating_screen.dart` |
| Все отзывы | `reviews/reviews_screen.dart` |
| Спор о неявке | `dispute/dispute_screen.dart` |
| Избранное | `favorites/favorites_screen.dart` |
| Мои места | `place/places_screen.dart` |
| Место | `place/place_screen.dart` |
| Точка на карте | `place/point_screen.dart` |
| Мастера на карте | `search/masters_map.dart` |

`Style.html` и `Logo.html` это справка по стилю и логотипу, экранов для них не нужно.
