import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/auth_controller.dart';
import '../data/demo_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'auth_recovery.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onFinished});
  final VoidCallback onFinished;
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const visibleDuration = Duration(milliseconds: 2200);
  late final AnimationController animation;
  bool firstFrameReady = false;
  bool completed = false;

  bool get foreground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    animation = AnimationController(
      vsync: this,
      duration: visibleDuration,
      // The progress represents elapsed display time, not decorative movement.
      // Android's "remove animations" setting must not shorten this timer.
      animationBehavior: AnimationBehavior.preserve,
    );
    animation.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted && !completed) {
        if (!foreground) return;
        completed = true;
        widget.onFinished();
      }
    });
    // Start only after Flutter has laid out and painted the splash. This
    // prevents initialization time from consuming the visible interval.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      firstFrameReady = true;
      if (foreground && !completed) animation.forward();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!firstFrameReady || completed) return;
    if (state == AppLifecycleState.resumed) {
      // Give the splash its full visible interval after an interrupted launch.
      animation.forward(from: 0);
    } else {
      animation.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TripLaunchSurface(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScaleTransition(
          scale: MediaQuery.disableAnimationsOf(context)
              ? const AlwaysStoppedAnimation<double>(1)
              : Tween<double>(begin: .94, end: 1).animate(
                  CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
                ),
          child: const BrandMark(size: 164, standalone: true),
        ),
        const SizedBox(height: 12),
        Text(
          'TripMate',
          style: editorialTitle(context, size: 42, color: Palette.launchInk),
        ),
        const SizedBox(height: 8),
        const Text(
          'Plan together. Travel better.',
          style: TextStyle(color: Palette.launchInk, fontSize: 15),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 30),
        SizedBox(
          width: 78,
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, _) => LinearProgressIndicator(
              value: animation.value,
              minHeight: 3,
              borderRadius: BorderRadius.circular(3),
              backgroundColor: const Color(0x33173F34),
              color: Palette.launchInk,
            ),
          ),
        ),
      ],
    ),
  );
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.store,
    required this.onEnter,
    this.liveAuth = false,
    this.authNotice,
  });
  final DemoStore store;
  final VoidCallback onEnter;
  final bool liveAuth;
  final String? authNotice;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final pages = PageController();
  int selected = 0;
  static const slides = [
    (
      'Find your next\nadventure.',
      'Discover a place you love. Make it your next journey.',
      'DISCOVER',
      Icons.explore_outlined,
      0,
    ),
    (
      'The best trips\nare shared.',
      'Make plans with friends and keep shared expenses fair.',
      'TRAVEL TOGETHER',
      Icons.people_outline,
      1,
    ),
    (
      'Travel with\npeace of mind.',
      'Stay ready with weather, reminders and packing lists.',
      'BE PREPARED',
      Icons.checklist_rounded,
      2,
    ),
  ];

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  Future<void> auth(bool signup) async {
    final ok = await Navigator.pushNamed<bool>(
      context,
      signup ? '/signup' : '/login',
    );
    if (ok == true && mounted && !widget.liveAuth) widget.onEnter();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final slide = slides[selected];
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final imageHeight = (box.maxHeight * .52)
                .clamp(210.0, 420.0)
                .toDouble();
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const BrandMark(size: 37),
                      const SizedBox(width: 9),
                      const Expanded(
                        child: Text(
                          'TripMate',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: widget.store.darkMode
                            ? 'Light mode'
                            : 'Dark mode',
                        onPressed: () =>
                            widget.store.setDarkMode(!widget.store.darkMode),
                        icon: Icon(
                          widget.store.darkMode
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                        ),
                      ),
                      TextButton(
                        onPressed: () => auth(false),
                        child: const Text('Skip'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (widget.authNotice != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Panel(
                        key: const ValueKey('auth_session_notice'),
                        child: Text(
                          widget.authNotice!,
                          style: TextStyle(
                            color: scheme.onSurface,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  ClipRRect(
                    borderRadius: BorderRadius.circular(27),
                    child: SizedBox(
                      height: imageHeight,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PageView.builder(
                            key: const ValueKey('onboarding_pages'),
                            controller: pages,
                            itemCount: slides.length,
                            onPageChanged: (i) => setState(() => selected = i),
                            itemBuilder: (context, index) {
                              final item = slides[index];
                              return DestinationArt(
                                destination: destinations[item.$5],
                                store: widget.store,
                                height: imageHeight,
                                assetOverride: index == 1
                                    ? 'hiking'
                                    : index == 2
                                    ? 'fairy_meadows'
                                    : null,
                              );
                            },
                          ),
                          const IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0x20101B1C),
                                    Colors.transparent,
                                    Color(0xEA10281F),
                                  ],
                                  stops: [0, .25, 1],
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 13,
                            top: 13,
                            child: Pill(
                              slide.$3,
                              icon: slide.$4,
                              color: Colors.white,
                            ),
                          ),
                          Positioned(
                            left: 18,
                            right: 18,
                            bottom: 18,
                            child: IgnorePointer(
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 230),
                                child: Column(
                                  key: ValueKey(selected),
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      selected == 0
                                          ? 'HUNZA • PAKISTAN'
                                          : selected == 1
                                          ? 'MAKE MEMORIES'
                                          : 'TRAVEL WITH CONFIDENCE',
                                      style: const TextStyle(
                                        color: Color(0xFFF2D69C),
                                        fontSize: 10,
                                        letterSpacing: 1.25,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      slide.$1,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: editorialTitle(
                                        context,
                                        size: box.maxWidth < 350 ? 27 : 32,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (var i = 0; i < slides.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: Semantics(
                            label: 'Onboarding page ${i + 1}',
                            selected: selected == i,
                            button: true,
                            child: InkWell(
                              onTap: () => pages.animateToPage(
                                i,
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeOutCubic,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 250),
                                  height: 5,
                                  width: selected == i ? 25 : 8,
                                  decoration: BoxDecoration(
                                    color: selected == i
                                        ? scheme.primary
                                        : scheme.outlineVariant,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      const Spacer(),
                      Text(
                        '${selected + 1} / ${slides.length}',
                        style: TextStyle(
                          color: Palette.subtle(context),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: Text(
                      slide.$2,
                      key: ValueKey('copy-$selected'),
                      style: TextStyle(
                        color: Palette.subtle(context),
                        fontSize: 15,
                        height: 1.45,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    key: const ValueKey('onboarding_next'),
                    onPressed: () => selected == 2
                        ? auth(true)
                        : pages.nextPage(
                            duration: const Duration(milliseconds: 320),
                            curve: Curves.easeOutCubic,
                          ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(selected == 2 ? 'Get started' : 'Continue'),
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: const ValueKey('onboarding_demo'),
                    onPressed: widget.onEnter,
                    child: const Text('Explore demo'),
                  ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Already have an account?',
                        style: TextStyle(
                          color: Palette.subtle(context),
                          fontSize: 12,
                        ),
                      ),
                      TextButton(
                        key: const ValueKey('onboarding_signin'),
                        onPressed: () => auth(false),
                        child: const Text('Sign in'),
                      ),
                    ],
                  ),
                  Text(
                    widget.liveAuth
                        ? 'Sign in with email, or explore the separate offline demo.'
                        : 'Offline preview • No real account required',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: Palette.subtle(context),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// The same presentation supports the explicit offline preview and real Auth.
// A live form never navigates based on a returned user alone: the app-level
// session gate opens the account only after a usable session exists.
class AuthForm extends StatefulWidget {
  const AuthForm({
    super.key,
    required this.store,
    required this.signup,
    this.auth,
  });
  final DemoStore store;
  final bool signup;
  final AuthController? auth;

  @override
  State<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<AuthForm> {
  var formKey = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  late bool signup = widget.signup;
  bool hide = true;
  bool loading = false;
  String? error;
  String? confirmationEmail;
  String? notice;
  int resendSeconds = 0;
  Timer? resendTimer;

  bool get live => widget.auth != null;

  @override
  void dispose() {
    resendTimer?.cancel();
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  String? validatePassword(String? value) {
    final entered = value ?? '';
    if (!live) return entered.length >= 6 ? null : 'Use at least 6 characters';
    if (entered.isEmpty) return 'Enter your password';
    // A sign-in form must accept an existing password even if the project's
    // password policy has changed since that account was registered.
    if (!signup) return null;
    if (entered.length < 8 ||
        !RegExp(r'[a-z]').hasMatch(entered) ||
        !RegExp(r'[A-Z]').hasMatch(entered) ||
        !RegExp(r'[0-9]').hasMatch(entered)) {
      return 'Use 8+ characters, uppercase, lowercase and a number';
    }
    return null;
  }

  Future<void> submit() async {
    if (loading || !(formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      loading = true;
      error = null;
      notice = null;
    });
    try {
      final auth = widget.auth;
      if (auth == null) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (!mounted) return;
        widget.store.name = signup
            ? name.text.trim()
            : email.text.trim().split('@').first;
        widget.store.email = email.text.trim();
        widget.store.refresh();
        Navigator.pop(context, true);
        return;
      }
      if (signup) {
        final outcome = await auth.signUp(
          name: name.text.trim(),
          email: email.text.trim(),
          password: password.text,
        );
        if (!mounted) return;
        if (outcome == RegistrationOutcome.confirmationRequired) {
          setState(() {
            confirmationEmail = email.text.trim();
            password.clear();
            notice = 'If this address is eligible for a new account, a confirmation link has been requested. Check your inbox and spam folder.';
          });
          startResendCooldown();
        }
      } else {
        await auth.signIn(email: email.text.trim(), password: password.text);
      }
      // The authenticated app is opened by the root session listener.
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        if (failure.code == 'email_not_confirmed') {
          confirmationEmail = email.text.trim();
          password.clear();
          notice = 'Confirm your email before signing in. Use the link in your inbox, or request another below.';
        } else {
          error = failure.message;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'We could not complete that request. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void startResendCooldown() {
    resendTimer?.cancel();
    setState(() => resendSeconds = 60);
    resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => resendSeconds--);
      if (resendSeconds <= 0) timer.cancel();
    });
  }

  Future<void> resendConfirmation() async {
    final pending = confirmationEmail;
    final auth = widget.auth;
    if (loading || resendSeconds > 0 || pending == null || auth == null) return;
    setState(() {
      loading = true;
      error = null;
      notice = null;
    });
    try {
      await auth.resendConfirmation(email: pending);
      if (!mounted) return;
      setState(
        () => notice = 'If confirmation is still needed, another link has been requested. Check your inbox and spam folder.',
      );
      startResendCooldown();
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'We could not request a new link. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void backToSignIn() {
    if (loading) return;
    resendTimer?.cancel();
    setState(() {
      signup = false;
      confirmationEmail = null;
      notice = null;
      error = null;
      resendSeconds = 0;
      password.clear();
      formKey = GlobalKey<FormState>();
    });
  }

  void recover() {
    final auth = widget.auth;
    if (auth != null) {
      FocusScope.of(context).unfocus();
      Navigator.of(context).push(
        animatedRoute<void>(
          PasswordResetRequestScreen(
            auth: auth,
            initialEmail: email.text.trim(),
          ),
        ),
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageIntro(
                'Reset password',
                'Password recovery is available in the connected TripMate app. No email is sent in this offline demo.',
              ),
              FilledButton(
                onPressed: () => Navigator.pop(sheetContext),
                child: const Text('Understood'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void switchAuth() {
    if (loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      signup = !signup;
      error = null;
      notice = null;
      password.clear();
      formKey = GlobalKey<FormState>();
    });
  }

  Widget message(BuildContext context, String text, {bool isError = false}) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      key: isError ? const ValueKey('auth_error') : null,
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: isError ? scheme.errorContainer : scheme.primaryContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.mark_email_read_outlined,
              size: 20,
              color: isError
                  ? scheme.onErrorContainer
                  : scheme.onPrimaryContainer,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: isError
                      ? scheme.onErrorContainer
                      : scheme.onPrimaryContainer,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget confirmation(BuildContext context) => PageBody(
    key: const ValueKey('auth_confirmation'),
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
    children: [
      Center(
        child: CircleAvatar(
          radius: 34,
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
          child: const Icon(Icons.mark_email_unread_outlined, size: 32),
        ),
      ),
      const SizedBox(height: 20),
      const PageIntro(
        'Check your email',
        'Confirm your address to finish creating your account.',
      ),
      Text(
        confirmationEmail!,
        style: const TextStyle(fontWeight: FontWeight.w700),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 12),
      if (notice != null) message(context, notice!),
      if (error != null) message(context, error!, isError: true),
      const SizedBox(height: 8),
      const Text(
        'Open the confirmation link from your email on the same device where you signed up. Return to TripMate and sign in once your email is confirmed.',
        style: TextStyle(height: 1.5),
      ),
      const SizedBox(height: 18),
      FilledButton(
        key: const ValueKey('auth_back_signin'),
        onPressed: loading ? null : backToSignIn,
        child: const Text('Back to sign in'),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        key: const ValueKey('auth_resend'),
        onPressed: loading || resendSeconds > 0 ? null : resendConfirmation,
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(
                resendSeconds > 0
                    ? 'Resend in $resendSeconds s'
                    : 'Resend confirmation email',
                textAlign: TextAlign.center,
              ),
      ),
      const SizedBox(height: 10),
      Text(
        'Already confirmed? Choose Back to sign in. Check the address above if the message does not arrive.',
        style: TextStyle(
          color: Palette.subtle(context),
          fontSize: 12,
          height: 1.45,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [BrandMark(size: 30), SizedBox(width: 8), Text('TripMate')],
        ),
        actions: [
          IconButton(
            tooltip: 'Toggle theme',
            onPressed: () => widget.store.setDarkMode(!widget.store.darkMode),
            icon: Icon(
              dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
          ),
        ],
      ),
      body: confirmationEmail != null
          ? confirmation(context)
          : Form(
              key: formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: AutofillGroup(
                onDisposeAction: AutofillContextAction.cancel,
                child: PageBody(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                  children: [
                    ScenicHeader(
                      store: widget.store,
                      destination: destinations.first,
                      height: signup ? 84 : 104,
                      rounded: true,
                      assetOverride: signup ? 'mountain_sunset' : 'hunza',
                    ),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Sign In')),
                        ButtonSegment(value: true, label: Text('Sign Up')),
                      ],
                      selected: {signup},
                      showSelectedIcon: false,
                      onSelectionChanged: loading
                          ? null
                          : (value) {
                              if (value.first != signup) switchAuth();
                            },
                    ),
                    const SizedBox(height: 12),
                    PageIntro(
                      signup ? 'Create your account' : 'Welcome back.',
                      signup
                          ? 'Sign up to plan your next adventure.'
                          : 'Sign in to continue your journey with TripMate.',
                    ),
                    Text(
                      live
                          ? 'Email sign-in is connected to your TripMate account.'
                          : 'Local demo • Use a made-up email and password.',
                      style: TextStyle(
                        color: Palette.subtle(context),
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (notice != null) message(context, notice!),
                    const SizedBox(height: 8),
                    if (signup) ...[
                      TextFormField(
                        key: const ValueKey('auth_name'),
                        controller: name,
                        enabled: !loading,
                        validator: requiredText,
                        autofillHints: const [AutofillHints.name],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Full name',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        maxLength: 40,
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextFormField(
                      key: const ValueKey('auth_email'),
                      controller: email,
                      enabled: !loading,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Email address',
                        prefixIcon: Icon(Icons.mail_outline),
                        errorMaxLines: 2,
                      ),
                      validator: (value) =>
                          value != null &&
                              RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                  .hasMatch(value.trim())
                          ? null
                          : 'Enter a valid email',
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const ValueKey('auth_password'),
                      controller: password,
                      enabled: !loading,
                      obscureText: hide,
                      autofillHints: [
                        signup
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      enableSuggestions: false,
                      autocorrect: false,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => submit(),
                      decoration: InputDecoration(
                        labelText: live ? 'Password' : 'Demo password',
                        errorMaxLines: 3,
                        helperText: live && signup
                            ? '8+ characters, uppercase, lowercase and a number'
                            : null,
                        helperMaxLines: 3,
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: loading
                              ? null
                              : () => setState(() => hide = !hide),
                          icon: Icon(
                            hide
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          tooltip: hide ? 'Show password' : 'Hide password',
                        ),
                      ),
                      validator: validatePassword,
                    ),
                    if (!signup)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: loading ? null : recover,
                          child: const Text('Forgot password?'),
                        ),
                      ),
                    if (error != null) message(context, error!, isError: true),
                    const SizedBox(height: 10),
                    FilledButton(
                      key: const ValueKey('auth_submit'),
                      onPressed: loading ? null : submit,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: loading
                            ? const SizedBox(
                                key: ValueKey('loading'),
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                live
                                    ? (signup ? 'Create account' : 'Sign in')
                                    : (signup
                                          ? 'Create demo account'
                                          : 'Sign in to demo'),
                                key: const ValueKey('submit'),
                              ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: loading ? null : switchAuth,
                      child: Text(
                        signup
                            ? 'Already have an account? Sign in'
                            : 'New here? Create an account',
                      ),
                    ),
                    if (!signup && !live) ...[
                      const Divider(),
                      OutlinedButton.icon(
                        onPressed: loading
                            ? null
                            : () =>
                                  Navigator.pushNamed<void>(context, '/admin'),
                        icon: Icon(
                          Icons.admin_panel_settings_outlined,
                          color: scheme.primary,
                        ),
                        label: const Text('Administrator access'),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      live
                          ? 'TripMate • Email authentication'
                          : 'TripMate • Offline demonstration',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: Palette.subtle(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
