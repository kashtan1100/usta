import 'package:flutter_test/flutter_test.dart';
import 'package:usta/data/test_data.dart';
import 'package:usta/models/master.dart';
import 'package:usta/models/search.dart';
import 'package:usta/models/trade.dart';

void main() {
  const labels = {
    Trade.plumber: 'Сантехник',
    Trade.electrician: 'Электрик',
    Trade.tiling: 'Плитка',
  };

  SearchResults find([
    String query = '',
    SearchFilters filters = const SearchFilters(),
  ]) => SearchResults.find(
    testMasters,
    query: query,
    filters: filters,
    tradeLabel: (trade) => labels[trade]!,
  );

  List<String> names(SearchResults results) => [
    for (final found in results.masters) found.master.name,
  ];
  List<String> titles(SearchResults results) => [
    for (final found in results.works) found.work.title,
  ];

  test('пустой запрос находит всё', () {
    final results = find();
    expect(results.masters.length, testMasters.length);
    expect(
      results.works.length,
      testMasters.fold(0, (sum, master) => sum + master.works.length),
    );
  });

  test('профессия, её другое название, имя, район', () {
    expect(names(find(' САНТЕХ ')), ['Алишер', 'Жасур']);
    expect(names(find('плиточник')), ['Дильшод']);
    expect(names(find('бахтиер')), ['Бахтиёр']);
    expect(names(find('сантехник яккасарай')), ['Жасур']);
    // Нашли по мастеру, значит похожие работы не считаем.
    expect(find('плиточник').masters.single.similarWorks, isNull);
    expect(find('плиточник').works.length, 3);
  });

  test('по работам находится и мастер', () {
    final results = find('котел');
    expect(titles(results), ['Котёл и разводка']);
    expect(names(results), ['Алишер']);
    expect(results.masters.single.similarWorks!.length, 1);
  });

  test('каждый фильтр', () {
    expect(names(find('', const SearchFilters(trade: Trade.tiling))), [
      'Дильшод',
    ]);
    expect(find('', const SearchFilters(trade: Trade.welding)).masters, []);
    expect(names(find('', const SearchFilters(district: 'Юнусабад'))), [
      'Бахтиёр',
    ]);
    expect(names(find('', const SearchFilters(ratingMin: 4.8))), [
      'Алишер',
      'Дильшод',
    ]);
    expect(names(find('', const SearchFilters(freeThisWeek: true))), [
      'Алишер',
      'Дильшод',
    ]);
    expect(names(find('', const SearchFilters(beforeAfter: true))).length, 4);
    expect(find('котел', const SearchFilters(beforeAfter: true)).masters, []);
  });

  test('цена: у мастера «от», у работы стоимость', () {
    final results = find(
      '',
      const SearchFilters(priceMin: 120000, priceMax: 150000),
    );
    expect(names(results), ['Алишер', 'Бахтиёр']);
    expect(titles(results), ['Блок розеток', 'Смеситель на кухне']);
  });

  test('новый мастер: несколько районов и профессий, рейтинга нет', () {
    const master = Master(
      id: 9,
      name: 'Шерзод',
      trades: [Trade.electrician, Trade.plumber],
      rating: null,
      district: 'Чиланзар, Юнусабад',
      priceFrom: 100000,
      reviewsCount: 0,
      about: '',
      cover: 'sink',
      collections: [],
      works: [],
      reviews: [],
    );
    int count(SearchFilters filters) => SearchResults.find(
      [master],
      query: '',
      filters: filters,
      tradeLabel: (trade) => labels[trade]!,
    ).masters.length;

    expect(count(const SearchFilters(district: 'Юнусабад')), 1);
    expect(count(const SearchFilters(district: 'Сергели')), 0);
    expect(count(const SearchFilters(trade: Trade.plumber)), 1);
    expect(count(const SearchFilters(trade: Trade.tiling)), 0);
    expect(count(const SearchFilters(ratingMin: 4)), 0);
  });

  test('районы мастеров есть в фильтрах', () {
    for (final master in testMasters) {
      expect(testDistricts, contains(master.district));
    }
  });
}
