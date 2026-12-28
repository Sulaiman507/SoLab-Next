import 'dart:async';
import 'dart:io';

import '../../../l10n/app_localizations.dart';
// ignore: unused_import -- CI regenerates l10n from ARB (generate: true),
// shadowing the hand getters; local checkouts need the extension.
import '../../../l10n/app_localizations_display_errors.dart';
import '../network/url_target_guard.dart';

/// Central display policy for errors (Stage 7, U-3/U-4).
///
/// Two audiences, two texts:
/// - the MODEL keeps the English `message`/`error` exactly as produced
///   (model instructions are English by standing rule);
/// - the USER sees a short localized reason from here, with the raw
///   technical text kept only as [UserFacingError.details] behind a
///   Details action — never interpolated into an Arabic sentence.
/// Throw this when the message is already a localized user reason.
/// [userFacingError] passes it through instead of masking it as an
/// unexpected error (the old raw-interpolation behaviour accidentally
/// relied on StateError carrying localized text).
class UserFacingException implements Exception {
  const UserFacingException(this.message);
  final String message;
  @override
  String toString() => message;
}

class UserFacingError {
  const UserFacingError({required this.message, this.details});

  /// Short localized reason, safe to show inline.
  final String message;

  /// Raw technical detail for a Details dialog; null when [message]
  /// already says everything.
  final String? details;
}

/// Localized short reason for a caught error, plus raw detail.
UserFacingError userFacingError(Object error, AppLocalizations l10n) {
  final raw = error.toString().trim();
  final message = _shortReason(error, l10n);
  return UserFacingError(
    message: message,
    details: raw.isEmpty || raw == message ? null : raw,
  );
}

String _shortReason(Object error, AppLocalizations l10n) {
  if (error is UserFacingException) return error.message;
  if (error is UrlTargetGuardException) {
    return urlGuardDisplayMessage(error, l10n);
  }
  if (error is TimeoutException) return l10n.userErrorTimeout;
  if (error is SocketException || error is HttpException) {
    return l10n.userErrorNetwork;
  }
  if (error is FileSystemException) return l10n.userErrorFileAccess;
  if (error is FormatException) return l10n.userErrorInvalidData;
  // A StateError/ArgumentError message is developer prose, not a user
  // reason; it belongs in details, not inside a localized sentence.
  return l10n.userErrorUnexpected;
}

/// Localized display text for an SSRF-guard refusal (U-2). The guard
/// itself throws a coded exception with an English model message.
String urlGuardDisplayMessage(
  UrlTargetGuardException error,
  AppLocalizations l10n,
) {
  switch (error.code) {
    case UrlTargetGuardErrorCode.unsupportedScheme:
      return l10n.urlGuardUnsupportedScheme;
    case UrlTargetGuardErrorCode.missingHost:
      return l10n.urlGuardMissingHost;
    case UrlTargetGuardErrorCode.blockedHost:
      return l10n.urlGuardBlockedHost(error.host ?? '');
    case UrlTargetGuardErrorCode.unresolvableHost:
      return l10n.urlGuardUnresolvableHost(error.host ?? '');
    case UrlTargetGuardErrorCode.nonPublicAddress:
      return l10n.urlGuardNonPublicAddress(error.host ?? '');
    case UrlTargetGuardErrorCode.redirectDowngrade:
      return l10n.urlGuardRedirectDowngrade;
    case UrlTargetGuardErrorCode.tooManyRedirects:
      return l10n.workflowHttpTooManyRedirects(error.count ?? 0);
  }
}

final RegExp _arabicScript = RegExp(r'[\u0600-\u06FF]');

/// Display line for a failed tool step (U-3).
///
/// Preference: explicit `displayMessage` from the producer, then a
/// translated known `displayCode`/`error` code, then a known English
/// model message, then the message itself when it is already in the
/// user's script (Arabic tool prose is shown as-is), else a generic
/// localized failure — the raw English stays in the expanded detail
/// and in the model-facing `message`, untouched.
String? toolDisplayMessage({
  required AppLocalizations l10n,
  String? displayMessage,
  String? displayCode,
  String? errorCode,
  String? message,
}) {
  final explicit = displayMessage?.trim() ?? '';
  if (explicit.isNotEmpty) return explicit.split('\n').first.trim();
  final byCode =
      _displayForCode(displayCode, l10n) ?? _displayForCode(errorCode, l10n);
  if (byCode != null) return byCode;
  final text = message?.trim() ?? '';
  if (text.isNotEmpty) {
    final known = _displayForKnownMessage(text, l10n);
    if (known != null) return known;
    if (_arabicScript.hasMatch(text)) return text.split('\n').first.trim();
    // Chinese prose from older producers is not user display text in an
    // Arabic/English UI either; keep it for the detail view only.
    if (!l10n.localeName.startsWith('zh')) return l10n.toolDisplayFailed;
    return text.split('\n').first.trim();
  }
  final code = (errorCode ?? '').trim();
  if (code.isNotEmpty) return l10n.toolDisplayFailed;
  return null;
}

String? _displayForCode(String? code, AppLocalizations l10n) {
  switch ((code ?? '').trim()) {
    case 'approval_denied':
    case 'user_denied':
      return l10n.toolDisplayDenied;
    case 'approval_unavailable':
      return l10n.toolDisplayApprovalUnavailable;
    case 'ask_user_cancelled':
      return l10n.toolDisplayAskCancelled;
    case 'subagent_aborted':
    case 'subagent_cancelled':
      return l10n.toolDisplaySubagentAborted;
    case 'memory_empty':
    case 'invalid_memory_content':
    case 'empty_memory_content':
      return l10n.toolDisplayMemoryEmpty;
    case 'cancelled':
    case 'interrupted':
      return l10n.toolDisplayCancelled;
    default:
      return null;
  }
}

String? _displayForKnownMessage(String message, AppLocalizations l10n) {
  if (message.startsWith('User denied the tool call')) {
    return l10n.toolDisplayDenied;
  }
  if (message.startsWith('Ask user request was cancelled')) {
    return l10n.toolDisplayAskCancelled;
  }
  if (message.startsWith('The user aborted this subagent run')) {
    return l10n.toolDisplaySubagentAborted;
  }
  if (message.startsWith('Memory content must not be empty')) {
    return l10n.toolDisplayMemoryEmpty;
  }
  return null;
}
