import 'package:flutter/foundation.dart';

/// Public client configuration, not an administrator/service-role credential.
/// Overrides are optional; the defaults point to the existing TripMate project.
abstract final class SupabaseConfig {
  static const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://bdexwvyxjjqmgzbclwgp.supabase.co',
  );
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_lbHiwAZ1DimLm0OzOTc_Hg_jjAhPS80',
  );
  static const _redirectOverride = String.fromEnvironment(
    'AUTH_EMAIL_REDIRECT',
  );

  /// Keep the callback origin/port, but never carry an earlier auth code,
  /// fragment token, path or user-info into a new sign-in request.
  static Uri browserRedirectUri(Uri location) => Uri(
    scheme: location.scheme,
    host: location.host,
    port: location.hasPort ? location.port : null,
    path: '/',
  );
  static String get emailRedirect => _redirectOverride.isNotEmpty
      ? _redirectOverride
      : kIsWeb
      ? browserRedirectUri(Uri.base).toString()
      : 'com.tripmate.app://login-callback/';
}
