import 'package:flutter/material.dart';

import 'chat_inbox_screen.dart';

class StaffChatInboxScreen extends StatelessWidget {
  const StaffChatInboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ChatInboxScreen(isCustomer: false);
  }
}

