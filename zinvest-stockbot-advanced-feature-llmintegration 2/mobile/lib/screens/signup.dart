import 'package:flutter/material.dart';
import 'home_screen.dart'; // updated import

class SignupScreen extends StatelessWidget {
  const SignupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const HomeScreen()), // NOT const if needed
            );
          },
          child: const Text('Signup'),
        ),
      ),
    );
  }
}
