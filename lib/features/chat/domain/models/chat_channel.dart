enum ChatChannel {
  live,
  telegram,
}

extension ChatChannelX on ChatChannel {
  String get label => switch (this) {
        ChatChannel.live => 'Live',
        ChatChannel.telegram => 'Telegram',
      };

  bool get isTelegram => this == ChatChannel.telegram;
}
