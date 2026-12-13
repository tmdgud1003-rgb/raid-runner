import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class MainTabScreen extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  const MainTabScreen({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
    );
  }
}