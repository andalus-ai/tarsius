import 'dart:convert';

import 'package:http/http.dart' as http;

import 'incident.dart';

/// Delivery target for incident lifecycle events.
abstract interface class NotificationChannel {
  String get name;
  Future<void> notify(IncidentEvent event);
}

/// Calls [onEvent] in-process (toasts, logs, host-app integration).
class CallbackChannel implements NotificationChannel {
  CallbackChannel(this.name, this.onEvent);

  @override
  final String name;
  final void Function(IncidentEvent event) onEvent;

  @override
  Future<void> notify(IncidentEvent event) async => onEvent(event);
}

/// POSTs `{event, at, incident}` JSON to [url] (Slack-style gateways, PagerDuty
/// bridges, your own API). Only `opened` and `resolved` are sent unless
/// [includeAcknowledgements] is true.
class WebhookChannel implements NotificationChannel {
  WebhookChannel({
    required this.name,
    required this.url,
    this.headers = const {},
    this.includeAcknowledgements = false,
    http.Client? client,
  }) : _client = client ?? http.Client();

  @override
  final String name;
  final Uri url;
  final Map<String, String> headers;
  final bool includeAcknowledgements;
  final http.Client _client;

  @override
  Future<void> notify(IncidentEvent event) async {
    if (event.type == IncidentEventType.acknowledged && !includeAcknowledgements) return;
    final res = await _client
        .post(url,
            headers: {'Content-Type': 'application/json', ...headers},
            body: jsonEncode(event.toJson()))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('$name: HTTP ${res.statusCode}');
    }
  }
}
