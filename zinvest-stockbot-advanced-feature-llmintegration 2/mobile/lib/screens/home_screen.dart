import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:flutter/services.dart' show rootBundle;

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  // List of all dark and light variants
  List<Map<String, String>> get variants => [
        {
          "name": "Dark Variant 1",
          "html": "assets/zinvest_home_tab_dark_variant_1/code.html",
          "image": "assets/zinvest_home_tab_dark_variant_1/screen.png"
        },
        {
          "name": "Dark Variant 2",
          "html": "assets/zinvest_home_tab_dark_variant_2/code.html",
          "image": "assets/zinvest_home_tab_dark_variant_2/screen.png"
        },
        {
          "name": "Dark Variant 5",
          "html": "assets/zinvest_home_tab_dark_variant_5/code.html",
          "image": "assets/zinvest_home_tab_dark_variant_5/screen.png"
        },

        // Add others similarly...
      ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Zinvest Home")),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              "Home Screen Variants",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ),

          SizedBox(
            height: 260,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: variants.length,
              itemBuilder: (context, index) {
                final item = variants[index];

                return GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => VariantPreviewScreen(
                          htmlPath: item["html"]!,
                          title: item["name"]!,
                        ),
                      ),
                    );
                  },
                  child: Container(
                    width: 200,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    child: Column(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.asset(
                              item["image"]!,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          item["name"]!,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class VariantPreviewScreen extends StatefulWidget {
  final String htmlPath;
  final String title;

  const VariantPreviewScreen({
    super.key,
    required this.htmlPath,
    required this.title,
  });

  @override
  State<VariantPreviewScreen> createState() => _VariantPreviewScreenState();
}

class _VariantPreviewScreenState extends State<VariantPreviewScreen> {
  String htmlContent = "";

  @override
  void initState() {
    super.initState();
    loadHTML();
  }

  Future<void> loadHTML() async {
    final data = await rootBundle.loadString(widget.htmlPath);
    setState(() {
      htmlContent = data;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: htmlContent.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : WebViewWidget(
              controller: WebViewController()
                ..loadHtmlString(htmlContent),
            ),
    );
  }
}
