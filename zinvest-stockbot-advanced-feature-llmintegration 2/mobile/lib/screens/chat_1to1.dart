import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:flutter/services.dart';

class Chat1to1Screen extends StatefulWidget {
  final List<String> messages; // your Flutter messages

  const Chat1to1Screen({super.key, required this.messages});

  @override
  State<Chat1to1Screen> createState() => _Chat1to1ScreenState();
}

class _Chat1to1ScreenState extends State<Chat1to1Screen> {
  WebViewController? controller;
  String? htmlContent;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && Platform.isAndroid) WebView.platform = AndroidWebView();
    _loadHtml();
  }

  Future<void> _loadHtml() async {
    htmlContent = await rootBundle.loadString(
      'lib/assets/zinvest_chat_tab_dark_variant/code.html',
    );
    setState(() {});
  }

  // Receive messages FROM HTML UI
  void _receiveFromHtml(JavaScriptMessage msg) {
    debugPrint("HTML → Flutter: ${msg.message}");
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text("HTML said: ${msg.message}")));
  }

  // Send Flutter messages into HTML UI
  Future<void> _pushMessagesToHtml() async {
    if (controller == null) return;
    for (final m in widget.messages) {
      await controller!.runJavascript(
        "window.receiveFromFlutter('${m.replaceAll("'", "\\'")}');",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (htmlContent == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text("Chat")),
      body: WebView(
        javascriptMode: JavascriptMode.unrestricted,
        javascriptChannels: {
          JavascriptChannel(
            name: "Flutter",
            onMessageReceived: _receiveFromHtml,
          )
        },
        onWebViewCreated: (c) {
          controller = c;
          controller!.loadHtmlString(htmlContent!, baseUrl: "https://app.local/");
        },
        onPageFinished: (_) => _pushMessagesToHtml(),
      ),
    );
  }
}
