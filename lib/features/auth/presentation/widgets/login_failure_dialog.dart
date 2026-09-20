import 'package:flutter/material.dart';

Future<void> showLoginFailureDialog(
  BuildContext context, {
  required String message,
}) {
  final text = message.trim().isEmpty ? 'Login failed' : message.trim();

  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: Icon(Icons.error_outline, color: Colors.red.shade700),
      title: const Text('Login failed'),
      content: Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
