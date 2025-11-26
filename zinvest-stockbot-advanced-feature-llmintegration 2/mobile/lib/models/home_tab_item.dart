class HomeTabItem {
  final String title;
  final String htmlPath;
  final String imagePath;

  HomeTabItem({
    required this.title,
    required this.htmlPath,
    required this.imagePath,
  });
}

import '../models/home_tab_item.dart';

final homeTabItems = [
  HomeTabItem(
    title: "Dark Variant 1",
    htmlPath: "assets/zinvest_home_tab_dark_variant_1/code.html",
    imagePath: "assets/zinvest_home_tab_dark_variant_1/screen.png",
  ),
  HomeTabItem(
    title: "Dark Variant 2",
    htmlPath: "assets/zinvest_home_tab_dark_variant_2/code.html",
    imagePath: "assets/zinvest_home_tab_dark_variant_2/screen.png",
  ),
  HomeTabItem(
    title: "Dark Variant 3",
    htmlPath: "assets/zinvest_home_tab_dark_variant_3/code.html",
    imagePath: "assets/zinvest_home_tab_dark_variant_3/screen.png",
  ),
  HomeTabItem(
    title: "Dark Variant 4",
    htmlPath: "assets/zinvest_home_tab_dark_variant_4/code.html",
    imagePath: "assets/zinvest_home_tab_dark_variant_4/screen.png",
  ),
  HomeTabItem(
    title: "Dark Variant 5",
    htmlPath: "assets/zinvest_home_tab_dark_variant_5/code.html",
    imagePath: "assets/zinvest_home_tab_dark_variant_5/screen.png",
  ),
  HomeTabItem(
    title: "Dark Variant 6",
    htmlPath: "assets/zinvest_home_tab_dark_variant_6/code.html",
    imagePath: "assets/zinvest_home_tab_dark_variant_6/screen.png",
  ),
  HomeTabItem(
    title: "Dark Variant 7",
    htmlPath: "assets/zinvest_home_tab_dark_variant_7/code.html",
    imagePath: "assets/zinvest_home_tab_dark_variant_7/screen.png",
  ),
  HomeTabItem(
    title: "Dark Variant 8",
    htmlPath: "assets/zinvest_home_tab_dark_variant_8/code.html",
    imagePath: "assets/zinvest_home_tab_dark_variant_8/screen.png",
  ),
  HomeTabItem(
    title: "Dark Variant 9",
    htmlPath: "assets/zinvest_home_tab_dark_variant_9/code.html",
    imagePath: "assets/zinvest_home_tab_dark_variant_9/screen.png",
  ),

  // Add light variants same way...
];
