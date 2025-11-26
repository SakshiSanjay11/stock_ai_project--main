// lib/providers/chat_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ChatMessage {
  final String message;
  final bool isFromUser;

  ChatMessage({required this.message, required this.isFromUser});
}

class ChatNotifier extends StateNotifier<List<ChatMessage>> {
  ChatNotifier() : super([]);

  void addMessage(ChatMessage message) {
    state = [...state, message];
  }
}

final chatProvider = StateNotifierProvider<ChatNotifier, List<ChatMessage>>((ref) {
  return ChatNotifier();
});