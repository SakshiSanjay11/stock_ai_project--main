import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as status;
import 'package:web_socket_channel/html.dart' as html_ws;
import '../providers/chat_provider.dart';

class WebSocketService {
  final Ref ref;
  WebSocketChannel? _channel;

  WebSocketService(this.ref);

  void connect(String url) {
    if (kIsWeb) {
      _channel = html_ws.HtmlWebSocketChannel.connect(url);
    } else {
      _channel = WebSocketChannel.connect(Uri.parse(url));
    }

    _channel!.stream.listen(
      (data) {
        ref.read(chatProvider.notifier).addMessage(
          ChatMessage(message: data.toString(), isFromUser: false),
        );
      },
      onDone: () => print('WebSocket connection closed.'),
      onError: (e) => print('WebSocket error: $e'),
    );
  }

  void sendMessage(String message) {
    if (_channel == null) return;
    ref.read(chatProvider.notifier).addMessage(
      ChatMessage(message: message, isFromUser: true),
    );
    _channel?.sink.add(message);
  }

  void disconnect() {
    _channel?.sink.close(status.goingAway);
    _channel = null;
  }
}
