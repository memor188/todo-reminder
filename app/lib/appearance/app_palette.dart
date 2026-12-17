import 'package:flutter/material.dart';

import '../theme.dart';

/// 一套完整的外观配色。基础色与夜间色是两个实例，二者字段一一对应，
/// 课程色板按下标对应（同一门课在两种风格下能认出来）。
///
/// 用 ThemeExtension 而不是自己搞 InheritedWidget：挂进 ThemeData.extensions
/// 后全树自动下发，切主题只要 MaterialApp 重建，不用改任何页面构造函数。
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.card,
    required this.chip,
    required this.divider,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.doneTitle,
    required this.doneSubtitle,
    required this.doneBar,
    required this.overdueBar,
    required this.urgent,
    required this.important,
    required this.normalTag,
    required this.nowLine,
    required this.todayHighlight,
    required this.todayBorder,
    required this.overlayDim,
    required this.onOverlay,
    required this.onOverlaySoft,
    required this.courseInk,
    required this.courseChipBlend,
    required this.courseCardBlend,
    required this.metaInk,
    required this.iconInk,
    required this.selectedChip,
    required this.onSelectedChip,
    required this.sectionInk,
    required this.sectionCount,
    required this.sectionDivider,
    required this.coursePalette,
  });

  final Color background;
  final Color card;
  final Color chip;
  final Color divider;
  final Color ink;
  final Color inkSoft;
  final Color inkFaint;
  final Color doneTitle;
  final Color doneSubtitle;
  final Color doneBar;
  final Color overdueBar;
  final Color urgent;
  final Color important;
  final Color normalTag;
  final Color nowLine;
  final Color todayHighlight;
  final Color todayBorder;
  final Color overlayDim;
  final Color onOverlay;
  final Color onOverlaySoft;
  final Color courseInk;
  final Color courseChipBlend;
  final Color courseCardBlend;
  /// ListTile 里的次级灰。现状 = Colors.grey.shade600。
  final Color metaInk;
  /// 未勾选圆圈/图标的灰。现状 = Colors.grey.shade700。
  final Color iconInk;
  /// 日程页选中日期胶囊的底。现状 = Colors.blue。
  final Color selectedChip;
  /// 胶囊上的字。现状 = Colors.white。
  final Color onSelectedChip;
  /// 分区头三级灰（现状 = grey.shade600/500/300）。
  final Color sectionInk;
  final Color sectionCount;
  final Color sectionDivider;
  final List<Color> coursePalette;

  /// 现状色：每一个值都等于改造前写死的那个颜色，视觉零变化。
  static const light = AppPalette(
    background: ivoryBackground,
    card: ivoryBackground,
    chip: warmChip,
    divider: warmDivider,
    ink: warmInk,
    inkSoft: warmInkSoft,
    inkFaint: warmInkFaint,
    doneTitle: Color(0xFF9E9E9E),
    doneSubtitle: Color(0xFFBDBDBD),
    doneBar: Color(0xFFBDBDBD),
    overdueBar: Color(0xFFE57373),
    urgent: Color(0xFFD32F2F),
    important: Color(0xFFEF6C00),
    normalTag: Color(0xFF757575),
    nowLine: Color(0xFF1976D2),
    todayHighlight: Color(0x082A6FD6),
    todayBorder: Color(0xFFD6CCBC),
    overlayDim: Color(0xE13A3F45),
    onOverlay: Color(0xFFFFFFFF),
    onOverlaySoft: Color(0xB3FFFFFF),
    courseInk: warmInk,
    courseChipBlend: warmChip,
    courseCardBlend: ivoryBackground,
    metaInk: Color(0xFF757575),
    iconInk: Color(0xFF616161),
    selectedChip: Color(0xFF2196F3),
    onSelectedChip: Color(0xFFFFFFFF),
    sectionInk: Color(0xFF757575),
    sectionCount: Color(0xFF9E9E9E),
    sectionDivider: Color(0xFFE0E0E0),
    coursePalette: lightCoursePalette,
  );

  /// 夜间色：课程块走低明度高饱和的深色版，左侧色条仍用亮色，
  /// 同一门课靠下标对应，跟浅色版一一认得出。
  static const dark = AppPalette(
    background: Color(0xFF1C1B1A),
    card: Color(0xFF2A2825),
    chip: Color(0xFF35322E),
    divider: Color(0xFF3A3733),
    ink: Color(0xFFFFFBF3),
    inkSoft: Color(0xFFD8CFC4),
    inkFaint: Color(0xFFA79E94),
    doneTitle: Color(0xFF8A8378),
    doneSubtitle: Color(0xFF6E675E),
    doneBar: Color(0xFF6E675E),
    overdueBar: Color(0xFFE57373),
    urgent: Color(0xFFEF5350),
    important: Color(0xFFFFA040),
    normalTag: Color(0xFF9A9186),
    nowLine: Color(0xFF64A0F0),
    todayHighlight: Color(0x142A6FD6),
    todayBorder: Color(0xFF4A4640),
    overlayDim: Color(0xE1100F0E),
    onOverlay: Color(0xFFFFFBF3),
    onOverlaySoft: Color(0xB3D8CFC4),
    courseInk: Color(0xFFFFFBF3),
    courseChipBlend: Color(0xFF35322E),
    courseCardBlend: Color(0xFF1C1B1A),
    metaInk: Color(0xFF9A9186),
    iconInk: Color(0xFFA79E94),
    selectedChip: Color(0xFF1976D2),
    onSelectedChip: Color(0xFFFFFFFF),
    sectionInk: Color(0xFFB8AFA4),
    sectionCount: Color(0xFF8C8278),
    sectionDivider: Color(0xFF3A3733),
    coursePalette: darkCoursePalette,
  );

  @override
  AppPalette copyWith({
    Color? background, Color? card, Color? chip, Color? divider,
    Color? ink, Color? inkSoft, Color? inkFaint, Color? doneTitle,
    Color? doneSubtitle, Color? doneBar, Color? overdueBar,
    Color? urgent, Color? important, Color? normalTag, Color? nowLine,
    Color? todayHighlight, Color? todayBorder, Color? overlayDim,
    Color? onOverlay, Color? onOverlaySoft, Color? courseInk,
    Color? courseChipBlend, Color? courseCardBlend, Color? metaInk,
    Color? iconInk, Color? selectedChip, Color? onSelectedChip,
    Color? sectionInk, Color? sectionCount, Color? sectionDivider,
    List<Color>? coursePalette,
  }) => AppPalette(
    background: background ?? this.background,
    card: card ?? this.card,
    chip: chip ?? this.chip,
    divider: divider ?? this.divider,
    ink: ink ?? this.ink,
    inkSoft: inkSoft ?? this.inkSoft,
    inkFaint: inkFaint ?? this.inkFaint,
    doneTitle: doneTitle ?? this.doneTitle,
    doneSubtitle: doneSubtitle ?? this.doneSubtitle,
    doneBar: doneBar ?? this.doneBar,
    overdueBar: overdueBar ?? this.overdueBar,
    urgent: urgent ?? this.urgent,
    important: important ?? this.important,
    normalTag: normalTag ?? this.normalTag,
    nowLine: nowLine ?? this.nowLine,
    todayHighlight: todayHighlight ?? this.todayHighlight,
    todayBorder: todayBorder ?? this.todayBorder,
    overlayDim: overlayDim ?? this.overlayDim,
    onOverlay: onOverlay ?? this.onOverlay,
    onOverlaySoft: onOverlaySoft ?? this.onOverlaySoft,
    courseInk: courseInk ?? this.courseInk,
    courseChipBlend: courseChipBlend ?? this.courseChipBlend,
    courseCardBlend: courseCardBlend ?? this.courseCardBlend,
    metaInk: metaInk ?? this.metaInk,
    iconInk: iconInk ?? this.iconInk,
    selectedChip: selectedChip ?? this.selectedChip,
    onSelectedChip: onSelectedChip ?? this.onSelectedChip,
    sectionInk: sectionInk ?? this.sectionInk,
    sectionCount: sectionCount ?? this.sectionCount,
    sectionDivider: sectionDivider ?? this.sectionDivider,
    coursePalette: coursePalette ?? this.coursePalette,
  );

  @override
  AppPalette lerp(AppPalette other, double t) => t == 0
      ? this
      : copyWith(
        background: Color.lerp(background, other.background, t),
        card: Color.lerp(card, other.card, t),
        chip: Color.lerp(chip, other.chip, t),
        divider: Color.lerp(divider, other.divider, t),
        ink: Color.lerp(ink, other.ink, t),
        inkSoft: Color.lerp(inkSoft, other.inkSoft, t),
        inkFaint: Color.lerp(inkFaint, other.inkFaint, t),
        doneTitle: Color.lerp(doneTitle, other.doneTitle, t),
        doneSubtitle: Color.lerp(doneSubtitle, other.doneSubtitle, t),
        doneBar: Color.lerp(doneBar, other.doneBar, t),
        overdueBar: Color.lerp(overdueBar, other.overdueBar, t),
        urgent: Color.lerp(urgent, other.urgent, t),
        important: Color.lerp(important, other.important, t),
        normalTag: Color.lerp(normalTag, other.normalTag, t),
        nowLine: Color.lerp(nowLine, other.nowLine, t),
        todayHighlight: Color.lerp(todayHighlight, other.todayHighlight, t),
        todayBorder: Color.lerp(todayBorder, other.todayBorder, t),
        overlayDim: Color.lerp(overlayDim, other.overlayDim, t),
        onOverlay: Color.lerp(onOverlay, other.onOverlay, t),
        onOverlaySoft: Color.lerp(onOverlaySoft, other.onOverlaySoft, t),
        courseInk: Color.lerp(courseInk, other.courseInk, t),
        courseChipBlend: Color.lerp(courseChipBlend, other.courseChipBlend, t),
        courseCardBlend: Color.lerp(courseCardBlend, other.courseCardBlend, t),
        metaInk: Color.lerp(metaInk, other.metaInk, t),
        iconInk: Color.lerp(iconInk, other.iconInk, t),
        selectedChip: Color.lerp(selectedChip, other.selectedChip, t),
        onSelectedChip: Color.lerp(onSelectedChip, other.onSelectedChip, t),
        sectionInk: Color.lerp(sectionInk, other.sectionInk, t),
        sectionCount: Color.lerp(sectionCount, other.sectionCount, t),
        sectionDivider: Color.lerp(sectionDivider, other.sectionDivider, t),
        coursePalette: t < 0.5 ? coursePalette : other.coursePalette,
      );

  static AppPalette of(BuildContext context) =>
      Theme.of(context).extension<AppPalette>() ?? AppPalette.light;
}

const List<Color> lightCoursePalette = [
  Color(0xFFF8A5B8),
  Color(0xFF8CBBF0),
  Color(0xFF7FD0BE),
  Color(0xFFB6A4E8),
  Color(0xFFF7A876),
  Color(0xFF9BD49B),
  Color(0xFFF0C96B),
  Color(0xFF86CFE0),
  Color(0xFFEFA3C8),
  Color(0xFFA9B4EE),
];

const List<Color> darkCoursePalette = [
  Color(0xFF5A2A3A),
  Color(0xFF1E3A56),
  Color(0xFF1E4A42),
  Color(0xFF2E2A4E),
  Color(0xFF4A2E1E),
  Color(0xFF24402A),
  Color(0xFF4A3A1E),
  Color(0xFF1E3E4A),
  Color(0xFF4A2440),
  Color(0xFF262E4E),
];
