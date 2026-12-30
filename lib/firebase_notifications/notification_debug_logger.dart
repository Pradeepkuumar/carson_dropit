import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

class NotificationDebugLogger {
  static const String _tag = 'NOTIFICATION_DEBUG';

  static void logReceived(
    RemoteMessage message, {
    required String source,
  }) {
    final data = message.data;
    final notificationId = _firstAvailable(data, const [
      'notification_id',
      'notificationId',
      'notification-id',
      'id',
    ]);
    final notificationType = _firstAvailable(data, const [
      'type',
      'notification_type',
      'notificationType',
    ]);
    final title = message.notification?.title ?? data['title'];
    final body = message.notification?.body ?? data['body'];
    final dataLines = data.entries.map(
      (entry) => '${entry.key}: ${_formatValue(entry.value)}',
    );
    final completePayload = const JsonEncoder.withIndent('  ').convert(
      message.toMap(),
    );

    final lines = <String>[
      '========== NOTIFICATION RECEIVED ==========',
      'Source: $source',
      'Title: ${_display(title)}',
      'Body: ${_display(body)}',
      'Message ID: ${_display(message.messageId)}',
      'Notification ID: ${_display(notificationId)}',
      'Notification Type: ${_display(notificationType)}',
      '',
      '========== DATA PAYLOAD ==========',
      if (data.isEmpty) 'No data payload provided.' else ...dataLines,
      '',
      '========== COMPLETE PAYLOAD ==========',
      completePayload,
      '==========================================',
    ];

    final output = lines
        .expand((line) => line.split('\n'))
        .map((line) => '$_tag | $line')
        .join('\n');
    debugPrint(output, wrapWidth: 1024);
  }

  static dynamic _firstAvailable(
    Map<String, dynamic> data,
    List<String> keys,
  ) {
    for (final key in keys) {
      final value = data[key];
      if (value != null && value.toString().isNotEmpty) return value;
    }
    return null;
  }

  static String _display(dynamic value) {
    if (value == null || value.toString().isEmpty) return 'Not provided';
    return value.toString();
  }

  static String _formatValue(dynamic value) {
    if (value == null) return 'null';
    return value is String ? value : jsonEncode(value);
  }
}
