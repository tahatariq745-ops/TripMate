import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/supabase_config.dart';
import 'auth_repository.dart';

/// Reads the public auth settings only. It never signs in, changes settings,
/// sends an email, or uses an administrator credential.
class GoogleProviderSettings {
  GoogleProviderSettings({
    String? projectUrl,
    String? publishableKey,
    this.client,
  }) : _url = Uri.parse(projectUrl ?? SupabaseConfig.url)
           .resolve('/auth/v1/settings'),
       _publishableKey = publishableKey ?? SupabaseConfig.publishableKey;

  final Uri _url;
  final String _publishableKey;
  final http.Client? client;

  /// Runs only when the Google button is tapped, never during app startup.
  /// An unavailable check gives a retry message rather than claiming a provider
  /// is disabled or creating a fake authenticated session.
  Future<bool> isGoogleEnabled() async {
    final transport = client ?? http.Client();
    try {
      final response = await transport
          .get(_url, headers: {'apikey': _publishableKey})
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) throw const FormatException();
      final settings = jsonDecode(response.body);
      if (settings is! Map) throw const FormatException();
      final external = settings['external'];
      if (external is! Map) throw const FormatException();
      final enabled = external['google'];
      if (enabled is! bool) throw const FormatException();
      return enabled;
    } catch (_) {
      throw const AuthFailure(
        'Google sign-in could not be checked. Check your connection and retry, or sign in with email.',
        code: 'network_error',
      );
    } finally {
      if (client == null) transport.close();
    }
  }
}
