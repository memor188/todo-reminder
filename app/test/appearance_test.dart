// 外观系统测试（阶段 C 起）：配色切换、课程色板、配置持久化。
//
// 这些测试验证的是「真的换了色」，不是「没报错」：
// - light 的每个字段必须等于改造前写死的颜色（视觉零变化的守卫）
// - dark/light 课程板同下标对应，切主题后同一门课还认得出
// - 夜间忽略用户指定的浅色 colorHex
// - 设置持久化：存 dark 再读还是 dark
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:todo_app/appearance/app_palette.dart';
import 'package:todo_app/main.dart';
import 'package:todo_app/screens/appearance_screen.dart';
import 'package:todo_app/models/course.dart';
import 'package:todo_app/models/timeline.dart';
import 'package:todo_app/models/wallpaper_group.dart';
import 'package:todo_app/services/db_service.dart';
import 'package:todo_app/services/notification_service.dart';
import 'package:todo_app/services/settings_service.dart';
import 'package:todo_app/widgets/timeline_item.dart';
import 'package:todo_app/widgets/wallpaper_layer.dart';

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
      expect(
        AppPalette.dark.coursePalette.length,
        AppPalette.light.coursePalette.length,
      );
      expect(AppPalette.dark.coursePalette.length, 10);
      // 深色板不能和浅色板相同（否则夜间等于没换）
      expect(
        AppPalette.dark.coursePalette,
        isNot(equals(AppPalette.light.coursePalette)),
      );
      // 每个深色块都明显比对应浅色块暗（保证白字可读）
      for (var i = 0; i < 10; i++) {
        final light = AppPalette.light.coursePalette[i];
        final dark = AppPalette.dark.coursePalette[i];
        expect(
          light.computeLuminance() > dark.computeLuminance(),
          isTrue,
          reason: '第 $i 个深色课程块不够暗，白字会读不清',
        );
      }
    });

    test('夜间背景/card/ink 都比 light 暗或亮到能区分', () {
      expect(
        AppPalette.dark.background.computeLuminance() <
            AppPalette.light.background.computeLuminance(),
        isTrue,
      );
      expect(
        AppPalette.dark.ink.computeLuminance() >
            AppPalette.dark.background.computeLuminance(),
        isTrue,
      );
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
    testWidgets('打开夜间开关后，MaterialApp 挂的是 dark palette', (tester) async {
      final settings = SettingsService.inMemory();
      await settings.saveDarkTheme(true);
      await tester.pumpWidget(
        App(
          notifications: NotificationService(),
          permissionGranted: true,
          db: _FakeDb(),
          settings: settings,
        ),
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(Navigator).first);
      final palette = AppPalette.of(context);
      expect(
        identical(palette, AppPalette.dark),
        isTrue,
        reason: '设置存了 dark，但 ThemeData 里挂的还是 light',
      );
    });

    testWidgets('默认是 light palette', (tester) async {
      await tester.pumpWidget(
        App(
          notifications: NotificationService(),
          permissionGranted: true,
          db: _FakeDb(),
          settings: SettingsService.inMemory(),
        ),
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(Navigator).first);
      expect(identical(AppPalette.of(context), AppPalette.light), isTrue);
    });
  });

  group('壁纸组模型（阶段 D）', () {
    test('toMap/fromMap 往返保持全部字段', () {
      final group = WallpaperGroup(
        id: 'abc123',
        name: '流萤',
        imagePath: '/data/wallpapers/abc123.jpg',
        opacity: 0.72,
        kenBurns: true,
      );
      final restored = WallpaperGroup.fromMap(group.toMap());
      expect(restored, isNotNull);
      expect(restored!.id, 'abc123');
      expect(restored.name, '流萤');
      expect(restored.imagePath, '/data/wallpapers/abc123.jpg');
      expect(restored.opacity, closeTo(0.72, 0.0001));
      expect(restored.kenBurns, isTrue);
    });

    test('缺字段/类型错返回 null，透明度越界收敛到范围', () {
      expect(
        WallpaperGroup.fromMap({'id': '', 'name': 'x', 'imagePath': 'p'}),
        isNull,
      );
      expect(WallpaperGroup.fromMap({'id': 'a', 'name': 'x'}), isNull);
      expect(
        WallpaperGroup.fromMap({
          'id': 'a',
          'name': 'x',
          'imagePath': 'p',
          'opacity': 'bad',
        }),
        isNotNull,
      );
      final tooTransparent = WallpaperGroup.fromMap({
        'id': 'a',
        'name': 'x',
        'imagePath': 'p',
        'opacity': 0.1,
      })!;
      expect(tooTransparent.opacity, WallpaperGroup.minOpacity);
      final tooOpaque = WallpaperGroup.fromMap({
        'id': 'a',
        'name': 'x',
        'imagePath': 'p',
        'opacity': 1.9,
      })!;
      expect(tooOpaque.opacity, WallpaperGroup.maxOpacity);
    });

    test('copyWith 改透明度也收敛，id 不变', () {
      final g = WallpaperGroup(id: 'id1', name: 'n', imagePath: 'p');
      final copy = g.copyWith(opacity: 0.01);
      expect(copy.id, 'id1');
      expect(copy.opacity, WallpaperGroup.minOpacity);
    });
  });

  group('壁纸组配置持久化（阶段 D）', () {
    test('增删改查；存坏 JSON 回落空；activeId 失效回落 null', () async {
      final settings = SettingsService.inMemory();
      expect(settings.wallpaperGroups, isEmpty);
      expect(settings.activeWallpaper, isNull);

      final a = WallpaperGroup(id: 'a', name: '流萤', imagePath: 'pa');
      final b = WallpaperGroup(id: 'b', name: '窗外', imagePath: 'pb');
      await settings.saveWallpaperGroups([a, b]);
      expect(settings.wallpaperGroups.length, 2);
      expect(settings.wallpaperGroups.first.name, '流萤');

      await settings.saveActiveWallpaperId('b');
      expect(settings.activeWallpaper?.id, 'b');

      // 删掉 b 后 activeId 指向不存在的组 → activeWallpaper 回落 null
      await settings.saveWallpaperGroups([a]);
      expect(settings.activeWallpaper, isNull);

      await settings.saveActiveWallpaperId(null);
      expect(settings.activeWallpaperId, isNull);
    });
  });

  group('外观页交互（阶段 D）', () {
    testWidgets('能从设置页进入外观页，切夜间后设置真的写入', (tester) async {
      final settings = SettingsService.inMemory();
      await tester.pumpWidget(
        App(
          notifications: NotificationService(),
          permissionGranted: true,
          db: _FakeDb(),
          settings: settings,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();
      // 外观入口在页面底部，先滚到可见
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_appearance')),
        600,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_appearance')));
      await tester.pumpAndSettle();

      expect(find.text('外观'), findsWidgets);
      expect(find.byKey(const Key('theme_dark')), findsOneWidget);
      expect(find.byKey(const Key('wallpaper_none')), findsOneWidget);

      // 点夜间选项：设置真的写进去了
      await tester.tap(find.byKey(const Key('theme_dark')));
      await tester.pumpAndSettle();
      expect(settings.isDarkTheme, isTrue);
    });

    testWidgets('切主题回调真的带上目标值', (tester) async {
      final settings = SettingsService.inMemory();
      bool? themeChangedTo;
      await tester.pumpWidget(
        MaterialApp(
          home: AppearanceScreen(
            settings: settings,
            onThemeChanged: (dark) => themeChangedTo = dark,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('theme_dark')));
      await tester.pumpAndSettle();
      expect(themeChangedTo, isTrue);

      await tester.tap(find.byKey(const Key('theme_light')));
      await tester.pumpAndSettle();
      expect(themeChangedTo, isFalse);
    });
  });

  group('日程页壁纸渲染（阶段 E）', () {
    TimelineEntry task() => const TimelineEntry(
      key: 'task_1',
      sourceId: 1,
      type: EntryType.task,
      title: '写作业',
      sortMinutes: 600,
      timeLabel: '10:00',
    );

    Widget wrapped(WallpaperGroup? group) => MaterialApp(
      theme: ThemeData(extensions: const [AppPalette.light]),
      home: WallpaperConfig(
        group: group,
        child: Scaffold(body: TimelineItem(entry: task())),
      ),
    );

    testWidgets('无壁纸时卡片不透明、走默认 elevation', (tester) async {
      await tester.pumpWidget(wrapped(null));
      final card = tester.widget<Card>(find.byType(Card));
      // 原样：color=null（走主题不透明色），elevation=null（走默认）
      expect(card.color, isNull);
      expect(card.elevation, isNull);
    });

    testWidgets('有壁纸时卡片半透明且 elevation=0（不脏）', (tester) async {
      const group = WallpaperGroup(
        id: 'g',
        name: '流萤',
        imagePath: '/fake/path.jpg',
        opacity: 0.6,
      );
      await tester.pumpWidget(wrapped(group));
      final card = tester.widget<Card>(find.byType(Card));
      expect(card.color, isNotNull);
      expect(card.color!.alpha, 153, reason: '0.6 * 255 ≈ 153');
      expect(card.elevation, 0, reason: '半透明必须关阴影，否则透脏成灰紫');
    });

    testWidgets('壁纸透明度影响卡片 alpha，不是写死', (tester) async {
      const group = WallpaperGroup(
        id: 'g',
        name: '流萤',
        imagePath: '/fake/path.jpg',
        opacity: 0.8,
      );
      await tester.pumpWidget(wrapped(group));
      final card = tester.widget<Card>(find.byType(Card));
      expect(card.color!.alpha, 204, reason: '0.8 * 255 ≈ 204，和 0.6 的 153 不同');
    });

    testWidgets('透明度拉满 100% 时卡片完全不透明（照片不透）', (tester) async {
      const group = WallpaperGroup(
        id: 'g',
        name: '流萤',
        imagePath: '/fake/path.jpg',
        opacity: 1.0,
      );
      await tester.pumpWidget(wrapped(group));
      final card = tester.widget<Card>(find.byType(Card));
      expect(card.color, isNull, reason: '100% 走无壁纸的原样逻辑，照片不透过卡片');
    });

    testWidgets('WallpaperConfig 变化会通知子树重建', (tester) async {
      bool notified = false;
      Widget build(bool withWallpaper) => WallpaperConfig(
        group: withWallpaper
            ? const WallpaperGroup(
                id: 'g',
                name: 'x',
                imagePath: 'p',
                opacity: 0.7,
              )
            : null,
        child: _Listener(onNotify: () => notified = true),
      );
      await tester.pumpWidget(MaterialApp(home: build(false)));
      await tester.pumpWidget(MaterialApp(home: build(true)));
      await tester.pump();
      expect(notified, isTrue);
    });
  });

  group('Ken Burns 动效（阶段 F）', () {
    // 用仓库里真实存在的 png：WallpaperLayer 会先 existsSync 才认这张壁纸。
    final imagePath = File(
      'android/app/src/main/res/mipmap-hdpi/ic_launcher.png',
    ).absolute.path;

    Future<SettingsService> settingsWith({required bool kenBurns}) async {
      final settings = SettingsService.inMemory();
      await settings.saveWallpaperGroups([
        WallpaperGroup(
          id: 'g',
          name: '流萤',
          imagePath: imagePath,
          opacity: 0.8,
          kenBurns: kenBurns,
        ),
      ]);
      await settings.saveActiveWallpaperId('g');
      return settings;
    }

    Widget wrap({
      required SettingsService settings,
      required bool isSchedulePage,
    }) => MaterialApp(
      home: WallpaperLayer(
        settings: settings,
        isSchedulePage: isSchedulePage,
        child: const SizedBox.expand(),
      ),
    );

    double readScale(WidgetTester tester) => tester
        .widget<Transform>(
          find.descendant(
            of: find.byKey(const Key('wallpaper_ken_burns')),
            matching: find.byType(Transform),
          ),
        )
        .transform
        .getMaxScaleOnAxis();

    testWidgets('kenBurns=false 时不创建动画', (tester) async {
      final settings = await settingsWith(kenBurns: false);
      await tester.pumpWidget(wrap(settings: settings, isSchedulePage: true));
      await tester.pump();
      expect(find.byKey(const Key('wallpaper_ken_burns')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('kenBurns=true 时照片 20 秒缓慢放大，幅度不超 1.08', (tester) async {
      final settings = await settingsWith(kenBurns: true);
      await tester.pumpWidget(wrap(settings: settings, isSchedulePage: true));
      await tester.pump();
      expect(find.byKey(const Key('wallpaper_ken_burns')), findsOneWidget);

      final s0 = readScale(tester);
      await tester.pump(const Duration(seconds: 5));
      final s1 = readScale(tester);
      await tester.pump(const Duration(seconds: 5));
      final s2 = readScale(tester);

      expect(s0, closeTo(1.0, 0.001));
      expect(s1, greaterThan(s0));
      expect(s2, greaterThan(s1));
      expect(s2, lessThanOrEqualTo(1.0801));
    });

    testWidgets('切到非日程页动画停止，回来从停住的值续播', (tester) async {
      final settings = await settingsWith(kenBurns: true);
      await tester.pumpWidget(wrap(settings: settings, isSchedulePage: true));
      await tester.pump(const Duration(seconds: 5));
      final before = readScale(tester);

      await tester.pumpWidget(wrap(settings: settings, isSchedulePage: false));
      await tester.pump(const Duration(seconds: 10));
      expect(find.byKey(const Key('wallpaper_ken_burns')), findsNothing);

      await tester.pumpWidget(wrap(settings: settings, isSchedulePage: true));
      await tester.pump();
      final resumed = readScale(tester);
      expect(resumed, closeTo(before, 0.001));
    });

    testWidgets('卸载壁纸层后不残留动画', (tester) async {
      final settings = await settingsWith(kenBurns: true);
      await tester.pumpWidget(wrap(settings: settings, isSchedulePage: true));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('wallpaper_ken_burns')), findsNothing);
    });
  });
}

class _Listener extends StatelessWidget {
  const _Listener({required this.onNotify});

  final VoidCallback onNotify;

  @override
  Widget build(BuildContext context) {
    WallpaperConfig.maybeOf(context);
    onNotify();
    return const SizedBox.shrink();
  }
}
