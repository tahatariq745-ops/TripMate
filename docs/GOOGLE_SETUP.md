# Enable Google sign-in for TripMate V8

The Google button and Supabase OAuth flow are implemented. A read-only check of this project's public authentication settings on 13 December 2026 found Google disabled and email enabled. Creating the Google OAuth client and saving its credentials in your Supabase dashboard is the remaining owner step.

TripMate checks provider availability only when you tap Google. A disabled provider shows a useful email-sign-in message. A connection failure offers retry; it does not block email login or app startup. Opening Google's page never creates a local fake account: the app waits for Supabase to supply the authenticated session.

## 1. Prepare the Google consent screen

Open [Google Cloud Console](https://console.cloud.google.com/) with the account that should own the project. Select an existing project for TripMate or create one. Open **Google Auth Platform**.

In **Branding**, set the app name to TripMate and provide your support/contact email. If asked for an audience, choose **External** for personal Gmail accounts. For a classroom test, keep the app in **Testing**. In **Audience → Test users**, add the Google addresses that will test it, including yours and your teacher's if needed. Save the changes.

TripMate needs basic sign-in identity: OpenID, email and profile. It does not request Gmail, Drive, Calendar or other private Google data. Do not add unrelated scopes.

Google's current guidance: [OAuth setup](https://developers.google.com/identity/gsi/web/guides/get-google-api-clientid) and [Manage app audience](https://support.google.com/cloud/answer/15549945).

## 2. Create a Web application OAuth client

Open **Google Auth Platform → Clients → Create client**. Choose **Web application** and name it `TripMate Supabase`.

Enter these values for the existing TripMate project:

| Google field | Value |
| --- | --- |
| Authorized JavaScript origins | `http://localhost:8080` |
| Authorized redirect URIs | `https://bdexwvyxjjqmgzbclwgp.supabase.co/auth/v1/callback` |

Create the client. Keep its **Client ID** and **Client secret** for the next step. The redirect URI in Google's console is the Supabase callback above; Supabase handles Google's result and then sends the user back to TripMate.

This release uses Supabase's browser OAuth flow on web and Android. It does not use the native `google_sign_in` package. The Android app opens the system browser and returns through its configured app link.

Reference: [Supabase Google provider setup](https://supabase.com/docs/guides/auth/social-sign-in/auth-google).

## 3. Configure Google in Supabase

Open your existing [Supabase project](https://supabase.com/dashboard/project/bdexwvyxjjqmgzbclwgp). Under **Authentication**, open **Sign In / Providers** (or **Providers**) and select **Google**.

Enable Google sign-in, enter the Web application's Client ID and Client secret, and save. Copy them accurately from the Google client created above.

The secret belongs in this provider configuration. It must not be pasted into Flutter source, a public ZIP, a screenshot or chat. The Flutter app uses its existing public Supabase client configuration.

## 4. Check the return addresses

In **Supabase → Authentication → URL Configuration**, retain the local setup and add the Android return address:

| Setting | Value |
| --- | --- |
| Site URL for your laptop test | `http://localhost:8080` |
| Redirect URLs | `http://localhost:8080/**` |
| Additional Redirect URL for Android | `com.tripmate.app://login-callback/**` |

The wildcard also allows the recovery query string. The app itself returns to `com.tripmate.app://login-callback/`; do not put a wildcard in the app configuration.

The Android manifest and iOS URL scheme in this release already declare `com.tripmate.app`. Native notifications are a separate Android feature; enabling Google does not configure notifications.

For a later hosted web release, register its HTTPS origin in Google, then its exact return address in Supabase. The app derives its web callback from the browser origin, so the production site should have the correct allowlisted URL. See [Supabase redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls).

## 5. Run one complete test

Open Command Prompt in the V8 project folder, stop an earlier Flutter run with `q` if needed, then run:

```bat
flutter run -d chrome --web-port 8080 --no-pub
```

Choose **Sign in → Continue with Google**, select an allowed test account, and complete Google's consent. After the callback, TripMate should show the signed-in application with that account. Refresh the page to verify session restoration. Sign out, start Google again and cancel; TripMate should remain signed out and permit another attempt. The same Google button is available on Sign Up.

Check **Supabase → Authentication → Users** for the resulting Google identity. Opening the browser alone is not a successful sign-in. Automated tests verify the application logic without opening a real Google account; this owner test verifies the external configuration.

## If something does not work

| Result | Check |
| --- | --- |
| “Google sign-in has not been set up” | Google provider enabled, correct credentials saved in this Supabase project. |
| `redirect_uri_mismatch` from Google | Google's redirect URI exactly matches the Supabase HTTPS callback above. |
| `access_denied` or the test account is blocked | The account is allowed by Google's Audience/Test users settings and any university Workspace policy. |
| Return goes to the wrong page or port | Supabase URL allowlist and `--web-port 8080`; leave the Flutter development server running. |
| Android stays in the browser | Supabase native redirect allowlist and a newly rebuilt V8 APK containing the app-link manifest. |
| Network check fails | Retry with a working connection; email sign-in remains available. |

For a public release, complete the provider's current branding/privacy and verification requirements that apply to your audience and scopes. Keep test and production settings deliberate; do not publish client secrets in the application.
