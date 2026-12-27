import 'package:material_ui/material_ui.dart';

import '../models.dart' as m;
import '../palette.dart';

/// 화면은 잉크색과 중립색만 쓰고, 색은 카테고리와 결과(달성/실패)에만 쓴다.
class Tone {
  const Tone._(this.bg, this.card, this.ink, this.sub, this.line, this.done, this.failed);
  final Color bg, card, ink, sub, line, done, failed;

  static const light = Tone._(
    Color(0xFFF1F3F6),
    Color(0xFFFFFFFF),
    Color(0xFF17202C),
    Color(0xFF5C6776),
    Color(0xFFE1E5EA),
    Color(0xFF008A17),
    Color(0xFFC9302F),
  );
  static const dark = Tone._(
    Color(0xFF0F1317),
    Color(0xFF1A2027),
    Color(0xFFEEF2F6),
    Color(0xFF9DA8B5),
    Color(0xFF2D353F),
    Color(0xFF0AAC23),
    Color(0xFFF07677),
  );

  static Tone of(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? dark : light;
}

Color categoryColor(BuildContext c, m.Category cat) {
  final slot = paletteSlot(cat.color);
  if (slot == null) return Color(cat.color);
  final (light, dark) = categoryColors[slot];
  return Color(Theme.of(c).brightness == Brightness.dark ? dark : light);
}

/// 숫자가 바뀌어도 흔들리지 않게 폭을 고정한다.
const tabular = [FontFeature.tabularFigures()];

ThemeData plannerTheme(Brightness b) {
  final k = b == Brightness.dark ? Tone.dark : Tone.light;
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF3A4A60), brightness: b).copyWith(
    primary: k.ink,
    onPrimary: k.card,
    primaryContainer: k.line,
    onPrimaryContainer: k.ink,
    secondaryContainer: k.ink,
    onSecondaryContainer: k.card,
    surface: k.bg,
    onSurface: k.ink,
    onSurfaceVariant: k.sub,
    surfaceContainerLowest: k.card,
    surfaceContainerLow: k.card,
    surfaceContainer: k.card,
    surfaceContainerHigh: k.card,
    surfaceContainerHighest: k.line,
    outline: k.sub,
    outlineVariant: k.line,
    error: k.failed,
  );
  final base = ThemeData(colorScheme: scheme, fontFamily: 'Pretendard');
  TextStyle? t(TextStyle? s, double size, FontWeight w, [double h = 1.35]) =>
      s?.copyWith(fontSize: size, fontWeight: w, height: h, letterSpacing: -size * .012);
  final x = base.textTheme;
  final text = x.copyWith(
    displayLarge: t(x.displayLarge, 60, FontWeight.w700, 1.1)?.copyWith(fontFeatures: tabular),
    displaySmall: t(x.displaySmall, 40, FontWeight.w700, 1.1)?.copyWith(fontFeatures: tabular),
    titleLarge: t(x.titleLarge, 21, FontWeight.w700),
    titleMedium: t(x.titleMedium, 16, FontWeight.w700),
    titleSmall: t(x.titleSmall, 14, FontWeight.w600),
    bodyLarge: t(x.bodyLarge, 16, FontWeight.w600),
    bodyMedium: t(x.bodyMedium, 14, FontWeight.w400, 1.45),
    bodySmall: t(x.bodySmall, 13, FontWeight.w400, 1.45)?.copyWith(color: k.sub),
    labelLarge: t(x.labelLarge, 14, FontWeight.w600),
    labelMedium: t(x.labelMedium, 12, FontWeight.w400)?.copyWith(color: k.sub),
    labelSmall: t(x.labelSmall, 11, FontWeight.w400)?.copyWith(color: k.sub),
  );
  RoundedRectangleBorder round(double r, [BorderSide side = BorderSide.none]) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(r), side: side);
  OutlineInputBorder field(Color c, double w) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: c, width: w),
  );
  const tall = Size(48, 48);

  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: k.bg,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: k.bg,
      foregroundColor: k.ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(color: k.ink, fontFamily: 'Pretendard'),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: k.card,
      surfaceTintColor: Colors.transparent,
      height: 68,
      indicatorColor: k.ink,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(size: 22, color: s.contains(WidgetState.selected) ? k.card : k.sub),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w400,
          color: s.contains(WidgetState.selected) ? k.ink : k.sub,
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: k.ink,
      foregroundColor: k.card,
      elevation: 3,
      shape: round(18),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: tall, shape: round(12)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: tall,
        shape: round(12),
        side: BorderSide(color: k.sub),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(BorderSide(color: k.line)),
        shape: WidgetStatePropertyAll(round(12)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? k.ink : k.card,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? k.card : k.sub,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: k.card,
      selectedColor: k.ink,
      side: BorderSide(color: k.line),
      shape: round(10),
      labelStyle: TextStyle(
        fontFamily: 'Pretendard',
        fontSize: 14,
        height: 1.35,
        fontWeight: FontWeight.w600,
        color: WidgetStateColor.resolveWith(
          (s) => s.contains(WidgetState.selected) ? k.card : k.ink,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: k.card,
      enabledBorder: field(k.line, 1),
      focusedBorder: field(k.ink, 1.5),
      labelStyle: TextStyle(color: k.sub),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? k.ink : k.line,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? k.card : k.sub,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: k.card,
      surfaceTintColor: Colors.transparent,
      shape: round(20),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: k.card,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    dividerTheme: DividerThemeData(color: k.line, thickness: 1),
    listTileTheme: ListTileThemeData(iconColor: k.sub),
  );
}
