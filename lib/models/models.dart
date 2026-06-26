// Data models for AutoPA Flutter UI

class ConversationThread {
  final String threadKey;
  final String sender;
  final String packageName;
  final String lastMessage;
  final int lastTimestamp;
  final String importance;
  final int autoReplied;
  final bool isVip;
  final bool isMuted;
  final String style;

  const ConversationThread({
    required this.threadKey,
    required this.sender,
    required this.packageName,
    required this.lastMessage,
    required this.lastTimestamp,
    required this.importance,
    required this.autoReplied,
    required this.isVip,
    required this.isMuted,
    required this.style,
  });

  factory ConversationThread.fromMap(Map<dynamic, dynamic> map) {
    return ConversationThread(
      threadKey: map['threadKey'] as String? ?? '',
      sender: map['sender'] as String? ?? 'Unknown',
      packageName: map['packageName'] as String? ?? '',
      lastMessage: map['lastMessage'] as String? ?? '',
      lastTimestamp: (map['lastTimestamp'] as int?) ?? 0,
      importance: map['importance'] as String? ?? 'CASUAL',
      autoReplied: (map['autoReplied'] as int?) ?? 0,
      isVip: map['isVip'] as bool? ?? false,
      isMuted: map['isMuted'] as bool? ?? false,
      style: map['style'] as String? ?? 'friendly',
    );
  }

  ConversationThread copyWith({
    bool? isVip,
    bool? isMuted,
    String? style,
    String? lastMessage,
    int? lastTimestamp,
    String? importance,
    int? autoReplied,
  }) {
    return ConversationThread(
      threadKey: threadKey,
      sender: sender,
      packageName: packageName,
      lastMessage: lastMessage ?? this.lastMessage,
      lastTimestamp: lastTimestamp ?? this.lastTimestamp,
      importance: importance ?? this.importance,
      autoReplied: autoReplied ?? this.autoReplied,
      isVip: isVip ?? this.isVip,
      isMuted: isMuted ?? this.isMuted,
      style: style ?? this.style,
    );
  }
}

class AppStats {
  final int repliedToday;
  final int importantToday;
  const AppStats({required this.repliedToday, required this.importantToday});
  factory AppStats.empty() => const AppStats(repliedToday: 0, importantToday: 0);
}

enum AssistantMode {
  normal('normal', 'Normal', '🟢'),
  busy('busy', 'Busy', '🔴'),
  sleeping('sleeping', 'Sleeping', '🌙'),
  driving('driving', 'Driving', '🚗'),
  custom('custom', 'Custom', '✏️');

  final String value;
  final String label;
  final String emoji;
  const AssistantMode(this.value, this.label, this.emoji);

  static AssistantMode fromString(String val) =>
      AssistantMode.values.firstWhere((m) => m.value == val, orElse: () => AssistantMode.normal);
}

class AllowedContact {
  final int id;
  final String name;
  const AllowedContact({required this.id, required this.name});

  factory AllowedContact.fromMap(Map<dynamic, dynamic> map) => AllowedContact(
        id: (map['id'] as int?) ?? 0,
        name: map['name'] as String? ?? '',
      );
}
