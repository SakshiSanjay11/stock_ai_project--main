// lib/screens/home_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../home_webview_screen.dart';
import 'chat_1to1.dart';
import 'chat_group.dart';
import 'goal_creation.dart';
import 'mf_recommendations.dart';
import 'order_prepare.dart';
import 'leaderboard.dart';
import 'settings.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _selectedIndex = 0;
  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    // don't use `const` list because some screens might not be const
    _screens = [
      // if your Chat1to1Screen etc have const constructors you can make them const here
      Chat1to1Screen(),
      ChatGroupScreen(),
      // point to whichever variant folder you want to display by default
      HomeWebViewScreen(folderPath: 'assets/zinvest_home_tab_light_variant_1/'),
      GoalCreationScreen(),
      MfRecommendationsScreen(),
      OrderPrepareScreen(),
      LeaderboardScreen(),
      SettingsScreen(),
    ];
  }

  void _onItemTapped(int index) => setState(() => _selectedIndex = index);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Zinvest StockBot')),
      body: _screens[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.chat), label: '1:1 Chat'),
          BottomNavigationBarItem(icon: Icon(Icons.group), label: 'Group Chat'),
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.flag), label: 'Goals'),
          BottomNavigationBarItem(icon: Icon(Icons.recommend), label: 'MF Rec'),
          BottomNavigationBarItem(icon: Icon(Icons.shopping_cart), label: 'Orders'),
          BottomNavigationBarItem(icon: Icon(Icons.leaderboard), label: 'Leaderboard'),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}
