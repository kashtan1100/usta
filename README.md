# usta

Каталог мастеров. Запуск, сервер и правила: `CLAUDE.md` и `server/README.md`.

## Панель админа

1. Запустить всё: `.\run`.
2. Войти в приложение по своему номеру.
3. Назначить себя админом, в папке `server`, девять цифр номера без +998:

   ```powershell
   dart run bin/staff.dart add 901234567 admin Азиз
   ```

4. Открыть профиль: там строка «Панель админа». Если её нет, закрыть приложение и открыть снова.

Остальных админов и модераторов назначают уже в панели, раздел «Сотрудники».

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
