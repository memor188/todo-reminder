// 外观系统测试（阶段 C 起）：配色切换、课程色板、配置持久化。
//
// 这些测试验证的是「真的换了色」，不是「没报错」：
// - light 的每个字段必须等于改造前写死的颜色（视觉零变化的守卫）
// - dark/light 课程板同下标对应，切主题后同一门课还认得出
// - 夜间忽略用户指定的浅色 colorHex
// - 设置持久化：存 dark 再读还是 dark
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:todo_app/appearance/app_palette.dart';
import 'package:todo_app/main.dart';
import 'package:todo_app/models/course.dart';
import 'package:todo_app/services/db_service.dart';
import 'package:todo_app/services/notification_service.dart';
import 'package:todo_app/services/settings_service.dart';
import 'package:todo_app/widgets/timeline_item.dart';

/// 外观测试用不着真实数据库，给个空数据替身，避免 App 启动时 queryAll
/// 打到未初始化的 sqflite。
class _FakeDb extends DbService {
  @override
  Future<AppData> queryAll() async =>
      const AppData(courses: [], events: [], tasks: []);
}

void main() {
  group('AppPalette 现状色守卫（阶段 B 视觉零变化）', () {
    test('light 的背景/线/字/芯片等于改造前的写死值', () {
      const p = AppPalette.light;
      expect(p.background, const Color(0xFFFFFBF3));
      expect(p.divider, const Color(0xFFEFE9DE));
      expect(p.chip, const Color(0xFFF0EADF));
      expect(p.ink, const Color(0xFF35302A));
      expect(p.inkSoft, const Color(0xFF6E665C));
      expect(p.inkFaint, const Color(0xFF8C8278));
    });

    test('light 课程板 = 旧 coursePalette 常量，逐位一致', () {
      expect(AppPalette.light.coursePalette, coursePalette);
    });
  });

  group('夜间色板（阶段 C）', () {
    test('dark 与 light 课程板长度相同、逐下标一一对应', () {
      expect(AppPalette.dark.coursePalette.length,
          AppPalette.light.coursePalette.length);
      expect(AppPalette.dark.coursePalette.length, 10);
      // 深色板不能和浅色板相同（否则夜间等于没换）
      expect(AppPalette.dark.coursePalette,
          isNot(equals(AppPalette.light.coursePalette)));
      // 每个深色块都明显比对应浅色块暗（保证白字可读）
      for (var i = 0; i < 10; i++) {
        final light = AppPalette.light.coursePalette[i];
        final dark = AppPalette.dark.coursePalette[i];
        expect(light.computeLuminance() > dark.computeLuminance(), isTrue,
            reason: '第 $i 个深色课程块不够暗，白字会读不清');
      }
    });

    test('夜间背景/card/ink 都比 light 暗或亮到能区分', () {
      expect(AppPalette.dark.background.computeLuminance() <
          AppPalette.light.background.computeLuminance(), isTrue);
      expect(AppPalette.dark.ink.computeLuminance() >
          AppPalette.dark.background.computeLuminance(), isTrue);
      // 卡片和背景要有明度差，否则「卡片黑 vs 背景黑」分不开
      expect(AppPalette.dark.card, isNot(AppPalette.dark.background));
    });

    test('夜间忽略用户指定的浅色 colorHex，走深色板', () {
      Course course(String title, {String? color}) => Course(
            title: title,
            dayOfWeek: 1,
            startTime: '08:00',
            endTime: '09:40',
            location: 'E302',
            weeks: '1-18',
            color: color,
            semesterStart: '2026-09-07',
            semesterEnd: '2027-01-17',
          );
      const specified = 'FFF8A5B8'; // 浅粉，夜间必须被忽略
      final courses = [course('高数', color: specified), course('线代')];

      final light = assignCourseColors(courses, AppPalette.light);
      final dark = assignCourseColors(courses, AppPalette.dark);

      // 浅色下尊重指定色
      expect(light['高数'], const Color(0xFFF8A5B8));
      // 夜间下忽略指定色，改用深色板里的某一支
      expect(dark['高数'], isNot(const Color(0xFFF8A5B8)));
      expect(AppPalette.dark.coursePalette, contains(dark['高数']));
    });
  });

  group('配置持久化', () {
    test('isDarkTheme 默认 false，存 dark 后读出 true，再存 light 回 false', () async {
      final settings = SettingsService.inMemory();
      expect(settings.isDarkTheme, isFalse);
      await settings.saveDarkTheme(true);
      expect(settings.isDarkTheme, isTrue);
      await settings.saveDarkTheme(false);
      expect(settings.isDarkTheme, isFalse);
    });
  });

  group('切主题真的换色（widget 级）', () {
    testWidgets('打开夜间开关后，MaterialApp 挂的是 dark palette',
        (tester) async {
      final settings = SettingsService.inMemory();
      await settings.saveDarkTheme(true);
      await tester.pumpWidget(App(
        notifications: NotificationService(),
        permissionGranted: true,
        db: _FakeDb(),
        settings: settings,
      ));
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(Navigator).first);
      final palette = AppPalette.of(context);
      expect(identical(palette, AppPalette.dark), isTrue,
          reason: '设置存了 dark，但 ThemeData 里挂的还是 light');
    });

    testWidgets('默认是 light palette', (tester) async {
      await tester.pumpWidget(App(
        notifications: NotificationService(),
        permissionGranted: true,
        db: _FakeDb(),
        settings: SettingsService.inMemory(),
      ));
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(Navigator).first);
      expect(identical(AppPalette.of(context), AppPalette.light), isTrue);
    });
  });
}
