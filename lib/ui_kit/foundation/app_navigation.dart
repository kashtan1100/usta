import 'package:flutter/material.dart';

/// Открывает экран поверх нынешнего и ждёт, пока его закроют.
///
/// Вернёт то, что экран отдал через `pop`, например выбранное место:
/// `final place = await openScreen<Place>(context, const PlaceScreen());`.
/// null, если человек нажал «Назад».
Future<T?> openScreen<T>(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute<T>(builder: (_) => screen));
