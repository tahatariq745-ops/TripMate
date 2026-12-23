# TripMate V7 — Auth M01.1: password recovery

## Why this update is needed

The live account screenshot shows an email confirmation timestamp. Email verification completed, while the first password sign-in was rejected. That response does not establish which original credential was wrong. This update provides a complete recovery route so the account owner can choose a fresh password and verify sign-in.

## What the user does

1. Keep TripMate running at `http://localhost:8080`.
2. Open **Sign in → Forgot password?** and request a reset for the existing TripMate email address.
3. In the newest reset email, copy the reset button's link and paste it into the **same Chrome window/profile used to request it**. The Flutter preview browser can be separate from the user's normal Chrome profile.
4. Confirm the email displayed on the **Choose a new password** screen.
5. Enter and repeat the new password. Use at least eight characters with uppercase, lowercase, and a number.
6. Save the new password, then sign in with it.

The password belongs to the TripMate account. A Gmail password or Supabase dashboard password does not automatically become the TripMate password.

## Existing Supabase settings

- Site URL: `http://localhost:8080`
- Allowed redirect URL: `http://localhost:8080/**`
- Email provider and email confirmation enabled

The recovery callback uses a `flow=recovery` query marker for routing/help. The marker itself does not authorize a password change. The app requires a recovery session established by Supabase. An invalid callback must not reuse an unrelated account session to display a password-change form.

## What to check on the laptop

- A reset request shows neutral instructions rather than revealing whether an email is registered.
- The newest valid reset link reaches the new-password form in the original browser profile.
- The displayed email matches the account being recovered.
- Mismatched passwords are rejected locally.
- A successful password save returns to sign-in with a success notice.
- Signing in with the new password opens the account.
- The existing signup, sign-in, sign-out, profile editing, and demonstration mode still work.

If email delivery is rate-limited, keep the exact error text and wait as instructed; avoid repeatedly requesting emails. If the link opens the wrong browser, follow the on-screen help. If a link has already been used or expired, request a fresh one. Do not post reset links, passwords, or session tokens in chat.

## Installation and preservation

This is a small update for the existing M01 project. The installer validates payload hashes and existing M01 source hashes before writing files. It preserves source edits by refusing conflicting replacements. Already-applied files are skipped.

The installer does not edit photographs, fonts, theme configuration, `pubspec.yaml`, or `pubspec.lock`. It creates a verified code backup outside the Flutter project. The rollback script refuses to overwrite subsequent source edits.

No live password reset, email delivery, or real-user sign-in was executed in the development environment. Those account checks belong to the owner on the laptop.

## References

- [Supabase Dart: resetPasswordForEmail](https://supabase.com/docs/reference/dart/auth-resetpasswordforemail)
- [Supabase Dart: updateUser](https://supabase.com/docs/reference/dart/auth-updateuser)
- [Supabase PKCE flow](https://supabase.com/docs/guides/auth/sessions/pkce-flow)

## Implementation map

| File | Responsibility |
| --- | --- |
| `lib/screens/auth_recovery.dart` | Reset-email request, cooldown, new/repeated password validation, loading/errors, accessible scrolling. |
| `lib/screens/welcome.dart` | Opens the connected recovery screen from Forgot password and prefills the sign-in email. |
| `lib/auth/supabase_auth_repository.dart` | Calls the Supabase reset-email and password-update APIs; preserves the exact password; translates safe errors. |
| `lib/auth/password_recovery_state.dart` | Tracks a real SDK recovery event and binds optional reload state to the exact project, account, and session. |
| `lib/auth/auth_controller.dart` | Gates recovery, handles account changes, and returns to sign-in after a successful password change. |
| `lib/main.dart` | Captures early callback events, routes to the recovery form/help screen, resets protected navigation, and clears the completed browser callback URL. |

A recovery record lasts at most one hour and stores only a version, user ID, session ID, and timestamp. Supabase authorizes every password update. URL parameters and the saved UI record are not authentication credentials. Session tokens remain managed by the Supabase SDK.

The form shows the session's email before a password is changed. A failed recovery callback in a browser already signed in to another account does not turn that existing account into the reset target. An old update response cannot sign out a newer account/session.

## Validation

See `AUTH_M01_1_QA.md` for the completed automated checks and their limits. A real email and new-password sign-in still require the account owner to perform the steps above.
