import 'package:flutter/widgets.dart';

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(borderRadius: BorderRadius.circular(12), child: child);
}
