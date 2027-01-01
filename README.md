# usta

Каталог мастеров. Запуск, сервер и правила: `CLAUDE.md` и `server/README.md`.

## Как зайти админом

Отдельного сайта и пароля нет. Админ входит в это же приложение по своему номеру, а панель открывается из профиля.

### В первый раз

1. Запустить проект, в папке `usta`:

   ```powershell
   .\run
   ```

2. Войти в приложение по своему номеру. Код входа пока показывает само приложение.
3. Открыть второе окно терминала в папке `usta` и назначить себя админом. Номер без +998, вместо `Азиз` своё имя:

   ```powershell
   cd server
   dart run bin/staff.dart add 901234567 admin Азиз
   ```

4. Открыть профиль и нажать «Панель админа». Строки нет: закрыть приложение и открыть снова.

### Потом

Запустить `.\run`, открыть профиль, нажать «Панель админа». Назначать себя ещё раз не нужно. Если вышли из приложения, войти по тому же номеру.

### Добавить или убрать сотрудника

В панели, раздел «Сотрудники». Человек сначала должен сам один раз войти в приложение.

- Модератор: поддержка, споры и возвраты в пределах.
- Админ: то же без пределов, и управляет сотрудниками.

### Если что-то не так

Команды запускать в папке `server`.

| Что случилось | Что делать |
|---|---|
| Забыл, кто админ | `dart run bin/staff.dart list` |
| «По номеру ещё никто не входил» | сначала войти в приложение по этому номеру, потом повторить команду |
| Сменился номер | войти по новому, назначить его админом, старый убрать: `dart run bin/staff.dart remove 901234567` |
| Код не виден в приложении | при запуске через `.\server-phone` код сотрудника показывает только окно сервера |

Подробнее о правах и журнале: `server/README.md`.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
