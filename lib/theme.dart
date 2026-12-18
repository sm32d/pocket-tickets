import 'package:material_ui/material_ui.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

/// Material 3 Expressive: vivid colour roles, the 2025 typography with its
/// emphasised styles, the package's Expressive buttons, floating action
/// button and loading indicator, and grouped lists. Motion uses its spring
/// tokens (see [SpringCurve]).

const _jiraBlue = Color(0xFF0052CC);
const expressive = StyleVariant.material3Expressive;

/// Android's Material You colours as ARGB values named like `primary_dark`,
/// or null where it has none to give.
Future<Map<String, int>?> systemColors() async {
  try {
    return await const MethodChannel('jira_mobile/theme')
        .invokeMapMethod<String, int>('systemColors');
  } on MissingPluginException {
    return null; // tests
  } on PlatformException {
    return null;
  }
}

/// See-through system bars, so the app's own colours reach the screen edges.
/// Android shades the three-button bar, so that content scrolling under it
/// does not clash with the buttons. [shaded] turns that off where a bar of
/// the app's own sits behind them.
SystemUiOverlayStyle systemBars(Brightness brightness, {bool shaded = true}) {
  final icons =
      brightness == Brightness.dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarBrightness: brightness,
    statusBarIconBrightness: icons,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: shaded,
  );
}

/// A [Curve] that follows one of Material's [Springs], so a spatial move
/// settles the way the spec describes. Pair it with [duration].
class SpringCurve extends Curve {
  SpringCurve(this.spring)
      : _simulation = SpringSimulation(spring, 0, 1, 0),
        duration = _settle(spring);

  final SpringDescription spring;
  final SpringSimulation _simulation;

  /// How long the spring takes to settle.
  final Duration duration;

  static Duration _settle(SpringDescription spring) {
    final simulation = SpringSimulation(spring, 0, 1, 0);
    var ms = 0;
    while (!simulation.isDone(ms / 1000) && ms < 2000) {
      ms += 10;
    }
    return Duration(milliseconds: ms);
  }

  @override
  double transformInternal(double t) =>
      _simulation.x(t * duration.inMilliseconds / 1000);
}

/// Spatial spring for things that move or resize.
final spatialSpring = SpringCurve(Springs.expressiveFastSpatial);

/// Outer and inner corners of a grouped list.
const groupRadius = Radius.circular(24);
const joinRadius = Radius.circular(6);

/// Gap between the items of a group.
const groupGap = 3.0;

/// Corners for item [index] of a group of [count].
BorderRadius groupShape(int index, int count) => BorderRadius.vertical(
      top: index == 0 ? groupRadius : joinRadius,
      bottom: index == count - 1 ? groupRadius : joinRadius,
    );

/// Search fields are pills; other fields keep the theme's softer corners.
InputDecoration searchDecoration(
  BuildContext context, {
  required String hint,
  Widget? suffixIcon,
}) {
  OutlineInputBorder pill([BorderSide side = BorderSide.none]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(32),
        borderSide: side,
      );
  return InputDecoration(
    hintText: hint,
    prefixIcon: const Icon(Icons.search_outlined),
    suffixIcon: suffixIcon,
    border: pill(),
    enabledBorder: pill(),
    focusedBorder: pill(
      BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
    ),
  );
}

/// Colours that carry meaning, as tonal roles for the current brightness,
/// so they stay readable in light and dark. Errors use the scheme's own.
class SignalColors extends ThemeExtension<SignalColors> {
  const SignalColors({
    required this.done,
    required this.warning,
    required this.low,
  });

  final ColorScheme done;
  final ColorScheme warning;
  final ColorScheme low;

  static SignalColors forBrightness(Brightness brightness) {
    ColorScheme tones(Color seed) =>
        ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    return SignalColors(
      done: tones(Colors.green),
      warning: tones(Colors.orange),
      low: tones(Colors.blue),
    );
  }

  static SignalColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<SignalColors>() ?? forBrightness(theme.brightness);
  }

  @override
  SignalColors copyWith() => this;

  @override
  SignalColors lerp(SignalColors? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// Fills the chosen row of a menu.
ButtonStyle chosenMenuItem(ColorScheme scheme) => MenuItemButton.styleFrom(
      backgroundColor: scheme.tertiaryContainer,
      foregroundColor: scheme.onTertiaryContainer,
      iconColor: scheme.onTertiaryContainer,
    );

/// The system's own colours where it has them, else a scheme from Jira blue.
ColorScheme _scheme(Brightness brightness, Map<String, int>? system) {
  final seed = system?['primary_light'];
  final scheme = ColorScheme.fromSeed(
    seedColor: seed == null ? _jiraBlue : Color(seed),
    brightness: brightness,
    // For system colours this only fills roles Android does not name.
    dynamicSchemeVariant: seed == null
        ? DynamicSchemeVariant.vibrant
        : DynamicSchemeVariant.tonalSpot,
  );
  if (system == null) return scheme;

  final dark = brightness == Brightness.dark;
  Color? pick(String role, {bool inverse = false}) {
    final argb = system['${role}_${dark != inverse ? 'dark' : 'light'}'];
    return argb == null ? null : Color(argb);
  }

  // A null leaves the seeded colour in place.
  return scheme.copyWith(
    primary: pick('primary'),
    onPrimary: pick('on_primary'),
    primaryContainer: pick('primary_container'),
    onPrimaryContainer: pick('on_primary_container'),
    secondary: pick('secondary'),
    onSecondary: pick('on_secondary'),
    secondaryContainer: pick('secondary_container'),
    onSecondaryContainer: pick('on_secondary_container'),
    tertiary: pick('tertiary'),
    onTertiary: pick('on_tertiary'),
    tertiaryContainer: pick('tertiary_container'),
    onTertiaryContainer: pick('on_tertiary_container'),
    error: pick('error'),
    onError: pick('on_error'),
    errorContainer: pick('error_container'),
    onErrorContainer: pick('on_error_container'),
    surface: pick('surface'),
    onSurface: pick('on_surface'),
    onSurfaceVariant: pick('on_surface_variant'),
    surfaceDim: pick('surface_dim'),
    surfaceBright: pick('surface_bright'),
    surfaceContainerLowest: pick('surface_container_lowest'),
    surfaceContainerLow: pick('surface_container_low'),
    surfaceContainer: pick('surface_container'),
    surfaceContainerHigh: pick('surface_container_high'),
    surfaceContainerHighest: pick('surface_container_highest'),
    outline: pick('outline'),
    outlineVariant: pick('outline_variant'),
    surfaceTint: pick('primary'),
    inversePrimary: pick('primary', inverse: true),
    inverseSurface: pick('surface', inverse: true),
    onInverseSurface: pick('on_surface', inverse: true),
  );
}

ThemeData expressiveTheme(Brightness brightness, [Map<String, int>? system]) {
  final scheme = _scheme(brightness, system);
  final base = ThemeData(
    colorScheme: scheme,
    typography: Typography.material2025(colorScheme: scheme),
  );
  final text = base.textTheme;

  OutlineInputBorder field(Color color, [double width = 0]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: width == 0
            ? BorderSide.none
            : BorderSide(color: color, width: width),
      );

  return base.copyWith(
    extensions: [SignalColors.forBrightness(brightness)],
    // Headings and titles take the emphasised styles.
    textTheme: text.copyWith(
      headlineMedium: text.headlineMediumEmphasized,
      headlineSmall: text.headlineSmallEmphasized,
      titleLarge: text.titleLargeEmphasized,
      titleMedium: text.titleMediumEmphasized,
      titleSmall: text.titleSmallEmphasized,
      labelLarge: text.labelLargeEmphasized,
    ),
    appBarTheme: AppBarTheme(
      toolbarHeight: 72,
      titleTextStyle: text.headlineSmallEmphasized
          ?.copyWith(color: scheme.onSurface, fontSize: 28),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(groupRadius),
      ),
    ),
    // The package's Expressive buttons: sizes, and shapes that morph
    // when pressed.
    filledButtonTheme: const FilledButtonThemeData(variant: expressive),
    elevatedButtonTheme: const ElevatedButtonThemeData(variant: expressive),
    outlinedButtonTheme: const OutlinedButtonThemeData(variant: expressive),
    textButtonTheme: const TextButtonThemeData(variant: expressive),
    iconButtonTheme: const IconButtonThemeData(variant: expressive),
    floatingActionButtonTheme:
        const FloatingActionButtonThemeData(variant: expressive),
    loadingIndicatorTheme: const LoadingIndicatorThemeData(),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide.none,
      backgroundColor: scheme.surfaceContainerHigh,
      selectedColor: scheme.secondaryContainer,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      border: field(scheme.outline),
      enabledBorder: field(scheme.outline),
      focusedBorder: field(scheme.primary, 2),
      errorBorder: field(scheme.error, 1),
    ),
    // Menus: a soft container holding separate rounded rows.
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        elevation: const WidgetStatePropertyAll(6),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(200, 52)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        textStyle: WidgetStatePropertyAll(
          text.titleSmall?.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.secondaryContainer,
    ),
    // Material's default inverts the theme, which glares in dark mode.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.secondaryContainer,
      contentTextStyle:
          text.bodyMedium?.copyWith(color: scheme.onSecondaryContainer),
      actionTextColor: scheme.primary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    // The newer progress indicator shapes are still opt-in.
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      // ignore: deprecated_member_use
      year2023: false,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      },
    ),
  );
}
