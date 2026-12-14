import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

final router = GoRouter(routes: []);

void main() => runApp(MaterialApp.router(routerConfig: router));
