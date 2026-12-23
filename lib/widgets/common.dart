import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/demo_store.dart';
import '../data/local_photos.dart';
import '../models/travel.dart';
import '../theme/app_theme.dart';
import '../theme/font_config.dart';
import '../utils/format.dart';

Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(animatedRoute<T>(page));
PageRouteBuilder<T> animatedRoute<T>(Widget page, {RouteSettings? settings}) =>
    PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionDuration: const Duration(milliseconds: 300),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      transitionsBuilder: (context, animation, secondaryAnimation, child) =>
          MediaQuery.disableAnimationsOf(context)
          ? child
          : FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position:
                    Tween<Offset>(
                      begin: const Offset(.035, 0),
                      end: Offset.zero,
                    ).animate(
                      CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ),
                child: child,
              ),
            ),
    );
void toast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    ) ??
    false;

class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(18, 10, 18, 22),
    this.onRefresh,
  });
  final List<Widget> children;
  final EdgeInsets padding;
  final Future<void> Function()? onRefresh;
  @override
  Widget build(BuildContext context) {
    final scroll = SingleChildScrollView(
      physics: onRefresh == null ? null : const AlwaysScrollableScrollPhysics(),
      padding: padding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
    return onRefresh == null
        ? scroll
        : RefreshIndicator(onRefresh: onRefresh!, child: scroll);
  }
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Gap.m),
    this.onTap,
    this.onLongPress,
    this.color,
  });
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap, onLongPress;
  final Color? color;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220),
    curve: Curves.easeOutCubic,
    decoration: BoxDecoration(
      color: color == Palette.pale
          ? (Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF294438)
                : Palette.pale)
          : color == null || color == Colors.white
          ? Palette.surface(context)
          : color,
      borderRadius: BorderRadius.circular(Radii.card),
      border: Border.all(
        color: Theme.of(context).colorScheme.outlineVariant
            .withValues(alpha: .75),
      ),
      boxShadow: Theme.of(context).brightness == Brightness.light
          ? [
              BoxShadow(
                color: Palette.deep.withValues(alpha: .045),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ]
          : const [],
    ),
    clipBehavior: Clip.antiAlias,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onLongPress: onLongPress,
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onTap});
  final String title;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 13, bottom: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -.4,
            ),
          ),
        ),
        if (action != null)
          TextButton(
            onPressed: onTap,
            child: Text(
              action!,
              style: TextStyle(
                color: Palette.accent(context),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    ),
  );
}

class Pill extends StatelessWidget {
  const Pill(
    this.text, {
    super.key,
    this.icon,
    this.color = Palette.pale,
    this.foreground = Palette.deep,
  });
  final String text;
  final IconData? icon;
  final Color color, foreground;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color == Palette.pale
          ? Theme.of(context).colorScheme.primaryContainer
          : color,
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(
            icon,
            size: 13,
            color: color == Palette.pale && foreground == Palette.deep
                ? Theme.of(context).colorScheme.onPrimaryContainer
                : foreground,
          ),
          const SizedBox(width: 5),
        ],
        Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: color == Palette.pale && foreground == Palette.deep
                ? Theme.of(context).colorScheme.onPrimaryContainer
                : foreground,
          ),
        ),
      ],
    ),
  );
}

class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.color = Palette.pale,
    this.foreground = Palette.deep,
    this.size = 46,
  });
  final IconData icon;
  final Color color, foreground;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    height: size,
    width: size,
    decoration: BoxDecoration(
      color:
          color == Palette.pale &&
              Theme.of(context).brightness == Brightness.dark
          ? Theme.of(context).colorScheme.primaryContainer
          : color,
      borderRadius: BorderRadius.circular(15),
    ),
    child: Icon(
      icon,
      color:
          color == Palette.pale &&
              Theme.of(context).brightness == Brightness.dark
          ? Theme.of(context).colorScheme.onPrimaryContainer
          : foreground,
      size: size * .48,
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState(
    this.icon,
    this.title,
    this.description, {
    super.key,
    this.action,
    this.onAction,
  });
  final IconData icon;
  final String title, description;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Panel(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Column(
        children: [
          IconTile(icon, size: 58),
          const SizedBox(height: 13),
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            description,
            textAlign: TextAlign.center,
            style: TextStyle(color: Palette.subtle(context)),
          ),
          if (action != null && onAction != null) ...[
            const SizedBox(height: 10),
            OutlinedButton(onPressed: onAction, child: Text(action!)),
          ],
        ],
      ),
    ),
  );
}

class DestinationArt extends StatelessWidget {
  const DestinationArt({
    super.key,
    required this.destination,
    required this.store,
    this.height = 160,
    this.assetOverride,
  });
  final String? assetOverride;
  final Destination destination;
  final DemoStore store;
  final double height;
  @override
  Widget build(BuildContext context) {
    // Retain the original photo pixels and fit the frame by cropping, never stretching.
    final asset = assetOverride ?? destination.asset;
    final placeholder = SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Theme.of(context).colorScheme.primaryContainer),
          CustomPaint(painter: const _ContourPainter(landscape: true)),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.landscape_outlined,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                    size: 24,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'No photo available',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (!installedPhotoAssets.contains(asset)) {
      if (assetOverride == null &&
          store.onlinePhotos &&
          destination.photo != null) {
        return Image.network(
          destination.photo!,
          height: height,
          width: double.infinity,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
          semanticLabel: destination.name,
          frameBuilder: (context, child, frame, wasSync) =>
              frame == null ? placeholder : child,
          errorBuilder: (context, error, stack) => placeholder,
        );
      }
      return placeholder;
    }
    return Image.asset(
      'assets/images/$asset.jpg',
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
      alignment: const Alignment(0, -.08),
      filterQuality: FilterQuality.high,
      semanticLabel: assetOverride == null
          ? '${destination.name} landscape'
          : 'Travel inspiration',
      errorBuilder: (context, error, stack) => placeholder,
    );
  }
}

/// Compact journey list card, deliberately distinct from the Home hero.
class TripCard extends StatelessWidget {
  const TripCard({
    super.key,
    required this.trip,
    required this.store,
    required this.onTap,
    this.onEdit,
  });
  final Trip trip;
  final DemoStore store;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  void actions(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.luggage_outlined),
            title: Text(trip.title),
            subtitle: const Text('Trip actions'),
          ),
          ListTile(
            leading: const Icon(Icons.arrow_forward),
            title: const Text('Open trip'),
            onTap: () {
              Navigator.pop(c);
              onTap();
            },
          ),
          if (onEdit != null)
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit trip'),
              onTap: () {
                Navigator.pop(c);
                onEdit!();
              },
            ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Panel(
    onTap: onTap,
    onLongPress: () => actions(context),
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SizedBox(
                width: 76,
                child: DestinationArt(
                  destination: trip.destination,
                  store: store,
                  height: 85,
                ),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tripCountdown(trip, DateTime.now()),
                    style: TextStyle(
                      color: Palette.accent(context),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    trip.title,
                    style: editorialTitle(context, size: 19),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${shortDate(trip.start)} – ${shortDate(trip.end)}',
                    style: TextStyle(
                      color: Palette.subtle(context),
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    trip.group
                        ? '${trip.members.length} travellers'
                        : 'Solo traveller',
                    style: TextStyle(
                      color: Palette.subtle(context),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Trip actions',
              onPressed: () => actions(context),
              icon: const Icon(Icons.more_vert),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        const SizedBox(height: 11),
        Row(
          children: [
            Expanded(
              child: Text(
                'Ready for departure',
                style: TextStyle(fontSize: 11, color: Palette.subtle(context)),
              ),
            ),
            Text(
              '${(trip.readiness * 100).round()}%',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: Palette.accent(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        AnimatedProgress(
          value: trip.readiness,
          minHeight: 5,
          color: Palette.accent(context),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              color: Palette.accent(context),
              size: 16,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${money((trip.budget - trip.budgetSpent).abs())} ${trip.budgetSpent > trip.budget ? 'over budget' : 'left in budget'}',
                style: TextStyle(
                  fontSize: 11,
                  color: trip.budgetSpent > trip.budget
                      ? Theme.of(context).colorScheme.error
                      : Palette.subtle(context),
                ),
              ),
            ),
            Icon(Icons.chevron_right, color: Palette.accent(context), size: 19),
          ],
        ),
      ],
    ),
  );
}

class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final String title, subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Panel(
    onTap: onTap,
    padding: const EdgeInsets.all(13),
    child: Row(
      children: [
        IconTile(icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(fontSize: 12, color: Palette.subtle(context)),
              ),
            ],
          ),
        ),
        if (trailing != null)
          trailing!
        else if (onTap != null)
          Icon(Icons.chevron_right, color: Palette.subtle(context)),
      ],
    ),
  );
}

class PageIntro extends StatelessWidget {
  const PageIntro(this.title, this.subtitle, {super.key});
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: editorialTitle(context, size: 29)),
      const SizedBox(height: 7),
      Text(
        subtitle,
        style: TextStyle(
          fontSize: 14,
          color: Palette.subtle(context),
          height: 1.4,
        ),
      ),
      const SizedBox(height: 13),
    ],
  );
}

class DemoNote extends StatelessWidget {
  const DemoNote(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF294438)
          : Palette.pale,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.info_outline_rounded,
          color: Palette.accent(context),
          size: 18,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              fontSize: 12,
              color: Palette.accent(context),
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Original TripMate pin, mountain and trail mark, shared across app and launcher.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 48, this.standalone = false});
  final double size;
  final bool standalone;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: DecoratedBox(
      decoration: standalone
          ? const BoxDecoration()
          : BoxDecoration(
              color: Palette.deep,
              borderRadius: BorderRadius.circular(size * .27),
            ),
      child: Padding(
        padding: EdgeInsets.all(standalone ? 0 : size * .13),
        child: Image.asset(
          standalone
              ? 'assets/branding/mark_dark.png'
              : 'assets/branding/mark_light.png',
          fit: BoxFit.contain,
          semanticLabel: 'TripMate mountain and location pin',
        ),
      ),
    ),
  );
}

/// Full-bleed branding, also used during database/session startup.
class TripLaunchSurface extends StatelessWidget {
  const TripLaunchSurface({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Palette.launchBottom,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
      systemStatusBarContrastEnforced: false,
    ),
    child: Scaffold(
      backgroundColor: Palette.launchMiddle,
      body: SizedBox.expand(
        child: DecoratedBox(
          key: const ValueKey('tripmate_launch_gradient'),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Palette.launchTop,
                Palette.launchMiddle,
                Palette.launchBottom,
              ],
              stops: [0, .48, 1],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(color: Palette.launchInk),
                  textAlign: TextAlign.center,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.first,
    this.last,
  });
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? first, last;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () async {
      final min = first ?? DateTime(2020);
      final max = last ?? DateTime(2100);
      final initial = value.isBefore(min)
          ? min
          : value.isAfter(max)
          ? max
          : value;
      final d = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: min,
        lastDate: max,
      );
      if (d != null) onChanged(d);
    },
    icon: const Icon(Icons.calendar_today_outlined, size: 18),
    label: Text('$label: ${dateLabel(value)}', textAlign: TextAlign.center),
  );
}

class TimeField extends StatelessWidget {
  const TimeField({super.key, required this.value, required this.onChanged});
  final TimeOfDay value;
  final ValueChanged<TimeOfDay> onChanged;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () async {
      final t = await showTimePicker(context: context, initialTime: value);
      if (t != null) onChanged(t);
    },
    icon: const Icon(Icons.schedule),
    label: Text(value.format(context)),
  );
}

String? requiredText(String? v) =>
    v == null || v.trim().isEmpty ? 'Please enter a value' : null;

class AnimatedRing extends StatelessWidget {
  const AnimatedRing({super.key, required this.value, this.strokeWidth = 8});
  final double value, strokeWidth;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0).toDouble()),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 420),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => CircularProgressIndicator(
      value: v,
      strokeWidth: strokeWidth,
      backgroundColor: Theme.of(context).colorScheme.outlineVariant,
      color: Palette.accent(context),
      strokeCap: StrokeCap.round,
    ),
  );
}

class AnimatedProgress extends StatelessWidget {
  const AnimatedProgress({
    super.key,
    required this.value,
    this.minHeight = 8,
    this.color,
    this.background,
  });
  final double value, minHeight;
  final Color? color, background;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0).toDouble()),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 450),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => LinearProgressIndicator(
      value: v,
      minHeight: minHeight,
      color: color ?? Palette.accent(context),
      backgroundColor:
          background ?? Theme.of(context).colorScheme.outlineVariant,
    ),
  );
}

/// Shared editorial typography: platform serif fallback, no extra font package.
TextStyle editorialTitle(
  BuildContext context, {
  double size = 30,
  Color? color,
}) => TextStyle(
  fontFamily: editorialFont,
  fontFamilyFallback: const ['Georgia', 'Noto Serif'],
  fontWeight: customFontsInstalled ? FontWeight.w400 : FontWeight.w700,
  fontSize: size,
  height: 1.10,
  letterSpacing: -.7,
  color: color ?? Theme.of(context).colorScheme.onSurface,
);

/// The soft curved photo edge from the approved TripMate concept.
class ScenicHeader extends StatelessWidget {
  const ScenicHeader({
    super.key,
    required this.store,
    required this.destination,
    this.height = 180,
    this.child,
    this.rounded = false,
    this.assetOverride,
  });
  final String? assetOverride;
  final DemoStore store;
  final Destination destination;
  final double height;
  final Widget? child;
  final bool rounded;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.vertical(top: Radius.circular(rounded ? 22 : 0)),
    child: ClipPath(
      clipper: const _ScenicCurve(),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DestinationArt(
              destination: destination,
              store: store,
              height: height,
              assetOverride: assetOverride,
            ),
            if (child != null) ...[
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xB0123027)],
                  ),
                ),
              ),
              Positioned(left: 16, right: 16, bottom: 35, child: child!),
            ],
          ],
        ),
      ),
    ),
  );
}

class _ScenicCurve extends CustomClipper<Path> {
  const _ScenicCurve();
  @override
  Path getClip(Size s) => Path()
    ..lineTo(0, s.height - 23)
    ..cubicTo(
      s.width * .26,
      s.height - 52,
      s.width * .39,
      s.height + 9,
      s.width * .65,
      s.height - 23,
    )
    ..quadraticBezierTo(s.width * .87, s.height - 48, s.width, s.height - 21)
    ..lineTo(s.width, 0)
    ..close();
  @override
  bool shouldReclip(covariant _ScenicCurve oldClipper) => false;
}

/// Subtle organic landscape decoration on dark-green summary cards.
class ForestBanner extends StatelessWidget {
  const ForestBanner({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.landscape = false,
  });
  final Widget child;
  final EdgeInsets padding;
  final bool landscape;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(21),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF155548), Color(0xFF09392F)],
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(painter: _ContourPainter(landscape: landscape)),
        ),
        Padding(padding: padding, child: child),
      ],
    ),
  );
}

class _ContourPainter extends CustomPainter {
  const _ContourPainter({required this.landscape});
  final bool landscape;
  @override
  void paint(Canvas c, Size s) {
    if (landscape) {
      // Decorative overlapping ridges, not a map or a real location.
      for (var i = 0; i < 4; i++) {
        final y = s.height * (.24 + i * .16);
        final path = Path()
          ..moveTo(0, s.height)
          ..lineTo(0, y + s.height * .16)
          ..quadraticBezierTo(
            s.width * .10,
            y - s.height * .10,
            s.width * .21,
            y + s.height * .03,
          )
          ..quadraticBezierTo(
            s.width * .32,
            y - s.height * .24,
            s.width * .43,
            y - s.height * .07,
          )
          ..quadraticBezierTo(
            s.width * .53,
            y + s.height * .16,
            s.width * .66,
            y - s.height * .08,
          )
          ..quadraticBezierTo(
            s.width * .78,
            y - s.height * .24,
            s.width * .88,
            y + s.height * .06,
          )
          ..lineTo(s.width, y + s.height * .10)
          ..lineTo(s.width, s.height)
          ..close();
        c.drawPath(
          path,
          Paint()..color = Color.fromARGB(12 + i * 7, 167, 212, 180),
        );
      }
      c.drawCircle(
        Offset(s.width * .84, s.height * .17),
        s.shortestSide * .07,
        Paint()..color = const Color(0x44E2B45E),
      );
    }
    final p = Paint()
      ..color = const Color(0x227BD0A4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (int i = 0; i < 5; i++) {
      final y = s.height - 8 - i * 6.0;
      c.drawPath(
        Path()
          ..moveTo(0, y)
          ..cubicTo(
            s.width * .38,
            y - 22,
            s.width * .55,
            y + 26,
            s.width,
            y - 9,
          ),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ContourPainter oldDelegate) =>
      oldDelegate.landscape != landscape;
}

/// Multicolour G for the offline Google sign-in UI preview (not OAuth).
class GoogleMark extends StatelessWidget {
  const GoogleMark({super.key, this.size = 22});
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Google',
    child: CustomPaint(
      size: Size.square(size),
      painter: const _GooglePainter(),
    ),
  );
}

class _GooglePainter extends CustomPainter {
  const _GooglePainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.1;
    const r = Rect.fromLTWH(3, 3, 18, 18);
    p.color = const Color(0xFF4285F4);
    canvas.drawArc(r, 0, .82, false, p);
    p.color = const Color(0xFF34A853);
    canvas.drawArc(r, .82, 1.75, false, p);
    p.color = const Color(0xFFFBBC05);
    canvas.drawArc(r, 2.57, 1.14, false, p);
    p.color = const Color(0xFFEA4335);
    canvas.drawArc(r, 3.71, 2.08, false, p);
    p.color = const Color(0xFF4285F4);
    canvas.drawLine(const Offset(12, 12), const Offset(22, 12), p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GooglePainter oldDelegate) => false;
}

/// Lightweight, one-shot entrance animation using only Flutter's SDK.
class SoftEntrance extends StatelessWidget {
  const SoftEntrance({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 380),
  });
  final Widget child;
  final Duration duration;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: duration,
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - value)),
          child: child,
        ),
      ),
    );
  }
}
