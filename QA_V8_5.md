# V8.5 startup visibility patch

V8.4 previously passed 144 tests. The V8.5 patch retains all existing tests and
adds two focused regression tests (reduced motion and interrupted startup).
The new tests and complete suite must be run on a machine with Flutter installed;
the earlier Flutter runtime is no longer available in this workspace. No new
Android APK or physical device test was performed here.

Only startup timing, version labels, and documentation/tests are changed.
Existing palette, logo files, native Android splash, database, API and account
flows remain byte-identical to V8.4. ZIP integrity checked.
