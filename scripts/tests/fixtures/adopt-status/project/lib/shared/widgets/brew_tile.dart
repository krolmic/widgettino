import 'package:flutter/widgets.dart';

class BrewTile extends StatelessWidget {
  const BrewTile({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.all(16), child: Text(name));
}
