import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/raw_sms.dart';
import '../models/transaction.dart';

/// Platform bridge connecting Flutter to:
/// - **Android**: native Kotlin `SmsBridge` reading `content://sms/inbox` and
///   receiving live `SMS_RECEIVED` broadcasts via MethodChannel + EventChannel.
/// - **iOS**: native Swift deep-link bridge accepting
///   `paisapulse://ingest?body=...&sender=...&ts=...` URLs triggered by Apple
///   Shortcuts Automation (since iOS blocks direct SMS inbox reading).
class SmsBridge {
  SmsBridge();

  static const _smsChannel = MethodChannel('com.sharang.paisapulse/sms');
  static const _smsStream = EventChannel('com.sharang.paisapulse/sms_stream');
  static const _deepLinkChannel =
      MethodChannel('com.sharang.paisapulse/deeplink');
  static const _deepLinkStream =
      EventChannel('com.sharang.paisapulse/deeplink_stream');

  static const String iosShortcutTemplateUrl =
      'paisapulse://ingest?sender=Shortcut&body=';

  bool get supportsDirectSmsRead =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get isIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<bool> hasSmsPermission() async {
    if (!supportsDirectSmsRead) return false;
    try {
      final result = await _smsChannel.invokeMethod<bool>('hasPermission');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestSmsPermission() async {
    if (!supportsDirectSmsRead) return false;
    try {
      final result = await _smsChannel.invokeMethod<bool>('requestPermission');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<List<RawSmsMessage>> readInboxMessages({
    DateTime? since,
    int limit = 500,
  }) async {
    if (!supportsDirectSmsRead) return const [];
    try {
      final list = await _smsChannel.invokeListMethod<Map<dynamic, dynamic>>(
        'readSmsInbox',
        {
          'sinceMs': since?.millisecondsSinceEpoch ?? 0,
          'limit': limit,
        },
      );
      if (list == null) return const [];
      return list
          .map((m) => _mapToRawSms(m, TransactionSource.smsAndroid))
          .whereType<RawSmsMessage>()
          .toList();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// Drains any SMS messages received in background while the app was paused.
  Future<List<RawSmsMessage>> consumePendingIncomingSms() async {
    if (!supportsDirectSmsRead) return const [];
    try {
      final list = await _smsChannel.invokeListMethod<Map<dynamic, dynamic>>(
        'consumePendingSms',
      );
      if (list == null) return const [];
      return list
          .map((m) => _mapToRawSms(m, TransactionSource.smsAndroid))
          .whereType<RawSmsMessage>()
          .toList();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  Stream<RawSmsMessage> liveSmsStream() {
    if (!supportsDirectSmsRead) return const Stream.empty();
    return _smsStream.receiveBroadcastStream().map((event) {
      if (event is Map) {
        return _mapToRawSms(event, TransactionSource.smsAndroid);
      }
      return null;
    }).where((m) => m != null).cast<RawSmsMessage>();
  }

  /// Reads an initial deep link (e.g., iOS Shortcut opening the app cold).
  Future<RawSmsMessage?> getInitialDeepLinkSms() async {
    if (kIsWeb) return null;
    try {
      final link = await _deepLinkChannel.invokeMethod<String>('getInitialLink');
      if (link == null || link.isEmpty) return null;
      return parseDeepLinkUri(link);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Stream<RawSmsMessage> deepLinkSmsStream() {
    if (kIsWeb) return const Stream.empty();
    return _deepLinkStream.receiveBroadcastStream().map((event) {
      if (event is String) return parseDeepLinkUri(event);
      return null;
    }).where((m) => m != null).cast<RawSmsMessage>();
  }

  /// Parses `paisapulse://ingest?body=...&sender=...&ts=...` into a [RawSmsMessage].
  RawSmsMessage? parseDeepLinkUri(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return null;
    if (uri.scheme.toLowerCase() != 'paisapulse') return null;
    if (uri.host.toLowerCase() != 'ingest') return null;

    final body = uri.queryParameters['body']?.trim() ?? '';
    if (body.isEmpty) return null;

    final sender = uri.queryParameters['sender']?.trim();
    final tsRaw = uri.queryParameters['ts'];
    final tsMs = tsRaw != null ? int.tryParse(tsRaw) : null;
    final timestamp = tsMs != null
        ? DateTime.fromMillisecondsSinceEpoch(tsMs)
        : DateTime.now();

    return RawSmsMessage(
      sender: (sender == null || sender.isEmpty) ? 'SHORTCUT' : sender,
      body: body,
      timestamp: timestamp,
      source: isIos
          ? TransactionSource.smsIosShortcut
          : TransactionSource.smsPaste,
    );
  }

  RawSmsMessage? _mapToRawSms(
    Map<dynamic, dynamic> map,
    TransactionSource source,
  ) {
    final body = map['body']?.toString() ?? '';
    if (body.trim().isEmpty) return null;
    final sender = map['sender']?.toString() ?? 'UNKNOWN';
    final dateMs = (map['timestamp'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    return RawSmsMessage(
      sender: sender,
      body: body,
      timestamp: DateTime.fromMillisecondsSinceEpoch(dateMs),
      source: source,
    );
  }
}
