class Message {
  final String id;
  final String senderId;
  final String text;
  final DateTime timestamp;

  Message({required this.id, required this.senderId, required this.text, required this.timestamp});

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'],
      senderId: json['sender_id'],
      text: json['text'],
      timestamp: DateTime.parse(json['timestamp']),
    );
  }
}
