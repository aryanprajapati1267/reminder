class HistoryItem {
  final String reminderId;
  final String userId;
  final String title;
  final String description;
  final String category;
  final String priority;
  final String repeat;
  final String scheduledAt;
  final String? completedAt;
  final String status; // 'completed' | 'missed'

  HistoryItem({
    required this.reminderId,
    this.userId = '',
    required this.title,
    this.description = '',
    this.category = 'Personal',
    this.priority = 'Medium',
    this.repeat = 'None',
    required this.scheduledAt,
    this.completedAt,
    required this.status,
  });

  bool get isCompleted => status.toLowerCase() == 'completed';
  bool get isMissed => status.toLowerCase() == 'missed';

  Map<String, dynamic> toMap() {
    return {
      'reminderId': reminderId,
      'userId': userId,
      'title': title,
      'description': description,
      'category': category,
      'priority': priority,
      'repeat': repeat,
      'scheduledAt': scheduledAt,
      'completedAt': completedAt,
      'status': status,
    };
  }

  factory HistoryItem.fromMap(Map<String, dynamic> map) {
    return HistoryItem(
      reminderId: (map['reminderId'] ?? map['id'] ?? map['ReminderID'] ?? '').toString(),
      userId: (map['userId'] ?? map['UserID'] ?? map['userid'] ?? '').toString(),
      title: (map['title'] ?? map['Title'] ?? '').toString(),
      description: (map['description'] ?? map['Description'] ?? '').toString(),
      category: (map['category'] ?? map['Category'] ?? 'Personal').toString(),
      priority: (map['priority'] ?? map['Priority'] ?? 'Medium').toString(),
      repeat: (map['repeat'] ?? map['Repeat'] ?? 'None').toString(),
      scheduledAt: (map['scheduledAt'] ?? '').toString(),
      completedAt: map['completedAt']?.toString(),
      status: (map['status'] ?? map['Status'] ?? 'completed').toString().toLowerCase(),
    );
  }

  HistoryItem copyWith({
    String? reminderId,
    String? userId,
    String? title,
    String? description,
    String? category,
    String? priority,
    String? repeat,
    String? scheduledAt,
    String? completedAt,
    String? status,
  }) {
    return HistoryItem(
      reminderId: reminderId ?? this.reminderId,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      repeat: repeat ?? this.repeat,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      completedAt: completedAt ?? this.completedAt,
      status: status ?? this.status,
    );
  }
}
