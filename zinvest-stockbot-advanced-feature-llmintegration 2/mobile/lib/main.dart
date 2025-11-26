import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'screens/home_screen.dart';
import 'providers/theme_provider.dart';

void main() {
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeNotifierProvider);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Zinvest App',
      theme: ThemeData(
        brightness: Brightness.light,
        primaryColor: const Color(0xFF06F9F9),
        scaffoldBackgroundColor: const Color(0xFFF5F8F8),
        fontFamily: 'Inter',
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: const Color(0xFF06F9F9),
        scaffoldBackgroundColor: const Color(0xFF0F2323),
        fontFamily: 'Inter',
      ),
      themeMode: themeMode,
      home: const HomeScreen(),
    );
  }
}
