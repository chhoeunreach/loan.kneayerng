import 'package:flutter/material.dart';

const String staffAccessPin = '1111';

Future<bool> verifyStaffPin(
  BuildContext context, {
  String title = 'Verify PIN',
  String message = 'Enter PIN to continue',
}) async {
  final controller = TextEditingController();
  final allowed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        obscureText: true,
        keyboardType: TextInputType.number,
        maxLength: 4,
        decoration: InputDecoration(
          labelText: message,
          counterText: '',
        ),
        onSubmitted: (_) =>
            Navigator.of(context).pop(controller.text.trim() == staffAccessPin),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context)
              .pop(controller.text.trim() == staffAccessPin),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
  controller.dispose();

  if (!context.mounted) return false;
  if (allowed == true) return true;
  if (allowed == false) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: const Text('Incorrect PIN'),
        ),
      );
  }
  return false;
}
