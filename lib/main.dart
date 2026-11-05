import 'package:flutter/material.dart';

void main() => runApp(const UstaApp());

class UstaApp extends StatelessWidget {
  const UstaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Usta',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const MastersPage(),
    );
  }
}

class Master {
  final String name;
  final String job;
  final double rating;
  const Master(this.name, this.job, this.rating);
}

class MastersPage extends StatefulWidget {
  const MastersPage({super.key});
  @override
  State<MastersPage> createState() => _MastersPageState();
}

class _MastersPageState extends State<MastersPage> {
  final _all = const [
    Master('Алишер', 'Сантехник', 4.8),
    Master('Бахтиёр', 'Электрик', 4.6),
    Master('Дильшод', 'Плиточник', 4.9),
    Master('Жасур', 'Сантехник', 4.3),
  ];
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final list = _all
        .where((m) => m.job.toLowerCase().contains(_query.toLowerCase()))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Usta — найти мастера')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Кто нужен? Например: электрик',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) {
                final m = list[i];
                return ListTile(
                  leading: CircleAvatar(child: Text(m.name[0])),
                  title: Text(m.name),
                  subtitle: Text(m.job),
                  trailing: Text('⭐ ${m.rating}'),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}