import 'package:flutter/services.dart';
import '../models/models.dart';

class AndroidBridge {
  static const _method = MethodChannel('com.autopa/bridge');
  static const _events = EventChannel('com.autopa/events');

  static Stream<Map<dynamic, dynamic>> get eventStream =>
      _events.receiveBroadcastStream().cast<Map<dynamic, dynamic>>();

  static Future<void> openNotificationSettings() =>
      _method.invokeMethod('openNotificationSettings');

  static Future<bool> isNotificationAccessGranted() async =>
      await _method.invokeMethod<bool>('isNotificationAccessGranted') ?? false;

  static Future<void> setMode(AssistantMode mode) =>
      _method.invokeMethod('setMode', {'mode': mode.value});

  static Future<AssistantMode> getMode() async {
    final val = await _method.invokeMethod<String>('getMode');
    return AssistantMode.fromString(val ?? 'normal');
  }

  static Future<List<ConversationThread>> getConversations() async {
    final raw = await _method.invokeMethod<List>('getConversations');
    return (raw ?? []).map((m) => ConversationThread.fromMap(m as Map)).toList();
  }

  static Future<void> setContactRule({
    required String threadKey,
    required bool isVip,
    required bool isMuted,
    required String style,
  }) =>
      _method.invokeMethod('setContactRule', {
        'threadKey': threadKey,
        'isVip': isVip,
        'isMuted': isMuted,
        'style': style,
      });

  static Future<AppStats> getStats() async {
    final raw = await _method.invokeMethod<Map>('getStats');
    return AppStats(
      repliedToday: (raw?['repliedToday'] as int?) ?? 0,
      importantToday: (raw?['importantToday'] as int?) ?? 0,
    );
  }

  static Future<void> startForegroundService() =>
      _method.invokeMethod('startForegroundService');

  static Future<String> getUserName() async =>
      await _method.invokeMethod<String>('getUserName') ?? 'Gopal';

  static Future<void> setUserName(String name) =>
      _method.invokeMethod('setUserName', {'name': name});

  static Future<void> setCustomModeText(String text) =>
      _method.invokeMethod('setCustomModeText', {'text': text});

  static Future<String> getCustomModeText() async =>
      await _method.invokeMethod<String>('getCustomModeText') ?? '';

  // ── Global ON/OFF ──────────────────────────────────────────────────────
  static Future<void> setEnabled(bool enabled) =>
      _method.invokeMethod('setEnabled', {'enabled': enabled});

  static Future<bool> isEnabled() async =>
      await _method.invokeMethod<bool>('isEnabled') ?? true;

  // ── Contact Whitelist ───────────────────────────────────────────────────
  static Future<List<AllowedContact>> getAllowedContacts() async {
    final raw = await _method.invokeMethod<List>('getAllowedContacts');
    return (raw ?? []).map((m) => AllowedContact.fromMap(m as Map)).toList();
  }

  static Future<void> addAllowedContact(String name) =>
      _method.invokeMethod('addAllowedContact', {'name': name});

  static Future<void> removeAllowedContact(String name) =>
      _method.invokeMethod('removeAllowedContact', {'name': name});

  // ── Phone Book ──────────────────────────────────────────────────────────
  static Future<List<Map<String, String>>> getPhoneContacts() async {
    final raw = await _method.invokeMethod<List>('getPhoneContacts');
    return (raw ?? []).map((m) {
      final map = m as Map;
      return {
        'name': map['name']?.toString() ?? '',
        'number': map['number']?.toString() ?? '',
      };
    }).toList();
  }

  // ── Gemma Model ─────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> getGemmaStatus() async {
    final raw = await _method.invokeMethod<Map>('getGemmaStatus');
    return {
      'isReady': raw?['isReady'] ?? false,
      'modelName': raw?['modelName']?.toString() ?? 'none',
      'status': raw?['status']?.toString() ?? 'Unknown',
    };
  }

  static Future<Map<String, dynamic>> pickModelFile() async {
    final raw = await _method.invokeMethod<Map>('pickModelFile');
    return {
      'success': raw?['success'] ?? false,
      'modelName': raw?['modelName']?.toString() ?? '',
      'status': raw?['status']?.toString() ?? '',
      'error': raw?['error']?.toString() ?? '',
    };
  }
}
