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
class WallpaperLayer extends StatelessWidget {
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
  Widget build(BuildContext context) {
    WallpaperGroup? resolved;
    if (isSchedulePage) {
      final candidate = settings.activeWallpaper;
      if (candidate != null && File(candidate.imagePath).existsSync()) {
        resolved = candidate;
      }
    }

    return WallpaperConfig(
      group: resolved,
      child: Stack(
        children: [
          if (resolved != null)
            Positioned.fill(
              child: Image.file(
                File(resolved.imagePath),
                fit: BoxFit.cover,
                // 文件在 build 时存在、但加载失败的极端情况也回落纯色，不报错。
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          child,
        ],
      ),
    );
  }
}
