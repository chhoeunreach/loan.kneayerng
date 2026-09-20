import 'package:flutter/material.dart';

import 'chat_inbox_screen.dart';

class CustomerChatInboxScreen extends StatefulWidget {
  const CustomerChatInboxScreen({super.key});

  @override
  State<CustomerChatInboxScreen> createState() => _CustomerChatInboxScreenState();
}

class _CustomerChatInboxScreenState extends State<CustomerChatInboxScreen> {
  @override
  Widget build(BuildContext context) {
    return const ChatInboxScreen(isCustomer: true);
  }
}
