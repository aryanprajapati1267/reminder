// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reminder.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Reminder _$ReminderFromJson(Map<String, dynamic> json) => Reminder(
  id: json['id'] as String,
  userId: json['userId'] as String,
  title: json['title'] as String,
  description: json['description'] as String,
  date: json['date'] as String,
  time: json['time'] as String,
  category: json['category'] as String,
  priority: json['priority'] as String,
  repeat: (json['repeat'] as String?) ?? 'None',
  completed: json['completed'] as bool,
  createdAt: json['createdAt'] as String,
  updatedAt: json['updatedAt'] as String,
);

Map<String, dynamic> _$ReminderToJson(Reminder instance) => <String, dynamic>{
  'id': instance.id,
  'userId': instance.userId,
  'title': instance.title,
  'description': instance.description,
  'date': instance.date,
  'time': instance.time,
  'category': instance.category,
  'priority': instance.priority,
  'repeat': instance.repeat,
  'completed': instance.completed,
  'createdAt': instance.createdAt,
  'updatedAt': instance.updatedAt,
};
