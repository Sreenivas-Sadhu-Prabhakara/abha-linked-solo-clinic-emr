import 'package:flutter/material.dart';

/// The look of the app, built for one specific situation: a doctor at a desk
/// or beside a bed, with a patient in front of them and two minutes to write
/// up a visit on a phone or a tablet.
///
/// That drives the choices here: calm colours, generous tap targets, and one
/// strongly marked warning colour reserved for the two things that must never
/// be missed — an amendment, and anything unverified.
///
/// No custom fonts and no font downloads: the platform's own typeface, so the
/// app renders identically with the network off, which is the whole promise.
class AppTheme {
  AppTheme._();

  /// The one brand colour. A clinical teal, not a medical red.
  static const Color accent = Color(0xFF156F7A);

  /// Marks an amendment, a superseded version, and "not verified". Used for
  /// nothing else, so it always means "read this".
  static const Color flagInk = Color(0xFFB45309);

  /// A current, standing record.
  static const Color currentInk = Color(0xFF15803D);

  /// Nothing smaller than this is ever tapped.
  static const double tapTarget = 52;

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      // Written out style by style rather than scaled by a factor, so the
      // result does not depend on which typography the platform supplies.
      textTheme: base.textTheme.copyWith(
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontSize: 25,
          fontWeight: FontWeight.w700,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontSize: 21,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 16),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 15),
        labelLarge: base.textTheme.labelLarge?.copyWith(fontSize: 16),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(tapTarget),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(tapTarget),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 16,
        ),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide.none,
        ),
        labelStyle: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant),
      ),
      listTileTheme: const ListTileThemeData(
        minVerticalPadding: 12,
        horizontalTitleGap: 12,
      ),
      dividerTheme: const DividerThemeData(space: 1, thickness: 1),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// The warning colour, lightened for a dark background.
  static Color flag(ColorScheme scheme) => scheme.brightness == Brightness.dark
      ? const Color(0xFFF0A35A)
      : flagInk;

  /// The "this version stands" colour.
  static Color current(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? const Color(0xFF7BDCA0)
      : currentInk;
}

/// A boxed line of text that the reader is not allowed to skim past.
///
/// Used for the three standing warnings in this app: not connected to ABDM,
/// an ABHA number is not verified, and this version has been superseded.
class NoticeBox extends StatelessWidget {
  const NoticeBox({
    required this.text,
    this.icon = Icons.info_outline,
    this.tone = NoticeTone.neutral,
    this.title,
    super.key,
  });

  final String text;
  final String? title;
  final IconData icon;
  final NoticeTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = switch (tone) {
      NoticeTone.neutral => scheme.onSurfaceVariant,
      NoticeTone.warn => AppTheme.flag(scheme),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: ink, width: 4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 20, color: ink),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (title != null)
                  Text(
                    title!,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: ink,
                    ),
                  ),
                Text(text, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum NoticeTone { neutral, warn }
