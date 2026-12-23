import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/auth_controller.dart';
import 'auth/password_recovery_state.dart';
import 'auth/supabase_auth_repository.dart';
import 'config/supabase_config.dart';
import 'data/demo_store.dart';
import 'data/cloud_repository.dart';
import 'data/travel_cache.dart';
import 'data/travel_sync.dart';
import 'services/notification_service.dart';
import 'models/travel.dart';
import 'screens/dashboard.dart';
import 'screens/auth_recovery.dart';
import 'screens/admin.dart';
import 'screens/explore.dart';
import 'screens/trip_form.dart';
import 'screens/trip_workspace.dart';
import 'screens/welcome.dart';
import 'theme/app_theme.dart';
import 'widgets/common.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TripMateBootstrap());
}

/// Initializes Supabase once and shows a retry screen if local startup fails.
class TripMateBootstrap extends StatefulWidget {
  const TripMateBootstrap({super.key});

  @override
  State<TripMateBootstrap> createState() => _TripMateBootstrapState();
}

class _TripMateBootstrapState extends State<TripMateBootstrap> {
  AuthController? auth;
  TravelCloudRepository? travelRepository;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    initialize();
  }

  Future<void> initialize() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    StreamSubscription<AuthState>? earlyAuthEvents;
    try {
      final recovery = PasswordRecoveryState(
        storage: SharedPreferencesGotrueAsyncStorage(),
        storageKey:
            'tripmate_${Uri.parse(SupabaseConfig.url).host}_recovery_v1',
      );
      await recovery.load();
      // The SDK handles the initial web callback before initialize() returns.
      // Retain only this boolean so an early callback error is not lost.
      final initialUri = Uri.base;
      final recoveryLink = initialUri.queryParameters['flow'] == 'recovery';
      bool callbackFailed = false;
      final hadAuthCallback =
          initialUri.queryParameters.keys.any(
            const {'code', 'error', 'error_code', 'access_token'}.contains,
          ) ||
          RegExp(r'(^|[?&])(code|error|error_code|access_token)=')
              .hasMatch(initialUri.fragment);
      final initializing = Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.publishableKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          persistSession: true,
          autoRefreshToken: true,
          detectSessionInUri: true,
        ),
        debug: false,
      );
      // In stable 2.x the client is available before asynchronous storage/link
      // initialization. Observe recovery before a later SDK event can replace
      // it in the replay stream. Fall back to replay if a later SDK defers it.
      try {
        earlyAuthEvents = Supabase.instance.client.auth.onAuthStateChange
            .listen(
              recovery.observe,
              onError: (Object _, StackTrace _) => callbackFailed = true,
            );
      } catch (_) {
        // The permanent listener below still consumes the SDK's replay stream.
      }
      final supabase = await initializing;
      recovery.reconcile(supabase.client.auth.currentSession);
      final controller = AuthController(
        SupabaseAuthRepository(
          supabase.client,
          recoveryState: recovery,
          // New Google OAuth launches are disabled in this edition.
          googleAvailability: () async => false,
        ),
        initialRecoveryLinkFailure:
            recoveryLink &&
            (callbackFailed ||
                !recovery.matches(supabase.client.auth.currentSession)),
        initialNotice:
            hadAuthCallback &&
                (callbackFailed || supabase.client.auth.currentSession == null)
            ? 'The account link could not finish signing you in. Open the '
                  'link in the same browser used to sign up, or sign in after '
                  'confirming your email. You can request a new link if needed.'
            : null,
      );
      await earlyAuthEvents?.cancel();
      earlyAuthEvents = null;
      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() {
        auth = controller;
        travelRepository = SupabaseTravelCloudRepository(supabase.client);
      });
    } catch (_) {
      // Clean up a partially initialized SDK before a user-controlled retry.
      try {
        await Supabase.instance.dispose();
      } catch (_) {
        /* not initialized */
      }
      if (mounted) {
        setState(
          () => error =
              'TripMate could not start its account service. '
              'Check your connection and browser storage, then try again.',
        );
      }
    } finally {
      await earlyAuthEvents?.cancel();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    auth?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => auth != null
      ? TripMateApp(
          auth: auth!,
          travelRepository: travelRepository,
          travelCache: PreferencesTravelCache(
            project: Uri.parse(SupabaseConfig.url).host,
          ),
        )
      : MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'TripMate',
          theme: tripTheme(),
          darkTheme: tripTheme(dark: true),
          themeMode: ThemeMode.system,
          builder: (context, child) => TripSystemBars(child: child!),
          home: TripLaunchSurface(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandMark(size: 164, standalone: true),
                const SizedBox(height: 12),
                Text(
                  'TripMate',
                  style: editorialTitle(
                    context,
                    size: 42,
                    color: Palette.launchInk,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  error == null
                      ? 'Getting your journey ready…'
                      : 'Let’s try again',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Palette.launchInk,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 28),
                if (busy)
                  const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Palette.launchInk,
                    ),
                  ),
                if (error != null) ...[
                  Text(error!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: busy ? null : initialize,
                    child: const Text('Retry'),
                  ),
                ],
              ],
            ),
          ),
        );
}

class TripMateApp extends StatefulWidget {
  const TripMateApp({
    super.key,
    required AuthController this.auth,
    this.enableNetworkImages = false,
    this.travelRepository,
    this.travelCache,
    this.notifications,
  });

  /// An explicit, isolated preview for lab demonstrations and regression tests.
  const TripMateApp.demo({super.key, this.enableNetworkImages = false})
    : auth = null,
      travelRepository = null,
      travelCache = null,
      notifications = null;
  final TravelCloudRepository? travelRepository;
  final TravelCache? travelCache;
  final NotificationService? notifications;
  final AuthController? auth;
  final bool enableNetworkImages;
  @override
  State<TripMateApp> createState() => _TripMateAppState();
}

class _TripMateAppState extends State<TripMateApp> with WidgetsBindingObserver {
  late final DemoStore store;
  bool demoEntered = false;
  bool starting = true;
  int accountBoundary = 0;
  bool continueOffline = false;
  Timer? notificationTimer;
  @override
  void initState() {
    super.initState();
    store = DemoStore(seedDemo: widget.auth == null)
      ..onlinePhotos = widget.enableNetworkImages;
    if (widget.travelRepository != null) {
      store.sync = TravelSyncController(
        store: store,
        repository: widget.travelRepository!,
        cache:
            widget.travelCache ??
            const PreferencesTravelCache(project: 'tripmate'),
      );
      store.notifications = widget.notifications ?? NotificationService();
      store.addListener(scheduleNotifications);
      WidgetsBinding.instance.addObserver(this);
    }
    syncAccount();
    widget.auth?.addListener(authChanged);
  }

  void syncAccount() {
    final user = widget.auth?.user;
    if (user != null) {
      if (store.accountId != user.id || demoEntered) {
        accountBoundary++;
        continueOffline = false;
        notificationTimer?.cancel();
      }
      demoEntered = false;
      store.useAccount(
        id: user.id,
        name: user.name,
        email: user.email,
        avatar: user.avatar,
      );
      unawaited(store.sync?.bindAccount(user.id));
    } else if (store.accountId != null) {
      accountBoundary++;
      continueOffline = false;
      unawaited(store.sync?.bindAccount(null, erasePrevious: true));
      notificationTimer?.cancel();
      unawaited(store.notifications?.clear());
      store.clearAccount();
    }
  }

  void scheduleNotifications() {
    notificationTimer?.cancel();
    if (store.isDemo ||
        store.accountId == null ||
        store.sync?.hydrating == true) {
      return;
    }
    notificationTimer = Timer(const Duration(milliseconds: 300), () {
      if (store.accountId != null && !store.isDemo) {
        unawaited(store.notifications?.sync(store.accountId!, store.trips));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(store.sync?.syncNow());
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(store.sync?.persistNow());
    }
  }

  void authChanged() {
    if (!mounted) return;
    setState(syncAccount);
    if (kIsWeb &&
        Uri.base.queryParameters['flow'] == 'recovery' &&
        widget.auth?.isPasswordRecovery != true &&
        widget.auth?.recoveryLinkFailed != true) {
      // Once recovery ends, a later reload must not retry a consumed link.
      unawaited(
        SystemNavigator.routeInformationUpdated(
          uri: Uri(path: '/'),
          replace: true,
        ).catchError((Object _) {}),
      );
    }
  }

  void enterDemo() {
    if (widget.auth?.user != null) return;
    setState(() {
      if (widget.auth != null) store.reset();
      demoEntered = true;
      accountBoundary++;
    });
  }

  Future<void> signOut() async {
    if (demoEntered) {
      setState(() {
        demoEntered = false;
        accountBoundary++;
        store.clearAccount();
        if (widget.auth == null) store.reset();
      });
    } else {
      await widget.auth?.signOut();
    }
  }

  @override
  void dispose() {
    widget.auth?.removeListener(authChanged);
    WidgetsBinding.instance.removeObserver(this);
    notificationTimer?.cancel();
    store.removeListener(scheduleNotifications);
    store.sync?.dispose();
    if (widget.notifications == null) store.notifications?.dispose();
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider<DemoStore>.value(
    value: store,
    child: Consumer<DemoStore>(
      builder: (context, appState, _) => MaterialApp(
        // Replacing the Navigator removes protected pages on sign-out/account switch.
        key: ValueKey(
          'account-$accountBoundary-${widget.auth?.requiresRefresh ?? false}'
          '-${widget.auth?.isPasswordRecovery ?? false}'
          '-${widget.auth?.recoveryLinkFailed ?? false}',
        ),
        debugShowCheckedModeBanner: false,
        title: 'TripMate',
        initialRoute: '/',
        theme: tripTheme(),
        darkTheme: tripTheme(dark: true),
        themeMode: appState.darkMode ? ThemeMode.dark : ThemeMode.light,
        onGenerateRoute: (settings) {
          if (widget.auth?.recoveryLinkFailed == true) {
            return animatedRoute<void>(
              _RecoveryLinkHelp(auth: widget.auth!),
              settings: settings,
            );
          }
          if (widget.auth?.isPasswordRecovery == true) {
            return animatedRoute<void>(
              PasswordRecoveryScreen(auth: widget.auth!),
              settings: settings,
            );
          }
          switch (settings.name) {
            case '/login':
              return animatedRoute<bool>(
                AuthForm(store: store, signup: false, auth: widget.auth),
                settings: settings,
              );
            case '/signup':
              return animatedRoute<bool>(
                AuthForm(store: store, signup: true, auth: widget.auth),
                settings: settings,
              );
            case '/admin':
              return animatedRoute<void>(
                widget.auth == null
                    ? AdminLogin(store: store)
                    : Scaffold(
                        appBar: AppBar(
                          title: const Text('Administrator access'),
                        ),
                        body: const SafeArea(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Project administration uses secure roles in the Supabase dashboard. This mobile app provides access only to your own trips and accepted groups.',
                            ),
                          ),
                        ),
                      ),
                settings: settings,
              );
            default:
              return null;
          }
        },
        themeAnimationDuration: const Duration(milliseconds: 300),
        builder: (context, child) => TripSystemBars(
          child: LayoutBuilder(
            builder: (context, box) {
              if (box.maxWidth < 600 ||
                  !box.hasBoundedWidth ||
                  !box.hasBoundedHeight) {
                return child!;
              }
              final width = box.maxWidth.clamp(0.0, 440.0).toDouble();
              final media = MediaQuery.of(context);
              return ColoredBox(
                color: appState.darkMode
                    ? const Color(0xFF0D1712)
                    : const Color(0xFFEAE5DA),
                child: Center(
                  child: Container(
                    width: width,
                    height: box.maxHeight,
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .12),
                          blurRadius: 32,
                        ),
                      ],
                    ),
                    child: MediaQuery(
                      data: media.copyWith(size: Size(width, box.maxHeight)),
                      child: child!,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        home: starting
            ? SplashScreen(
                key: const ValueKey('splash'),
                onFinished: () {
                  if (mounted) setState(() => starting = false);
                },
              )
            : widget.auth?.recoveryLinkFailed == true
            ? _RecoveryLinkHelp(auth: widget.auth!)
            : widget.auth?.requiresRefresh == true && !continueOffline
            ? _SessionRetryScreen(
                auth: widget.auth!,
                onOffline:
                    store.sync != null &&
                        !store.sync!.hydrating &&
                        store.trips.isNotEmpty
                    ? () => setState(() => continueOffline = true)
                    : null,
              )
            : widget.auth?.isPasswordRecovery == true
            ? PasswordRecoveryScreen(auth: widget.auth!)
            : store.sync?.hydrating == true
            ? const TripLaunchSurface(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BrandMark(size: 164, standalone: true),
                    SizedBox(height: 16),
                    Text(
                      'Loading your trips…',
                      style: TextStyle(color: Palette.launchInk),
                    ),
                    SizedBox(height: 24),
                    CircularProgressIndicator(color: Palette.launchInk),
                  ],
                ),
              )
            : (demoEntered ||
                  widget.auth?.isAuthenticated == true ||
                  continueOffline && widget.auth?.user != null)
            ? MainShell(
                key: const ValueKey('main'),
                store: store,
                auth: demoEntered ? null : widget.auth,
                onSignOut: signOut,
              )
            : WelcomeScreen(
                key: const ValueKey('welcome'),
                store: store,
                liveAuth: widget.auth != null,
                authNotice:
                    widget.auth?.signOutNotice ?? widget.auth?.sessionError,
                onEnter: enterDemo,
              ),
      ),
    ),
  );
}

class _RecoveryLinkHelp extends StatelessWidget {
  const _RecoveryLinkHelp({required this.auth});
  final AuthController auth;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: PageBody(
        children: [
          const SizedBox(height: 28),
          const BrandMark(size: 64),
          const PageIntro(
            'Open the reset link in your TripMate browser',
            'This link could not start a password reset in this window. It may '
                'have expired, already been used, or opened in a different browser profile.',
          ),
          const Text(
            'Return to the window where you requested the reset. Copy the reset '
            'button link from the email and paste it into that window’s address bar. '
            'If the link has already been used, request a fresh email from Forgot password.',
          ),
          const SizedBox(height: 24),
          if (auth.user != null) ...[
            Text('This window currently belongs to ${auth.user!.email}.'),
            const SizedBox(height: 16),
          ],
          FilledButton(
            onPressed: auth.dismissRecoveryLinkFailure,
            child: Text(
              auth.user == null
                  ? 'Return to TripMate'
                  : 'Continue with this account',
            ),
          ),
        ],
      ),
    ),
  );
}

class _SessionRetryScreen extends StatelessWidget {
  const _SessionRetryScreen({required this.auth, this.onOffline});
  final AuthController auth;
  final VoidCallback? onOffline;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: PageBody(
        children: [
          const SizedBox(height: 28),
          const BrandMark(size: 64),
          const PageIntro(
            'Restoring your account',
            'Your saved session needs to be refreshed before you can continue.',
          ),
          if (auth.restoring)
            const Center(child: CircularProgressIndicator())
          else ...[
            Text(auth.sessionError ?? 'Connect to the internet and try again.'),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('session_retry'),
              onPressed: auth.retrySession,
              child: const Text('Try again'),
            ),
          ],
          const SizedBox(height: 12),
          if (onOffline != null)
            OutlinedButton(
              onPressed: onOffline,
              child: const Text('Continue with saved trips offline'),
            ),
          TextButton(
            key: const ValueKey('session_signout'),
            onPressed: () async {
              try {
                await auth.signOut();
              } on AuthFailure catch (error) {
                if (context.mounted) toast(context, error.message);
              }
            },
            child: const Text('Sign out of this device'),
          ),
        ],
      ),
    ),
  );
}

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.store,
    required this.onSignOut,
    this.auth,
  });
  final DemoStore store;
  final Future<void> Function() onSignOut;
  final AuthController? auth;
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int selected = 0;
  bool signingOut = false;
  Future<void> exitAccount() async {
    if (signingOut) return;
    final sync = widget.store.sync;
    if (sync != null) {
      await sync.persistNow();
      await sync.syncNow();
      if (!mounted) return;
      if (sync.hasPending || sync.cacheError != null) {
        if (!await confirm(
          context,
          'Unsynced changes',
          'Some changes have not reached your account. Signing out removes this device’s private drafts. Stay signed in to retry, or sign out and discard these unsynced changes.',
        )) {
          return;
        }
      }
    } else if (!widget.store.isDemo &&
        (widget.store.trips.isNotEmpty || widget.store.favorites.isNotEmpty)) {
      if (!await confirm(
        context,
        'Sign out?',
        'Trips and saved places are temporary in this milestone. Signing out clears this device’s current travel changes. Your account remains available.',
      )) {
        return;
      }
    }
    if (!mounted) return;
    setState(() => signingOut = true);
    try {
      await widget.onSignOut();
    } on AuthFailure catch (error) {
      if (mounted) toast(context, error.message);
    } finally {
      if (mounted) setState(() => signingOut = false);
    }
  }

  Future<void> create() async {
    final t = await openPage<Trip>(context, TripForm(store: widget.store));
    if (t != null && mounted) {
      setState(() => selected = 3);
      await openPage(context, TripWorkspace(store: widget.store, trip: t));
    }
  }

  void navigate(int i) {
    if (i == 2) {
      create();
    } else {
      setState(() => selected = i);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final pages = <Widget>[
        HomeScreen(
          store: widget.store,
          onExplore: () => navigate(1),
          onTrips: () => navigate(3),
          onCreate: () => create(),
          onAccount: () => navigate(4),
        ),
        ExploreScreen(store: widget.store),
        const SizedBox.shrink(),
        MyTripsScreen(store: widget.store, onCreate: () => create()),
        AccountScreen(
          store: widget.store,
          auth: widget.auth,
          signingOut: signingOut,
          onSignOut: exitAccount,
          onTrips: () => navigate(3),
        ),
      ];
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: selected,
            children: [
              for (var i = 0; i < pages.length; i++)
                HeroMode(
                  enabled: selected == i,
                  child: AnimatedOpacity(
                    opacity: selected == i ? 1 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    child: TickerMode(enabled: selected == i, child: pages[i]),
                  ),
                ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 3, 10, 6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Palette.surface(context),
                borderRadius: BorderRadius.circular(25),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .06),
                    blurRadius: 13,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(25),
                child: NavigationBar(
                  height: 65,
                  backgroundColor: Palette.surface(context),
                  surfaceTintColor: Colors.transparent,
                  indicatorColor: Theme.of(context)
                      .navigationBarTheme
                      .indicatorColor,
                  selectedIndex: selected,
                  onDestinationSelected: navigate,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  destinations: [
                    const NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: 'Home',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.explore_outlined),
                      selectedIcon: Icon(Icons.explore),
                      label: 'Explore',
                    ),
                    NavigationDestination(
                      icon: Container(
                        width: 46,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Palette.deep,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: const Icon(
                          Icons.add,
                          color: Colors.white,
                          size: 27,
                        ),
                      ),
                      label: 'Create',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.calendar_month_outlined),
                      selectedIcon: Icon(Icons.calendar_month),
                      label: 'Itinerary',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.person_outline),
                      selectedIcon: Icon(Icons.person),
                      label: 'Account',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
