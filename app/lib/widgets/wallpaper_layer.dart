import 'dart:io';

import 'package:flutter/material.dart';

import '../models/wallpaper_group.dart';
import '../services/settings_service.dart';

/// 把「当前是否有壁纸、透明度多少」往下传给子树（主要是 TimelineItem）。
///
/// 用 InheritedWidget 而不是改一堆页面构造函数：只有日程页的卡片需要感知
/// 壁纸，课表页/录入页一行都不用动。
class WallpaperConfig extends InheritedWidget {
  const WallpaperConfig({super.key, required this.group, required super.child});

  /// null = 无壁纸（或图片文件已丢失），子树按原来的不透明卡片渲染。
  final WallpaperGroup? group;

  static WallpaperConfig? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WallpaperConfig>();

  @override
  bool updateShouldNotify(WallpaperConfig oldWidget) =>
      group != oldWidget.group;
}

/// 日程页壁纸层：垫在页面底下的一张照片，只在日程页（index==0）出现。
///
/// 图片在选定时已拷进 App 私有目录，这里只按路径读；文件不在就回落纯色，
/// 不让一条失效配置把整页搞白。照片本身不盖遮罩——要让照片清楚可见；
/// 可读性由卡片自己变半透明来保证（见 TimelineItem）。
///
/// 阶段 F：kenBurns 打开且停在日程页时，照片做 20 秒往复的轻微缩放平移。
/// 切走即停、回来续播，不创建多余控制器。
class WallpaperLayer extends StatefulWidget {
  const WallpaperLayer({
    super.key,
    required this.settings,
    required this.isSchedulePage,
    required this.child,
  });

  final SettingsService settings;

  /// 只有日程页才铺壁纸；课表/我的页永远纯色。
  final bool isSchedulePage;

  final Widget child;

  @override
  State<WallpaperLayer> createState() => _WallpaperLayerState();
}

class _WallpaperLayerState extends State<WallpaperLayer>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  WallpaperGroup? _resolved() {
    if (!widget.isSchedulePage) return null;
    final candidate = widget.settings.activeWallpaper;
    if (candidate == null || !File(candidate.imagePath).existsSync()) {
      return null;
    }
    return candidate;
  }

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant WallpaperLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  /// 只在「日程页 + 有壁纸 + 开了 kenBurns」时让控制器跑，其余一律停。
  ///
  /// 控制器一旦创建就留着复用：切页只是 stop，回来 repeat 会从当前值续上，
  /// 不会把照片「跳」回起点；关掉 kenBurns 的组也不重建，只是不播。
  void _syncAnimation() {
    final resolved = _resolved();
    final shouldPlay = resolved != null && resolved.kenBurns;

    if (!shouldPlay) {
      _controller?.stop();
      return;
    }

    final controller = _controller ??= AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    );
    if (!controller.isAnimating) controller.repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final resolved = _resolved();
    Widget? background;

    if (resolved != null) {
      final image = Image.file(
        File(resolved.imagePath),
        fit: BoxFit.cover,
        // 文件在 build 时存在、但加载失败的极端情况也回落纯色，不报错。
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );

      final controller = _controller;
      if (controller != null && resolved.kenBurns) {
        background = Positioned.fill(
          child: AnimatedBuilder(
            // 给测试一个精确锚点：MaterialApp 自己也有 AnimatedBuilder，
            // 只按类型找会误命中。
            key: const Key('wallpaper_ken_burns'),
            animation: controller,
            builder: (context, child) {
              final v = controller.value;
              // 平移量随缩放一起从 0 起步：scale=1.0 时偏移也为 0，
              // 不会出现「原尺寸平移露出白边」。放大后才有多余画面可平移。
              return Transform(
                transform: Matrix4.identity()
                  ..translate(8.0 * v, -6.0 * v)
                  ..scale(1.0 + 0.08 * v),
                child: child,
              );
            },
            child: image,
          ),
        );
      } else {
        background = Positioned.fill(child: image);
      }
    }

    return WallpaperConfig(
      group: resolved,
      child: Stack(children: [?background, widget.child]),
    );
  }
}
