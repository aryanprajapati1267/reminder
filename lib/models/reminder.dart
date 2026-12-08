import 'package:json_annotation/json_annotation.dart';

part 'reminder.g.dart';

@JsonSerializable()
class Reminder {
  final String id;
  final String userId;
  final String title;
  final String description;
  final String date;
  final String time;
  final String category;
  final String priority;
  final String repeat;
  final bool completed;
  final String createdAt;
  final String updatedAt;

  Reminder({
    required this.id,
    required this.userId,
    required this.title,
    required this.description,
    required this.date,
    required this.time,
    required this.category,
    required this.priority,
    this.repeat = 'None',
    required this.completed,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Reminder.fromJson(Map<String, dynamic> json) {
    final sanitized = Map<String, dynamic>.from(json);
    final status = (sanitized['status'] ?? sanitized['Status'] ?? '').toString().toLowerCase();
    if (sanitized['completed'] is String) {
      sanitized['completed'] = sanitized['completed'].toString().toLowerCase() == 'true';
    } else if (sanitized['completed'] is num) {
      sanitized['completed'] = sanitized['completed'] == 1;
    } else if (sanitized['completed'] == null) {
      sanitized['completed'] = status == 'completed' || status == 'done';
    }
    sanitized['id'] = (sanitized['id'] ?? sanitized['ReminderID'] ?? sanitized['reminderId'] ?? '').toString();
    sanitized['userId'] = (sanitized['userId'] ?? sanitized['UserID'] ?? '').toString();
    sanitized['title'] = (sanitized['title'] ?? sanitized['Title'] ?? '').toString();
    sanitized['description'] = (sanitized['description'] ?? sanitized['Description'] ?? '').toString();
    sanitized['date'] = (sanitized['date'] ?? sanitized['Date'] ?? '').toString();
    sanitized['time'] = (sanitized['time'] ?? sanitized['Time'] ?? '').toString();
    sanitized['category'] = (sanitized['category'] ?? sanitized['Category'] ?? 'Personal').toString();
    sanitized['priority'] = (sanitized['priority'] ?? sanitized['Priority'] ?? 'Medium').toString();
    sanitized['repeat'] = (sanitized['repeat'] ?? sanitized['Repeat'] ?? 'None').toString();
    sanitized['createdAt'] = (sanitized['createdAt'] ?? sanitized['CreatedAt'] ?? '').toString();
    sanitized['updatedAt'] = (sanitized['updatedAt'] ?? sanitized['UpdatedAt'] ?? '').toString();
    return _$ReminderFromJson(sanitized);
  }

  Map<String, dynamic> toJson() => _$ReminderToJson(this);
}