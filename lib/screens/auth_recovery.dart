import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/auth_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Requests a recovery email without revealing whether an address is registered.
class PasswordResetRequestScreen extends StatefulWidget {
  const PasswordResetRequestScreen({
    super.key,
    required this.auth,
    this.initialEmail = '',
  });

  final AuthController auth;
  final String initialEmail;

  @override
  State<PasswordResetRequestScreen> createState() =>
      _PasswordResetRequestScreenState();
}

class _PasswordResetRequestScreenState
    extends State<PasswordResetRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _email;
  Timer? _cooldownTimer;
  bool _busy = false;
  bool _requested = false;
  int _cooldownSeconds = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.initialEmail.trim());
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _email.dispose();
    super.dispose();
  }

  Future<void> _request() async {
    if (_busy || _cooldownSeconds > 0 || !_formKey.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _requested = false;
    });
    try {
      await widget.auth.requestPasswordReset(email: _email.text.trim());
      if (!mounted) return;
      setState(() {
        _requested = true;
        _cooldownSeconds = 60;
      });
      _cooldownTimer?.cancel();
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() => _cooldownSeconds--);
        if (_cooldownSeconds <= 0) timer.cancel();
      });
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error = 'We could not request a reset email. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _back() {
    if (!_busy) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: _RecoveryScaffold(
      onBack: _busy ? null : _back,
      showBack: true,
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: IconTile(Icons.mark_email_unread_outlined, size: 58),
            ),
            const SizedBox(height: Gap.l),
            const PageIntro(
              'Forgot your password?',
              'Enter your TripMate email and we will help you choose a new password.',
            ),
            const SizedBox(height: Gap.s),
            TextFormField(
              key: const ValueKey('recovery_email'),
              controller: _email,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.none,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'Email address',
                prefixIcon: Icon(Icons.mail_outline_rounded),
                errorMaxLines: 3,
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
                  return 'Enter a valid email address';
                }
                return null;
              },
              onChanged: (_) {
                if (_requested || _error != null) {
                  setState(() {
                    _requested = false;
                    _error = null;
                  });
                }
              },
              onFieldSubmitted: (_) => _request(),
            ),
            const SizedBox(height: Gap.m),
            if (_error != null) ...[
              _RecoveryMessage(
                key: const ValueKey('recovery_request_error'),
                text: _error!,
                isError: true,
              ),
              const SizedBox(height: Gap.m),
            ],
            if (_requested) ...[
              const _RecoveryMessage(
                key: ValueKey('recovery_request_success'),
                text:
                    'If an account uses this email, a reset link has been '
                    'requested. Check your inbox and spam folder.',
              ),
              const SizedBox(height: Gap.m),
            ],
            FilledButton(
              key: const ValueKey('recovery_request_submit'),
              onPressed: _busy || _cooldownSeconds > 0 ? null : _request,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: _busy
                    ? const _RecoveryProgress(label: 'Requesting reset email')
                    : Text(
                        _cooldownSeconds > 0
                            ? 'Request again in $_cooldownSeconds s'
                            : _requested
                            ? 'Send another reset email'
                            : 'Send reset email',
                        textAlign: TextAlign.center,
                      ),
              ),
            ),
            const SizedBox(height: Gap.l),
            const Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Open the link in this browser',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: Gap.s),
                  Text(
                    'Use the same browser and profile where you requested '
                    'the reset. If your email opens another browser, copy '
                    'the reset button\'s link and paste it into this TripMate '
                    'browser window.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: Gap.m),
            TextButton(
              key: const ValueKey('recovery_request_back'),
              onPressed: _busy ? null : _back,
              child: const Text('Back to sign in'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Presented by the root auth gate after Supabase accepts a recovery link.
class PasswordRecoveryScreen extends StatefulWidget {
  const PasswordRecoveryScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _repeatPassword = TextEditingController();
  bool _busy = false;
  bool _obscurePassword = true;
  bool _obscureRepeat = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _repeatPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Whitespace may be an intentional part of the password.
      await widget.auth.completePasswordRecovery(password: _password.text);
      if (!mounted) return;
      _password.clear();
      _repeatPassword.clear();
      // The root session listener returns to sign in with a success notice.
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'We could not update your password. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.signOut();
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'We could not finish signing out. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: _RecoveryScaffold(
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: IconTile(Icons.lock_reset_rounded, size: 58),
            ),
            const SizedBox(height: Gap.l),
            const PageIntro(
              'Choose a new password',
              'Save a new password, then sign in to continue your journey.',
            ),
            if (widget.auth.user?.email.isNotEmpty ?? false) ...[
              Text(
                widget.auth.user!.email,
                key: const ValueKey('recovery_account_email'),
                style: TextStyle(color: Palette.subtle(context)),
              ),
              const SizedBox(height: Gap.m),
            ],
            TextFormField(
              key: const ValueKey('recovery_password'),
              controller: _password,
              enabled: !_busy,
              obscureText: _obscurePassword,
              enableSuggestions: false,
              autocorrect: false,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'New password',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                errorMaxLines: 3,
                suffixIcon: IconButton(
                  key: const ValueKey('recovery_password_visibility'),
                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                  onPressed: _busy
                      ? null
                      : () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) {
                final password = value ?? '';
                if (password.length < 8 ||
                    !RegExp(r'[A-Z]').hasMatch(password) ||
                    !RegExp(r'[a-z]').hasMatch(password) ||
                    !RegExp(r'[0-9]').hasMatch(password)) {
                  return 'Use 8+ characters, uppercase, lowercase and a number';
                }
                return null;
              },
            ),
            const SizedBox(height: Gap.m),
            TextFormField(
              key: const ValueKey('recovery_password_repeat'),
              controller: _repeatPassword,
              enabled: !_busy,
              obscureText: _obscureRepeat,
              enableSuggestions: false,
              autocorrect: false,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Repeat new password',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                errorMaxLines: 3,
                suffixIcon: IconButton(
                  key: const ValueKey('recovery_repeat_visibility'),
                  tooltip: _obscureRepeat ? 'Show password' : 'Hide password',
                  onPressed: _busy
                      ? null
                      : () => setState(() => _obscureRepeat = !_obscureRepeat),
                  icon: Icon(
                    _obscureRepeat
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Repeat your new password';
                }
                if (value != _password.text) {
                  return 'The passwords do not match';
                }
                return null;
              },
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: Gap.m),
            Text(
              'Use at least 8 characters with uppercase, lowercase and a number.',
              style: TextStyle(color: Palette.subtle(context), fontSize: 12),
            ),
            const SizedBox(height: Gap.l),
            if (_error != null) ...[
              _RecoveryMessage(
                key: const ValueKey('recovery_password_error'),
                text: _error!,
                isError: true,
              ),
              const SizedBox(height: Gap.m),
            ],
            FilledButton(
              key: const ValueKey('recovery_password_submit'),
              onPressed: _busy ? null : _submit,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: _busy
                    ? const _RecoveryProgress(label: 'Updating your account')
                    : const Text(
                        'Save new password',
                        textAlign: TextAlign.center,
                      ),
              ),
            ),
            const SizedBox(height: Gap.s),
            TextButton(
              key: const ValueKey('recovery_password_cancel'),
              onPressed: _busy ? null : _cancel,
              child: const Text(
                'Cancel and sign out',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _RecoveryScaffold extends StatelessWidget {
  const _RecoveryScaffold({
    required this.child,
    this.showBack = false,
    this.onBack,
  });

  final Widget child;
  final bool showBack;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      leading: showBack
          ? IconButton(
              tooltip: 'Back to sign in',
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded),
            )
          : null,
      title: const Text('Account recovery'),
    ),
    body: SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(Gap.l, Gap.l, Gap.l, 32),
            child: child,
          ),
        ),
      ),
    ),
  );
}

class _RecoveryMessage extends StatelessWidget {
  const _RecoveryMessage({super.key, required this.text, this.isError = false});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = isError
        ? colors.onErrorContainer
        : colors.onPrimaryContainer;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(Gap.m),
        decoration: BoxDecoration(
          color: isError ? colors.errorContainer : colors.primaryContainer,
          borderRadius: BorderRadius.circular(Radii.field),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.mark_email_read_outlined,
              color: foreground,
              size: 22,
            ),
            const SizedBox(width: Gap.s),
            Expanded(
              child: Text(text, style: TextStyle(color: foreground)),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecoveryProgress extends StatelessWidget {
  const _RecoveryProgress({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 22,
    child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: label),
  );
}
