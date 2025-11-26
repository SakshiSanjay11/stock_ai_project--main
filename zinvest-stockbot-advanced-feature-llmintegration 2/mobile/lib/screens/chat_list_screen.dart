import 'package:flutter/material.dart';
import 'chat_1to1.dart';
import 'chat_group.dart';

class ChatListScreen extends StatelessWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black, // dark theme
      appBar: AppBar(
        title: const Text("Chats"),
        backgroundColor: Colors.black,
      ),
      body: ListView(
        children: [
          // 1-to-1 chat example
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.grey[800],
              child: const Text("A", style: TextStyle(color: Colors.white)),
            ),
            title: const Text("Alice", style: TextStyle(color: Colors.white)),
            subtitle: const Text("Hey! How are you?", style: TextStyle(color: Colors.grey)),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const Chat1to1Screen(messages: [])),
              );
            },
          ),

          // Group chat example
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.grey[800],
              child: const Text("G", style: TextStyle(color: Colors.white)),
            ),
            title: const Text("Zinvest Group", style: TextStyle(color: Colors.white)),
            subtitle: const Text("Bob: Let's start the meeting", style: TextStyle(color: Colors.grey)),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ChatGroupScreen()),
              );
            },
          ),
        ],
      ),
    );
  }
}
