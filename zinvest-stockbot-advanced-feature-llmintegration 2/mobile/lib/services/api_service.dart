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

  // Example: call LLM endpoint
  static Future<Map<String, dynamic>> invokeLLM(String message, String context, String token, {String? groupId}) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/llm/invoke'),
      headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
      body: jsonEncode({
        'message': message,
        'context': context,
        'group_id': groupId,
      }),
    );
    return jsonDecode(response.body);
  }
}
