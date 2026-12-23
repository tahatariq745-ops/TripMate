import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tripmate/auth/auth_controller.dart';
import 'package:tripmate/auth/google_provider_settings.dart';
import 'package:tripmate/auth/supabase_auth_repository.dart';
import 'package:tripmate/config/supabase_config.dart';
import 'package:tripmate/data/demo_store.dart';
import 'package:tripmate/screens/welcome.dart';
import 'package:tripmate/theme/app_theme.dart';

import 'm01_auth_ui_test.dart' show FormAuthRepository, showAuth;
import 'm01_repository_test.dart' show AdapterAuth, AdapterClient, sdkSession;

class GoogleFormRepository extends FormAuthRepository
    implements GoogleSignInRepository {
  int googleCalls = 0;
  Completer<void>? pendingGoogle;
  AuthFailure? googleFailure;
  @override
  Future<void> signInWithGoogle() async {
    googleCalls++;
    if (pendingGoogle != null) await pendingGoogle!.future;
    if (googleFailure != null) throw googleFailure!;
    // Launching or cancelling an external provider never creates a session.
  }

  void verifiedSession() {
    snapshot = const AuthSnapshot(
      user: TripMateUser(
        id: 'verified-google-id',
        email: 'traveller@example.com',
        name: 'Verified Traveller',
      ),
      sessionId: 'verified-google-session',
    );
    events.add(snapshot);
  }
}

class GoogleAdapterAuth extends AdapterAuth {
  OAuthProvider? lastProvider;
  Map<String, String>? lastQuery;
  Completer<void>? pendingUrl;
  Object? oauthFailure;
  @override
  Future<OAuthResponse> getOAuthSignInUrl({
    required OAuthProvider provider,
    String? redirectTo,
    String? scopes,
    Map<String, String>? queryParams,
  }) async {
    lastProvider = provider;
    lastRedirect = redirectTo;
    lastQuery = queryParams;
    if (pendingUrl != null) await pendingUrl!.future;
    if (oauthFailure != null) throw oauthFailure!;
    return OAuthResponse(
      provider: provider,
      url: 'https://accounts.example.invalid/oauth-test',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('web redirect keeps its origin without stale auth parameters or empty delimiters', () {
    final local = SupabaseConfig.browserRedirectUri(
      Uri.parse('http://localhost:8080/?code=old#access_token=old'),
    );
    expect(local.toString(), 'http://localhost:8080/');
    expect(local.hasQuery, isFalse);
    expect(local.hasFragment, isFalse);
    final hosted = SupabaseConfig.browserRedirectUri(
      Uri.parse('https://travel.example.org/callback?error=cancelled'),
    );
    expect(hosted.toString(), 'https://travel.example.org/');
  });

  group('Google capability and verified session boundary', () {
    test('email-only repositories expose no Google capability', () async {
      final repository = FormAuthRepository();
      final controller = AuthController(repository);
      addTearDown(() async {
        controller.dispose();
        await repository.events.close();
      });
      expect(controller.canSignInWithGoogle, isFalse);
      await expectLater(
        controller.signInWithGoogle(),
        throwsA(isA<AuthFailure>()),
      );
      expect(controller.isAuthenticated, isFalse);
      expect(repository.signInCalls, 0);
    });

    test('opening and cancelling Google do not sign in; only a verified session does', () async {
      final repository = GoogleFormRepository();
      final controller = AuthController(repository);
      addTearDown(() async {
        controller.dispose();
        await repository.events.close();
      });
      expect(controller.canSignInWithGoogle, isTrue);
      await controller.signInWithGoogle();
      expect(controller.isAuthenticated, isFalse);
      expect(controller.user, isNull);
      // The user can try again after closing the provider without a callback.
      await controller.signInWithGoogle();
      expect(repository.googleCalls, 2);
      expect(controller.isAuthenticated, isFalse);
      repository.verifiedSession();
      await Future<void>.delayed(Duration.zero);
      expect(controller.isAuthenticated, isTrue);
      expect(controller.user?.id, 'verified-google-id');
      expect(repository.signInCalls, 0);
      expect(repository.signUpCalls, 0);
    });

    test(
      'callback errors remain signed out and never expose raw details',
      () async {
        final repository = GoogleFormRepository();
        final controller = AuthController(repository);
        addTearDown(() async {
          controller.dispose();
          await repository.events.close();
        });
        await controller.signInWithGoogle();
        repository.events.addError(StateError('private callback diagnostic'));
        await Future<void>.delayed(Duration.zero);
        expect(controller.isAuthenticated, isFalse);
        expect(controller.sessionError, contains('Check your connection'));
        expect(controller.sessionError, isNot(contains('private callback')));
      },
    );
  });

  group('Public Google provider preflight', () {
    test(
      'reads true and false without asking for account credentials',
      () async {
        for (final enabled in [true, false]) {
          Uri? uri;
          Map<String, String>? headers;
          final settings = GoogleProviderSettings(
            projectUrl: 'https://project.example.test',
            publishableKey: 'sb_publishable_test',
            client: MockClient((request) async {
              uri = request.url;
              headers = request.headers;
              return http.Response('{"external":{"google":$enabled}}', 200);
            }),
          );
          expect(await settings.isGoogleEnabled(), enabled);
          expect(
            uri.toString(),
            'https://project.example.test/auth/v1/settings',
          );
          expect(headers?['apikey'], 'sb_publishable_test');
          expect(headers?.containsKey('authorization'), isFalse);
        }
      },
    );

    test(
      'network failure is recoverable and never misreported as disabled',
      () async {
        final settings = GoogleProviderSettings(
          client: MockClient((_) async {
            throw http.ClientException('private transport diagnostic');
          }),
        );
        await expectLater(
          settings.isGoogleEnabled(),
          throwsA(
            isA<AuthFailure>()
                .having((e) => e.code, 'code', 'network_error')
                .having(
                  (e) => e.message,
                  'message',
                  contains('sign in with email'),
                )
                .having(
                  (e) => e.message,
                  'message',
                  isNot(contains('private')),
                ),
          ),
        );
      },
    );

    test(
      'invalid settings and server failures produce retry guidance',
      () async {
        for (final response in [
          http.Response('not JSON', 200),
          http.Response('{"external":{}}', 200),
          http.Response('private response', 503),
        ]) {
          final settings = GoogleProviderSettings(
            client: MockClient((_) async => response),
          );
          await expectLater(
            settings.isGoogleEnabled(),
            throwsA(
              isA<AuthFailure>().having(
                (e) => e.message,
                'message',
                contains('retry'),
              ),
            ),
          );
        }
      },
    );
  });

  group('Supabase OAuth adapter uses the provider SDK', () {
    late GoogleAdapterAuth sdk;
    late SupabaseAuthRepository repository;
    late List<MethodCall> launches;
    var browserOpened = true;
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    setUp(() {
      sdk = GoogleAdapterAuth();
      repository = SupabaseAuthRepository(
        AdapterClient(sdk),
        emailRedirectTo: 'com.tripmate.app://login-callback/',
      );
      launches = [];
      browserOpened = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            launches.add(call);
            return browserOpened;
          });
    });
    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      await sdk.events.close();
    });

    test(
      'launch config uses Google, selected-account prompt and app callback',
      () async {
        repository = SupabaseAuthRepository(
          AdapterClient(sdk),
          emailRedirectTo: 'com.tripmate.app://login-callback/',
          googleAvailability: () async => true,
        );
        await repository.signInWithGoogle();
        expect(sdk.lastProvider, OAuthProvider.google);
        expect(sdk.lastRedirect, 'com.tripmate.app://login-callback/');
        expect(sdk.lastQuery, {'prompt': 'select_account'});
        expect(launches.where((call) => call.method == 'launch'), hasLength(1));
        final arguments = launches.single.arguments as Map;
        expect(arguments['url'], 'https://accounts.example.invalid/oauth-test');
        expect(arguments['useWebView'], isFalse);
        expect(arguments['useSafariVC'], isFalse);
        expect(repository.current.user, isNull);
        // A genuine SDK auth event supplies the identity; no fake user is made.
        final next = repository.changes.first;
        sdk.session = sdkSession('google-account');
        sdk.events.add(AuthState(AuthChangeEvent.signedIn, sdk.session));
        expect((await next).user?.id, 'google-account');
      },
    );

    test('disabled provider never launches the SDK or browser', () async {
      repository = SupabaseAuthRepository(
        AdapterClient(sdk),
        googleAvailability: () async => false,
      );
      await expectLater(
        repository.signInWithGoogle(),
        throwsA(
          isA<AuthFailure>()
              .having((e) => e.code, 'code', 'provider_disabled')
              .having(
                (e) => e.message,
                'message',
                contains('sign in with email'),
              ),
        ),
      );
      expect(sdk.lastProvider, isNull);
      expect(launches, isEmpty);
      expect(repository.current.user, isNull);
    });

    test(
      'unavailable provider check leaves email usable without launching OAuth',
      () async {
        repository = SupabaseAuthRepository(
          AdapterClient(sdk),
          googleAvailability: () async {
            throw const AuthFailure(
              'Check your connection and retry, or sign in with email.',
              code: 'network_error',
            );
          },
        );
        await expectLater(
          repository.signInWithGoogle(),
          throwsA(
            isA<AuthFailure>().having((e) => e.code, 'code', 'network_error'),
          ),
        );
        expect(sdk.lastProvider, isNull);
        expect(launches, isEmpty);
        await repository.signIn(
          email: 'email@example.com',
          password: 'Test123!',
        );
        expect(sdk.signInCalls, 1);
      },
    );

    test(
      'blocked launch and provider failure produce safe recoverable errors',
      () async {
        browserOpened = false;
        await expectLater(
          repository.signInWithGoogle(),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              contains('could not open'),
            ),
          ),
        );
        expect(repository.current.user, isNull);
        browserOpened = true;
        sdk.oauthFailure = const AuthException(
          'raw provider body secret=private',
          code: 'unrecognized_provider',
        );
        await expectLater(
          repository.signInWithGoogle(),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              isNot(contains('private')),
            ),
          ),
        );
        expect(repository.current.user, isNull);
      },
    );

    test(
      'a pending Google launch blocks overlapping password mutations',
      () async {
        sdk.pendingUrl = Completer<void>();
        final pending = repository.signInWithGoogle();
        await Future<void>.delayed(Duration.zero);
        await expectLater(
          repository.signIn(email: 'other@example.com', password: 'Test123!'),
          throwsA(
            isA<AuthFailure>().having((e) => e.code, 'code', 'request_pending'),
          ),
        );
        expect(sdk.signInCalls, 0);
        sdk.pendingUrl!.complete();
        await pending;
        expect(repository.current.user, isNull);
      },
    );
  });

  for (final signup in [false, true]) {
    testWidgets('Connected form is email-only (signup: $signup)', (
      tester,
    ) async {
      final repository = GoogleFormRepository();
      await showAuth(
        tester,
        repository,
        signup: signup,
        dark: true,
        size: const Size(320, 568),
        textScale: 1.3,
      );
      expect(find.byKey(const ValueKey('auth_google')), findsNothing);
      expect(find.text('Continue with Google'), findsNothing);
      expect(find.byKey(const ValueKey('auth_email')), findsOneWidget);
      expect(find.byKey(const ValueKey('auth_password')), findsOneWidget);
      expect(find.byKey(const ValueKey('auth_submit')), findsOneWidget);
      expect(repository.googleCalls, 0);
      expect(repository.current.user, isNull);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('Offline form has no Google preview', (tester) async {
    final store = DemoStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(),
        home: AuthForm(store: store, signup: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('auth_google')), findsNothing);
    expect(find.text('Google sign-in preview'), findsNothing);
    expect(find.byKey(const ValueKey('auth_email')), findsOneWidget);
    expect(store.isDemo, isTrue);
  });
}
