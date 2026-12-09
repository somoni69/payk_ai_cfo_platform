import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

typedef AppErrorSink =
    FutureOr<void> Function(
      Object error,
      StackTrace stackTrace,
      String context,
    );

/// Privacy-aware entry point for crash reporting.
///
/// Install a production sink (Crashlytics / company telemetry) during bootstrap,
/// or call [installDefaultSinks] for debug logging + an in-memory ring buffer
/// usable by support tooling without shipping PII.
final class AppErrorReporter {
  AppErrorReporter._();

  static AppErrorSink? _sink;
  static final List<AppErrorSink> _extraSinks = [];
  static const int _bufferLimit = 40;
  static final ListQueue<_BufferedError> _recent = ListQueue<_BufferedError>();

  /// Most recent sanitized events (newest last). Safe for diagnostics UI.
  static List<Map<String, String>> get recentEvents =>
      _recent.map((e) => e.toMap()).toList(growable: false);

  static void installSink(AppErrorSink sink) {
    _sink = sink;
  }

  /// Adds a sink without replacing the default/debug sink.
  static void addSink(AppErrorSink sink) {
    _extraSinks.add(sink);
  }

  /// Debug: print to console. Always: keep a small in-memory buffer.
  /// Release: no console noise; buffer only unless a custom sink is installed.
  static void installDefaultSinks() {
    installSink((error, stackTrace, context) {
      final message = error is _SanitizedError
          ? error.message
          : _sanitize('$error');
      _bufferSanitized(message, stackTrace, context);
      if (kDebugMode) {
        debugPrint('[AppErrorReporter:$context] $message');
      }
    });
  }

  static void _buffer(Object error, StackTrace stackTrace, String context) {
    _bufferSanitized(_sanitize('$error'), stackTrace, context);
  }

  static void _bufferSanitized(
    String sanitizedMessage,
    StackTrace stackTrace,
    String context,
  ) {
    _recent.addLast(
      _BufferedError(
        context: context,
        message: sanitizedMessage,
        // Never store full stacks with potential tokens in long-lived memory.
        stackHint: _sanitize(
          stackTrace.toString().split('\n').take(4).join(' | '),
        ),
        at: DateTime.now().toUtc(),
      ),
    );
    while (_recent.length > _bufferLimit) {
      _recent.removeFirst();
    }
  }

  static final RegExp _bearerRe = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );
  static final RegExp _jwtRe = RegExp(
    r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+',
  );
  static final RegExp _passwordRe = RegExp(
    r'("?(?:password|pass|client_secret|token_secret)"?\s*[:=]\s*)"?[^",}\s]+"?',
    caseSensitive: false,
  );
  static final RegExp _otpRe = RegExp(
    r'("?(?:code|otp|sms_code|pin|two_factor_code)"?\s*[:=]\s*)"?\d{4,8}"?',
    caseSensitive: false,
  );
  static final RegExp _tokenFieldRe = RegExp(
    r'("?(?:refresh_token|access_token|apiKey|api_key|secret)"?\s*[:=]\s*)"[^"]+"',
    caseSensitive: false,
  );
  static final RegExp _cardRe = RegExp(r'\b(?:\d[ -]*?){13,19}\b');
  static final RegExp _queryTokenRe = RegExp(
    r'([?&](?:token|access_token|refresh_token|api_key)=)[^&\s]+',
    caseSensitive: false,
  );
  static final RegExp _unquotedTokenRe = RegExp(
    r'\b(token|access_token|refresh_token|api_key)\s*=\s*[^\s&,;]+',
    caseSensitive: false,
  );
  static final RegExp _emailRe = RegExp(
    r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b',
  );
  static final RegExp _phoneRe = RegExp(
    r'("?(?:phone|tel)"?\s*[:=]\s*"?)\+?\d[\d\s()-]{7,}\d',
    caseSensitive: false,
  );

  /// Strips JWT-like blobs, Authorization headers, OTP codes, PINs, tokens,
  /// passwords, and payment card numbers from free-form text.
  static String _sanitize(String raw) {
    var text = raw;
    text = text.replaceAll(_bearerRe, 'Bearer <redacted>');
    text = text.replaceAll(_jwtRe, '<jwt-redacted>');
    text = text.replaceAllMapped(_passwordRe, (m) => '${m[1]}"<redacted_pwd>"');
    text = text.replaceAllMapped(_otpRe, (m) => '${m[1]}"<redacted_code>"');
    text = text.replaceAllMapped(
      _tokenFieldRe,
      (m) => '${m[1]}"<redacted_token>"',
    );
    text = text.replaceAll(_cardRe, '<card-redacted>');
    text = text.replaceAllMapped(_queryTokenRe, (m) => '${m[1]}<redacted>');
    text = text.replaceAllMapped(_unquotedTokenRe, (m) => '${m[1]}=<redacted>');
    text = text.replaceAll(_emailRe, '<email-redacted>');
    text = text.replaceAllMapped(_phoneRe, (m) => '${m[1]}<phone-redacted>');
    return text;
  }

  /// Optional data failed (a helper list, a counter); the screen still works.
  /// Fire-and-forget so callers stay synchronous.
  static void reportOptional(
    Object error,
    StackTrace stackTrace, {
    required String context,
  }) {
    unawaited(capture(error, stackTrace, context: context));
  }

  static Future<void> capture(
    Object error,
    StackTrace stackTrace, {
    required String context,
  }) async {
    final sinks = <AppErrorSink>[?_sink, ..._extraSinks];
    if (sinks.isEmpty) {
      _buffer(error, stackTrace, context);
      return;
    }

    final safeError = _SanitizedError(_sanitize('$error'));
    final safeStack = StackTrace.fromString(_sanitize(stackTrace.toString()));
    for (final target in sinks) {
      try {
        // Custom sinks (Crashlytics/Sentry/file) never receive raw tokens/PII.
        await target(safeError, safeStack, context);
      } catch (_) {
        // Telemetry must never crash or block the application.
      }
    }
  }

  static Future<void> captureFlutterError(FlutterErrorDetails details) {
    return capture(
      details.exception,
      details.stack ?? StackTrace.current,
      context: details.context?.toDescription() ?? 'flutter-framework',
    );
  }
}

class _SanitizedError implements Exception {
  const _SanitizedError(this.message);

  final String message;

  @override
  String toString() => message;
}

class _BufferedError {
  _BufferedError({
    required this.context,
    required this.message,
    required this.stackHint,
    required this.at,
  });

  final String context;
  final String message;
  final String stackHint;
  final DateTime at;

  Map<String, String> toMap() => {
    'context': context,
    'message': message,
    'stackHint': stackHint,
    'at': at.toIso8601String(),
  };
}
