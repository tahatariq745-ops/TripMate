import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/screens/welcome.dart';
import 'package:tripmate/theme/app_theme.dart';
import 'package:tripmate/widgets/common.dart';

void main() {
  test('V8.2 light backgrounds are restored, dark mode remains distinct', () {
    final light = tripTheme();
    final dark = tripTheme(dark: true);
    expect(light.scaffoldBackgroundColor, const Color(0xFFF7F5EF));
    expect(light.colorScheme.surface, const Color(0xFFFFFDFA));
    expect(Palette.line, const Color(0xFFDAD5C9));
    expect(Palette.pale, const Color(0xFFE6EBD9));
    expect(dark.scaffoldBackgroundColor, Palette.night);
    expect(light.colorScheme.onSurface, Palette.ink);
  });

  for (final dark in [false, true]) {
    testWidgets('Gradient splash is branded and scroll-safe (dark: $dark)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      var finished = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: tripTheme(dark: dark),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: SplashScreen(onFinished: () => finished++),
        ),
      );
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find.byKey(const ValueKey('tripmate_launch_gradient')),
                  )
                  .decoration
              as BoxDecoration;
      final gradient = decoration.gradient as LinearGradient;
      expect(gradient.colors, [
        Palette.launchTop,
        Palette.launchMiddle,
        Palette.launchBottom,
      ]);
      final brand = tester.widget<BrandMark>(find.byType(BrandMark));
      expect(brand.standalone, isTrue);
      expect(
        tester.widget<Image>(find.byType(Image)).image,
        const AssetImage('assets/branding/mark_dark.png'),
      );
      final bars = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
      );
      expect(bars.value.statusBarIconBrightness, Brightness.dark);
      expect(find.text('TripMate'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(finished, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Android reduced motion does not skip the gradient splash', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    var finished = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(),
        home: SplashScreen(onFinished: () => finished++),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(finished, 0);
    expect(find.byKey(const ValueKey('tripmate_launch_gradient')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1700));
    expect(finished, 0);
    await tester.pumpAndSettle();
    expect(finished, 1);
  });

  testWidgets('Interrupted startup restarts the visible splash interval', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var finished = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(),
        home: SplashScreen(onFinished: () => finished++),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(seconds: 4));
    expect(finished, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(finished, 0);
    await tester.pumpAndSettle();
    expect(finished, 1);
  });
}
