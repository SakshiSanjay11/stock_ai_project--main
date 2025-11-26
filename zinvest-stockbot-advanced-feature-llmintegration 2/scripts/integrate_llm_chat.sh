#!/usr/bin/env bash
set -e

TARGET_BRANCH="feature/integrate-llm-chat"

echo "======================================="
echo "🚀 Starting LLM Integration Script"
echo "======================================="

# Ensure we're on the target branch (create if missing)
if git rev-parse --verify "$TARGET_BRANCH" >/dev/null 2>&1; then
  echo "→ Branch $TARGET_BRANCH exists, checking it out"
  git checkout "$TARGET_BRANCH"
else
  echo "→ Creating new branch: $TARGET_BRANCH"
  git checkout -b "$TARGET_BRANCH"
fi

############################################
# Update: mobile/lib/services/api_service.dart
############################################
echo "→ Updating mobile/lib/services/api_service.dart"

cat > mobile/lib/services/api_service.dart <<'EOF'
import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  static const String baseUrl = 'http://localhost:8000';

  static Future<Map<String, dynamic>> login(String email, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    return jsonDecode(response.body);
  }

  static Future<Map<String, dynamic>> signup(String email, String password, String fullName) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/auth/signup'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password, 'full_name': fullName}),
    );
    return jsonDecode(response.body);
  }

  static Future<Map<String, dynamic>> invokeLLM(
    String message,
    String context,
    String userId, {
    String? groupId,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/llm/invoke'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'message': message,
        'context': context,
        'user_id': userId,
        'group_id': groupId,
      }),
    );
    return jsonDecode(response.body);
  }
}
EOF

############################################
# Update: mobile/lib/providers/chat_provider.dart
############################################
echo "→ Updating mobile/lib/providers/chat_provider.dart"

cat > mobile/lib/providers/chat_provider.dart <<'EOF'
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/message.dart';
import '../services/websocket_service.dart';
import '../services/api_service.dart';

class ChatState {
  final List<Message> messages;
  final bool isTyping;

  ChatState({this.messages = const [], this.isTyping = false});

  ChatState copyWith({List<Message>? messages, bool? isTyping}) {
    return ChatState(
      messages: messages ?? this.messages,
      isTyping: isTyping ?? this.isTyping,
    );
  }
}

class ChatNotifier extends StateNotifier<ChatState> {
  ChatNotifier() : super(ChatState()) {
    WebSocketService.connect('group1');
  }

  void sendMessage(String text, {bool is1to1 = false, String? groupId}) async {
    final message = Message(
      id: DateTime.now().toString(),
      senderId: 'user1',
      text: text,
      timestamp: DateTime.now(),
    );
    state = state.copyWith(messages: [...state.messages, message]);

    WebSocketService.sendMessage(message);

    if (is1to1 || text.contains('@zinvest')) {
      state = state.copyWith(isTyping: true);

      final llmResponse = await ApiService.invokeLLM(
        text,
        is1to1 ? '1to1_ai_chat' : 'group_ai',
        'user1',
        groupId: groupId,
      );

      final aiMessage = Message(
        id: DateTime.now().toString(),
        senderId: 'zinvest',
        text: llmResponse['response'] ?? 'AI response',
        timestamp: DateTime.now(),
      );

      state = state.copyWith(
        messages: [...state.messages, aiMessage],
        isTyping: false,
      );
    }
  }

  void receiveMessage(Message msg) {
    state = state.copyWith(messages: [...state.messages, msg]);
  }
}

final chatProvider = StateNotifierProvider<ChatNotifier, ChatState>((ref) {
  return ChatNotifier();
});
EOF

############################################
# Update: mobile/lib/screens/chat_1to1.dart
############################################
echo "→ Updating mobile/lib/screens/chat_1to1.dart"

cat > mobile/lib/screens/chat_1to1.dart <<'EOF'
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/chat_provider.dart';
import '../widgets/chat_bubble.dart';

class Chat1to1Screen extends ConsumerStatefulWidget {
  const Chat1to1Screen({super.key});

  @override
  _Chat1to1ScreenState createState() => _Chat1to1ScreenState();
}

class _Chat1to1ScreenState extends ConsumerState<Chat1to1Screen> {
  final controller = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatProvider);

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            itemCount: state.messages.length,
            itemBuilder: (context, i) {
              final msg = state.messages[i];
              return ChatBubble(message: msg, isMe: msg.senderId == 'user1');
            },
          ),
        ),
        if (state.isTyping)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text("Zinvest is typing..."),
          ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  decoration: const InputDecoration(hintText: "Chat with @zinvest"),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.send),
                onPressed: () {
                  ref.read(chatProvider.notifier).sendMessage(
                        controller.text,
                        is1to1: true,
                      );
                  controller.clear();
                },
              )
            ],
          ),
        )
      ],
    );
  }
}
EOF

############################################
# Update: mobile/lib/screens/chat_group.dart
############################################
echo "→ Updating mobile/lib/screens/chat_group.dart"

cat > mobile/lib/screens/chat_group.dart <<'EOF'
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/chat_provider.dart';
import '../widgets/chat_bubble.dart';

class ChatGroupScreen extends ConsumerStatefulWidget {
  const ChatGroupScreen({super.key});

  @override
  _ChatGroupScreenState createState() => _ChatGroupScreenState();
}

class _ChatGroupScreenState extends ConsumerState<ChatGroupScreen> {
  final controller = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatProvider);

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            itemCount: state.messages.length,
            itemBuilder: (context, i) {
              final msg = state.messages[i];
              return ChatBubble(message: msg, isMe: msg.senderId == 'user1');
            },
          ),
        ),
        if (state.isTyping)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text("Zinvest is typing..."),
          ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  decoration: const InputDecoration(hintText: "Group chat (mention @zinvest)"),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.send),
                onPressed: () {
                  ref.read(chatProvider.notifier).sendMessage(
                        controller.text,
                        groupId: "group1",
                      );
                  controller.clear();
                },
              )
            ],
          ),
        )
      ],
    );
  }
}
EOF

############################################
# Commit changes
############################################
echo "→ Staging + committing changes"

git add mobile/lib/services/api_service.dart \
        mobile/lib/providers/chat_provider.dart \
        mobile/lib/screens/chat_1to1.dart \
        mobile/lib/screens/chat_group.dart

git commit -m "feat: integrate LLM responses (1:1 + group chat)"

echo "======================================="
echo "🎉 LLM Integration Complete!"
echo "📌 You are now on branch: $TARGET_BRANCH"
echo "📌 Run the app: cd mobile && flutter run"
echo "======================================="

