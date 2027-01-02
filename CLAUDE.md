# Usta

Каталог мастеров (сантехники, электрики, отделка). Вместо товаров у каждого мастера коллекции его реальных работ. Flutter: Android, iPhone, браузер, Windows. Сервер на Dart и PostgreSQL, пока только на компьютере разработчика: папка `server`.

С пользователем говорить по-русски.

## Дизайн

- Макеты в `design/html`, правила в `design/README.md`. Перед новым экраном открыть его HTML и сверяться с ним.
- Макеты нарисованы под ширину 390. Для планшета и компьютера раскладку делаем сами в том же стиле.
- Шрифт приложения Inter, хотя в макетах Onest. Так решил пользователь, не менять.
- Папку `design` не менять. Исключение: тексты в `design/locales`.

## Правила

- Цвета, шрифт и отступы только из UI kit: `context.colors`, `context.text`, `AppSpacing`, `AppRadius`. В экраны не вписывать.
- Тем две, светлая и тёмная. `AppColors.light` и `AppColors.dark` в экранах не брать: цвет не сменится вместе с темой. Новый экран смотреть в обеих.
- Сначала искать готовый виджет в `lib/ui_kit` (таблица в `lib/ui_kit/README.md`). Новый делать, только если подходящего нет. Общий класть в кит и показывать в витрине.
- Другой экран открывать через `openScreen(context, экран)`.
- Тексты только по ключам: `context.t('master.call')`. Сначала искать существующий ключ, новый добавлять, только если подходящего нет. Числа с формами слов: `t('common.works', {'count': n})`.
- Языков четыре: русский, узбекский на новой латинице (Ö Ğ Ş Ç), узбекский на кириллице, английский. Новый ключ добавлять в `ru.json`, `uz.json` и `en.json`, потом `dart run tool/uz_cyrillic.dart`: он соберёт `uz_Cyrl.json`, руками его не менять.
- Цены, рейтинг и сроки форматировать через `lib/l10n/formats.dart`.
- Экран должен хорошо выглядеть на любой ширине: `AppPage`, `AppContent`, `AppGrid`, `AppLayout`.
- Текст не мельче 13, нажимаемое не ниже 44.
- Кнопка, которой пока некуда вести, получает `// TODO` с названием макета. Сделали экран: найти такие TODO и связать.

## Сервер

- Запустить всё сразу, базу, сервер и приложение: `.\run`. Вход хранит папка `.run-one`. Только сервер с базой: `start-server.cmd`.
- Проверить вдвоём, клиент и мастер рядом: `.\run-two`. Обновить оба окна после правок: Enter. Всё нужное для этого добавляет к странице `tool/run_two.dart`, в `lib` ничего не писать.
- Телефон с Android: собрать `.\build-apk`, сервер для него `.\server-phone`. Обычный запуск пускает только этот компьютер.
- Запуск, адреса и правила записи и рейтинга: `server/README.md`. Прочитать перед работой с данными.
- Приложение в базу напрямую не ходит. Всё, от чего зависят деньги, время и рейтинг, проверяет сервер, а не экран.
- Выполненный файл в `server/migrations` не менять, добавлять следующий номер.
- Пароли и ключи только в `server/.env`. В код, git и переписку не писать.
- Тесты приложения работают без сервера: за него отвечает `test/fake_server.dart`, за звонки `test/fake_calls.dart`, за камеру и фото `test/fake_photos.dart`. Новый адрес добавлять и туда.
- Одно время могут просить несколько клиентов, занимает его только принятая запись. Решать, свободно ли оно, только под `lockMaster` (`server/lib/moves.dart`).
- Фото людей лежат в `server/files`, не в git. Фото для поддержки закрытые, `server/files/private`: показывать через `supportImage`. Правила показа фото клиента: «Фото и аватары» в `server/README.md`.
- Запись на сервере: адреса в `bookings.dart`, новая заявка в `booking_create.dart`, каждое действие отдельным методом в `booking_actions.dart`, ответ приложению в `booking_view.dart`, сроки в `deadlines.dart`.
- Какие кнопки показать у записи, говорит сервер (`server/lib/visits.dart`). Сроки и условия в экранах не повторять.

## Где что лежит

- `server/`: сервер и база
- `lib/main.dart`, `lib/app.dart`: запуск и настройка приложения
- `lib/ui_kit/`: стили, компоненты, инструкция. Витрина: `flutter run -d chrome -t lib/gallery.dart`
- `lib/screens/<экран>/`: экран и виджеты, нужные только ему
- `lib/models/`: модели. `nearby.dart`: расстояние и порядок «рядом». `travel_zone.dart`: куда мастер ездит, уровень точки (`zone.levelAt`) теми же правилами, что `server/lib/zones.dart`. `travel.dart`: договор о плате за проезд. `trip.dart`: сколько мастеру ехать до клиента и куда он ещё едет в этот день. `payment.dart`: платёж, `bill.dart`: счёт за работу, `estimate.dart`: смета, дополнения и приёмка, `reliability.dart`: отказы мастера, `move.dart`: другое время для заявки, `earnings.dart`: заработок, `avatar.dart`: фото или готовая картинка человека
- `lib/l10n/`: переводы и форматы, сами тексты в `design/locales`. `booking_labels.dart`: статусы и подсказки записи, `call_labels.dart`: звонок словами, `travel_labels.dart`: проезд словами, `trip_labels.dart`: дорога мастера до клиента словами, `tripNote` одна на список, ответ и цену, `money_labels.dart`: смета, счёт и оплата словами, `reliability_labels.dart`: уровень и последствия отказа, `support_labels.dart`: обращение словами, `staff_labels.dart`: журнал, роли и действия сотрудников словами
- `assets/`: шрифт, иконки, рисунки (взяты из SVG в макетах), `avatars/`: готовые аватары, имена должны совпадать с `server/lib/avatars.dart`
- `test/screens_test.dart`: открывает экраны на разных размерах, новые добавлять сюда и в `test/language_test.dart`: он открывает их на всех языках

`lib/data/`, данные с сервера:

- `api.dart`: все запросы, `json.dart`: ответы в модели, `paged.dart`: длинные списки по страницам
- `session.dart`: кто вошёл, роль, анкета и работы мастера. Вход стирать только на `ApiException.isSignedOut`, обрыв и сбой сервера не выкидывают. `isWaiting`: вход есть, данных ещё нет. `auth.dart`: вход по телефону, через Telegram и Google
- `catalog.dart`: мастера, `favorites.dart`: избранное, `reviews.dart`: отзывы и из чего сложился рейтинг
- `bookings.dart`: записи и всё, что с ними делают, `schedule.dart`: свободное время и расписание мастера
- `money.dart`: надёжность и заработок вошедшего мастера. После ответа на заявку звать `reliability.load()`
- `zones.dart`: зона вошедшего мастера и сколько стоит проезд до адреса клиента. Зоны остальных приходят с каталогом: `master.zone`
- `places.dart`: места клиента
- `conversation.dart`: общее у чатов и поддержки: загрузка, «прочитано», черновик, отправка и повтор
- `support.dart`: обращения в поддержку, работают и у заблокированного (`session.block`)
- `chats.dart`: переписки обеих ролей, отправка и повтор. Открыть чат: `ChatScreen(ChatPeer.master(master))` или `ChatPeer.booking(booking)`. Черновики и неотправленное пока только в памяти

`lib/data/`, остальное:

- `location.dart`: где человек сейчас, `city.dart`: города для карты и выбранный, `links.dart`: ссылки и маршрут, `map_source.dart`: есть ли карта Яндекса, `appearance.dart`: выбранная тема, `language.dart`: выбранный язык, оба лежат на устройстве
- `calls.dart`: звонок голосом, мой и ко мне. `call_socket.dart`: соединение с сервером, `call_voice.dart`: сам голос (WebRTC), `call_sounds.dart`: гудок и мелодия, `page_closing.dart`: окно браузера закрывают. Позвонить: `openCall(context, ChatPeer...)`
- `photos.dart`: камера и галерея устройства, загруженное фото, `camera.dart`: своя камера для компьютера
- `test_data.dart`: тестовые мастера для тестов

Панель админа, `lib/data/staff/`, `lib/models/staff/`, `lib/screens/staff/`:

- Открывается из профиля строкой `StaffEntryCard`, она видна, только если в `/me` есть `staff`. Права проверяет сервер, кнопки у заказа приходят в `actions`. Пределы модератора и роли в экранах не повторять
- `staff_gate.dart`: каждый экран панели стоит внутри `StaffGate`: роль сняли, панель закрывается с объяснением
- `staff_layout.dart`: на широком экране список слева и карточка справа. `staff_rows.dart`: строки списков и журнал
- `reason_form.dart`: любое изменение с причиной и подтверждением, только через `showAppFormSheet`. `staff_search.dart`: поиск, который ждёт, пока допишут
- `money_forms.dart`: возврат, споры и отмена. Ключ возврата один на попытку, при повторе тот же. `refundChanged`: показать новую сумму, самим не отправлять
- Телефон, адрес и чужую переписку не запрашивать заранее: только по кнопке и с причиной
- В тестах: `test/fake_staff.dart` отвечает за сервер, `test/staff_states.dart`: готовые состояния, `test/staff_test.dart`: деньги, права и повтор

`lib/screens/booking/`, части экрана записи: `work_actions.dart`: кнопки о смете, оплате и приёмке, `booking_money.dart`: счёт, `estimate_card.dart`: смета, `price_form.dart`: сумма без сметы, `ask_change_form.dart`: что изменить в смете, `arrival_form.dart`: код прихода. `booking_place.dart`: куда ехать, `booking_map.dart`: карта записи, маленькая и большая, `place_facts.dart`: расстояние, зона и плата рядом с ней. `open_booking.dart`: открыть запись, зная только номер, `openBookingById`.

`lib/widgets/`, общие виджеты, которым нужны модели или данные:

- `catalog_view.dart`, `paged_view.dart`: сами показывают загрузку и «нет связи»
- `conversation_view.dart`: переписка целиком, для чата и поддержки, `message_bubble.dart`: одно сообщение
- `support_card.dart`: вход в поддержку с числом ответов `SupportCard` и «Написать в поддержку» о записи или теме `AskSupportCard`
- `device_photo.dart`: снять или выбрать настоящее фото: `chooseDevicePhoto(context)`
- `not_loaded.dart`: «загружаем» или «нет связи, повторить», пока показать нечего. Брать везде, где ждут сервер
- `saving_state.dart`: отправка формы экраном: ожидание, ошибка, защита от второго нажатия. `if (await save(() => ...))`
- `sign_in_prompt.dart`: раздел, которому нужен вход
- `last_message_mark.dart`: когда писали и сколько не прочитано, для списков переписок
- `live_data.dart`: обновляет что угодно, пока экран видно, `live_bookings.dart`: им же записи. `booking_card.dart`: запись в списке, `booking_answer.dart`: ответы на заявку, цена проезда и оплата, `accept_form.dart`: мастер подтверждает время, `travel_offer_form.dart`: назвать свою цену
- `booking_form.dart`: форма о записи в панели снизу: отправка, ошибка, закрытие. Новую такую форму делать через неё, открывать через `showAppFormSheet`
- `windows_picker.dart`: выбрать сразу много окон, днями подряд или по одному, `WindowsPicker`, и показать их коротко, `WindowList`. Брать везде, где отмечают несколько времён
- `spare_times.dart`: запасные времена клиента и перенос на них одним нажатием, `time_option.dart`: одно время из нескольких на выбор, длинный список прячет `TimeOptions`
- `slots_view.dart`: свободные, занятые (красные) и закрытые дни и окна, брать везде, где выбирают время. `visit_time_form.dart`: на сколько окон и во сколько приедет мастер
- `rating_summary.dart`: из чего сложился рейтинг, `review_card.dart`: отзыв, `favorite_button.dart`: сердечко
- `master_avatar.dart`: аватар мастера, клиента и собеседника, `avatar_field.dart`: поставить, сменить и убрать свой
- `share_button.dart`: «Поделиться» мастером или работой, само окно в `lib/data/share.dart`. `works_grid.dart`: работы мастера плитками
- `zone_note.dart`: «Работает только в своём районе» под мастером
- `reliability_card.dart`: уровень мастера в кабинете, `decline_form.dart`: к чему приведёт отказ и что можно вместо него
- `accepts_note.dart`: «Принимает N из 10» или пауза под мастером, `request_button.dart`: «Позвать мастера», на паузе закрыта с пояснением. Брать её везде, где зовут мастера
- `city_button.dart`: кнопка «Город» поверх карты
- `call_host.dart`: показывает звонок поверх любого экрана и полосу свёрнутого разговора
- `comes_to_me.dart`: просит место с точкой для «Выезжает ко мне»
- `point_field.dart`: точка на карте в форме. Сама карта `AppMap` в ките, зона на ней `AppMapZone` и `AppZoneMap`, её источник только в `lib/ui_kit/foundation/app_map_tiles.dart`
- `login_methods.dart`: способы входа, `account_actions.dart`: смена роли и выход, `theme_chooser.dart`: выбор темы, `language_chooser.dart`: выбор языка
- `welcome_page.dart`: первые вопросы приложения, язык и роль
- `photo_cover.dart`: кнопки поверх фото вверху страницы, `photo_tiles.dart`: фото в формах, сетка `PhotoGrid` и крестик `RemovePhotoButton`, `photo_picker.dart`: заглушка выбора фото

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
| Выбор языка | `language/language_screen.dart` |
| Профиль клиента | `account/account_screen.dart` |
| Поддержка | `support/support_screen.dart` |
| Новое обращение | `support/new_ticket_screen.dart` |
| Обращение | `support/ticket_screen.dart` |
| Доступ закрыт | `blocked/blocked_screen.dart` |
| Фото крупно | `photo/photo_screen.dart` |
| Кадр для аватара | `photo/crop_screen.dart` |
| Снять на камеру (компьютер) | `photo/camera_screen.dart` |
| Записи, с календарём | `bookings/bookings_screen.dart` |
| Запись | `booking/booking_screen.dart` |
| Куда ехать, большая карта | `booking/place_map_screen.dart` |
| Предложить другое время | `move/moves_screen.dart` |
| Другое время | `move/pick_time_screen.dart` |
| Могу и в другое время | `move/spare_times_screen.dart` |
| История | `history/history_screen.dart` |
| Моё расписание | `schedule/schedule_screen.dart` |
| Куда выезжаю | `zone/zone_screen.dart` |
| Мой рейтинг | `rating/rating_screen.dart` |
| Надёжность | `reliability/reliability_screen.dart` |
| Коллекция работ | `collection/collection_screen.dart` |
| Все отзывы | `reviews/reviews_screen.dart` |
| Спор о неявке, проблема с работой | `dispute/dispute_screen.dart` |
| Смета и дополнение | `estimate/estimate_screen.dart` |
| Время по смете | `estimate/estimate_times_screen.dart` |
| Мой доход | `income/income_screen.dart` |
| Избранное | `favorites/favorites_screen.dart` |
| Мои места | `place/places_screen.dart` |
| Место | `place/place_screen.dart` |
| Точка на карте | `place/point_screen.dart` |
| Мастера на карте | `search/masters_map.dart` |
| Панель админа | `staff/staff_screen.dart` |
| Обращения людей | `staff/tickets_screen.dart`, `staff/ticket_view.dart` |
| Заказы в панели | `staff/bookings_screen.dart`, `staff/booking_view.dart` |
| Споры | `staff/disputes_screen.dart` |
| Люди | `staff/people_screen.dart`, `staff/person_view.dart` |
| Переписка клиента и мастера | `staff/pair_messages_screen.dart` |
| Сотрудники | `staff/team_screen.dart` |
| Журнал | `staff/log_screen.dart` |

`Style.html` и `Logo.html` это справка по стилю и логотипу, экранов для них не нужно.
