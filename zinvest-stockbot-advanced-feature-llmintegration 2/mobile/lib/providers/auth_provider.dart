import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user.dart';
import '../services/api_service.dart';

class AuthState {
  final bool isLoggedIn;
  final User? user;
  final String? token;

  AuthState({this.isLoggedIn = false, this.user, this.token});

  AuthState copyWith({bool? isLoggedIn, User? user, String? token}) {
    return AuthState(
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      user: user ?? this.user,
      token: token ?? this.token,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(AuthState());

  Future<void> login(String email, String password) async {
    final response = await ApiService.login(email, password);
    if (response['access_token'] != null) {
      state = AuthState(
        isLoggedIn: true,
        token: response['access_token'],
        user: User(id: '1', email: email, fullName: 'User'),
      );
    }
  }

  Future<void> signup(String email, String password, String fullName) async {
    final response = await ApiService.signup(email, password, fullName);
    if (response['access_token'] != null) {
      state = AuthState(
        isLoggedIn: true,
        token: response['access_token'],
        user: User(id: '1', email: email, fullName: fullName),
      );
    }
  }

  void logout() {
    state = AuthState();
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier();
});
