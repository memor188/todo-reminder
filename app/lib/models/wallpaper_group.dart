/// 一组自定义壁纸。
///
/// 2026-12-17 外观系统引入：壁纸是可多组的，每组一个名字、一张图、一个
/// 透明度。图片在选定时就拷进 App 私有目录，这里只存路径——相册里原图被删
/// 也不会白屏；换手机恢复备份不带图片（JSON 塞 base64 会膨胀到几 MB），
/// 需要重新选一次。
class WallpaperGroup {
  const WallpaperGroup({
    required this.id,
    required this.name,
    required this.imagePath,
    this.opacity = 0.85,
    this.kenBurns = false,
  });

  /// 时间戳生成的稳定 id，也用作私有目录里的文件名。
  final String id;
  final String name;
  final String imagePath;

  /// 卡片不透明度。0.60–1.00，默认 0.85。
  /// 越低照片透得越多，但文字压在照片上的风险越大。
  final double opacity;

  /// Ken Burns 缓动（静态图缓慢平移缩放）。默认关。
  final bool kenBurns;

  static const double minOpacity = 0.60;
  static const double maxOpacity = 1.00;
  static const double defaultOpacity = 0.85;
  static const String defaultName = '自定义';

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'imagePath': imagePath,
        'opacity': opacity,
        'kenBurns': kenBurns,
      };

  /// 存坏了/缺字段返回 null，调用方过滤掉，不让一条脏配置拖垮设置页。
  static WallpaperGroup? fromMap(Map<String, dynamic> map) {
    final id = map['id'];
    final name = map['name'];
    final path = map['imagePath'];
    if (id is! String || id.isEmpty) return null;
    if (name is! String || name.isEmpty) return null;
    if (path is! String || path.isEmpty) return null;
    final rawOpacity = map['opacity'];
    final opacity = rawOpacity is num
        ? rawOpacity.toDouble().clamp(minOpacity, maxOpacity)
        : defaultOpacity;
    final kenBurns = map['kenBurns'] == true;
    return WallpaperGroup(
      id: id,
      name: name,
      imagePath: path,
      opacity: opacity,
      kenBurns: kenBurns,
    );
  }

  WallpaperGroup copyWith({
    String? name,
    String? imagePath,
    double? opacity,
    bool? kenBurns,
  }) =>
      WallpaperGroup(
        id: id,
        name: name ?? this.name,
        imagePath: imagePath ?? this.imagePath,
        opacity: (opacity ?? this.opacity).clamp(minOpacity, maxOpacity),
        kenBurns: kenBurns ?? this.kenBurns,
      );
}
