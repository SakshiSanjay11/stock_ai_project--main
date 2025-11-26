// lib/screens/chat_webview_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:webview_flutter/webview_flutter.dart';
import '../providers/theme_provider.dart';
import 'chat_1to1.dart';
import 'chat_group.dart';

class ChatWebViewScreen extends ConsumerStatefulWidget {
  final String folderPath;
  const ChatWebViewScreen({super.key, required this.folderPath});

  @override
  ConsumerState<ChatWebViewScreen> createState() => _ChatWebViewScreenState();
}

class _ChatWebViewScreenState extends ConsumerState<ChatWebViewScreen> {
  WebViewController? _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _initializeWebView();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reload the webview with the correct theme when it changes
    ref.listen(themeNotifierProvider, (_, __) {
      if (_controller != null) _loadHtmlFromAssets(_controller!);
    });
  }

  Future<void> _initializeWebView() async {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (url) {
          if (mounted) setState(() => _loading = false);
        },
        onWebResourceError: (WebResourceError error) {
          debugPrint('''
Page resource error:
  code: ${error.errorCode}
  description: ${error.description}
  errorType: ${error.errorType}
  isForMainFrame: ${error.isForMainFrame}
          ''');
        },
      ))
      ..addJavaScriptChannel(
        'ZinvestAction',
        onMessageReceived: (JavaScriptMessage message) {
          // Decode the JSON message from the webview
          final data = jsonDecode(message.message);

          if (data['action'] == 'navigate' && data['screen'] == 'chat_detail') {
            final String chatType = data['chatType'];
            final String chatId = data['chatId'];

            if (chatType == '1to1') {
              Navigator.push(
                context,
                // Pass chatId or other data as needed
                MaterialPageRoute(builder: (_) => const Chat1to1Screen(messages: [])),
              );
            } else if (chatType == 'group') {
              Navigator.push(
                context,
                // Pass chatId or other data as needed
                MaterialPageRoute(builder: (_) => const ChatGroupScreen()),
              );
            }
          }
        },
      );

    // It's safer to set the controller after it's configured.
    if (mounted) {
      setState(() {
        _controller = controller;
      });
      await _loadHtmlFromAssets(controller);
    }
  }

  Future<void> _loadHtmlFromAssets(WebViewController controller) async {
    final path = '${widget.folderPath}code.html';
    try {
      final html = await rootBundle.loadString(path);
      final theme = ref.read(themeNotifierProvider);
      // Ensure the HTML reflects the current theme
      final finalHtml = theme == ThemeMode.dark
          ? html.replaceFirst('<html', '<html class="dark"')
          : html.replaceFirst('<html class="dark"', '<html');
      await controller.loadHtmlString(finalHtml, baseUrl: 'https://assets.local');
    } catch (e) {
      if (mounted) {
        await controller.loadHtmlString('<h3>Could not load page: $e</h3>');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _controller == null
          ? const Center(child: CircularProgressIndicator())
          : WebViewWidget(controller: _controller!),
    );
  }
}
