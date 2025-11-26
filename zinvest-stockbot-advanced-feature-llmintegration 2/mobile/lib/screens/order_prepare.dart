import 'package:flutter/material.dart';
import 'order_confirm.dart';

class OrderPrepareScreen extends StatelessWidget {
  const OrderPrepareScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Prepare Order')),
      body: Center(
        child: ElevatedButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OrderConfirmScreen())),
          child: const Text('Confirm Order'),
        ),
      ),
    );
  }
}
