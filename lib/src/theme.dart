import 'config.dart';
import 'material.dart';

/// Changes to the partner's look made in code. Anything left null comes from the partner's settings.
///
/// Fonts are used by family name, as declared in the partner app's `pubspec.yaml`. A family the app doesn't
/// bundle falls back to the font of the app's own theme.
class StylzThemeOverrides {
  const StylzThemeOverrides({
    this.primary,
    this.onPrimary,
    this.accent,
    this.surface,
    this.surfaceMuted,
    this.text,
    this.textMuted,
    this.border,
    this.headingFont,
    this.bodyFont,
    this.cornerRadius,
    this.logo,
  });

  final Color? primary;
  final Color? onPrimary;
  final Color? accent;
  final Color? surface;
  final Color? surfaceMuted;
  final Color? text;
  final Color? textMuted;
  final Color? border;
  final String? headingFont;
  final String? bodyFont;
  final double? cornerRadius;

  /// Shown on SDK screens. Needed when the logo in the partner's settings is an SVG, which Flutter can't draw.
  final ImageProvider? logo;
}

/// The look of SDK widgets. Read it with [StylzTheme.of]; Material widgets inside an SDK screen already follow it.
class StylzTheme {
  StylzTheme._({
    required this.primary,
    required this.onPrimary,
    required this.accent,
    required this.surface,
    required this.surfaceMuted,
    required this.text,
    required this.textMuted,
    required this.border,
    required this.headingFont,
    required this.bodyFont,
    required this.appFont,
    required this.cornerRadius,
  });

  factory StylzTheme.resolve(StylzBrand? brand, StylzThemeOverrides overrides, {String? appFont}) {
    Color pick(Color? override, String name, Color fallback) =>
        override ?? brand?.colors[name] ?? fallback;
    return StylzTheme._(
      primary: pick(overrides.primary, 'primary', const Color(0xFF1F1F1F)),
      onPrimary: pick(overrides.onPrimary, 'onPrimary', const Color(0xFFFFFFFF)),
      accent: pick(overrides.accent, 'accent', const Color(0xFF1F1F1F)),
      surface: pick(overrides.surface, 'surface', const Color(0xFFFFFFFF)),
      surfaceMuted: pick(overrides.surfaceMuted, 'surfaceMuted', const Color(0xFFF4F4F4)),
      text: pick(overrides.text, 'text', const Color(0xFF1F1F1F)),
      textMuted: pick(overrides.textMuted, 'textMuted', const Color(0xFF6B6B6B)),
      border: pick(overrides.border, 'border', const Color(0xFFE0E0E0)),
      headingFont: overrides.headingFont ?? brand?.headingFont,
      bodyFont: overrides.bodyFont ?? brand?.bodyFont,
      appFont: appFont,
      cornerRadius: overrides.cornerRadius ?? brand?.cornerRadius ?? 8,
    );
  }

  static StylzTheme of(BuildContext context) =>
      maybeOf(context) ?? StylzTheme.resolve(null, const StylzThemeOverrides());

  static StylzTheme? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_InheritedStylzTheme>()?.theme;

  static const error = Color(0xFFB3261E);

  final Color primary;
  final Color onPrimary;
  final Color accent;
  final Color surface;
  final Color surfaceMuted;
  final Color text;
  final Color textMuted;
  final Color border;
  final String? headingFont;
  final String? bodyFont;

  /// The partner app's own font, used where the other two aren't bundled.
  final String? appFont;
  final double cornerRadius;

  BorderRadius get corners => BorderRadius.circular(cornerRadius);

  TextStyle get heading => _style(headingFont, 24, FontWeight.w600, 1.25);
  TextStyle get title => _style(headingFont, 18, FontWeight.w600, 1.3);
  TextStyle get body => _style(bodyFont, 15, FontWeight.w400, 1.45);
  TextStyle get bodyMuted => body.copyWith(color: textMuted);
  TextStyle get label => _style(bodyFont, 15, FontWeight.w600, 1.3);
  TextStyle get small => _style(bodyFont, 13, FontWeight.w400, 1.4);
  TextStyle get smallMuted => small.copyWith(color: textMuted);

  TextStyle _style(String? font, double size, FontWeight weight, double height) => TextStyle(
        fontFamily: font ?? appFont,
        fontFamilyFallback: [if (font != null && appFont != null) appFont!],
        fontSize: size,
        fontWeight: weight,
        height: height,
        color: text,
        letterSpacing: 0,
        decoration: TextDecoration.none,
      );

  late final ThemeData _material = _buildMaterial();

  ThemeData _buildMaterial() {
    final brightness = ThemeData.estimateBrightnessForColor(surface);
    final scheme = ColorScheme.fromSeed(seedColor: primary, brightness: brightness).copyWith(
      primary: primary,
      onPrimary: onPrimary,
      secondary: accent,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: textMuted,
      surfaceTint: Colors.transparent,
      outline: border,
      outlineVariant: border,
      error: error,
    );
    OutlineInputBorder outline(Color color, [double width = 1]) => OutlineInputBorder(
          borderRadius: corners,
          borderSide: BorderSide(color: color, width: width),
        );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: surface,
      canvasColor: surface,
      dividerColor: border,
      textTheme: TextTheme(
        headlineSmall: heading,
        titleLarge: title,
        titleMedium: label,
        bodyLarge: body,
        bodyMedium: body,
        bodySmall: small,
        labelLarge: label,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        hintStyle: bodyMuted,
        labelStyle: bodyMuted,
        errorMaxLines: 3,
        border: outline(border),
        enabledBorder: outline(border),
        focusedBorder: outline(primary, 2),
        errorBorder: outline(error),
        focusedErrorBorder: outline(error, 2),
      ),
      textSelectionTheme: TextSelectionThemeData(cursorColor: primary),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
    );
  }
}

/// Applies [theme] to [child] and nothing else in the app.
class StylzThemed extends StatelessWidget {
  const StylzThemed({super.key, required this.theme, required this.child});

  final StylzTheme theme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final themed = _InheritedStylzTheme(
      theme: theme,
      child: Theme(
        data: theme._material,
        child: DefaultTextStyle(
          style: theme.body,
          child: IconTheme(data: IconThemeData(color: theme.text), child: child),
        ),
      ),
    );
    return _withLocalizations(context, themed);
  }
}

/// The cut, copy and paste menu for an SDK text field. Pass it as `contextMenuBuilder`: Flutter shows the menu
/// outside the SDK's screen, where the default one fails in an app that isn't built with `flutter/material.dart`.
Widget stylzContextMenu(BuildContext context, EditableTextState field) => _withLocalizations(
      context,
      AdaptiveTextSelectionToolbar.editableText(editableTextState: field),
    );

Widget _withLocalizations(BuildContext context, Widget child) {
  if (Localizations.of<MaterialLocalizations>(context, MaterialLocalizations) != null) return child;
  return Localizations.override(
    context: context,
    delegates: const [
      DefaultMaterialLocalizations.delegate,
      DefaultCupertinoLocalizations.delegate,
    ],
    child: child,
  );
}

/// The font the partner app uses at [context].
String? appFontAt(BuildContext context) {
  final nearby = DefaultTextStyle.of(context).style.fontFamily;
  // Flutter's warning style, which is what text outside any Material widget gets.
  if (nearby != null && nearby != 'monospace') return nearby;
  return Theme.of(context).textTheme.bodyMedium?.fontFamily;
}

class _InheritedStylzTheme extends InheritedWidget {
  const _InheritedStylzTheme({required this.theme, required super.child});

  final StylzTheme theme;

  @override
  bool updateShouldNotify(_InheritedStylzTheme oldWidget) => theme != oldWidget.theme;
}
