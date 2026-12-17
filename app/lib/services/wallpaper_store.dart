import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 壁纸图片的落盘服务。
///
/// 选图后立刻从相册/文件管理器拷进 App 私有目录，用 group id 当文件名。
/// 这样相册里删掉原图也不白屏；代价是换手机恢复备份要重选一次图（备份
/// 只带配置不带图片，base64 塞进 JSON 会膨胀到几 MB）。
class WallpaperStore {
  WallpaperStore();

  /// 测试注入目录用，避免依赖平台通道。
  WallpaperStore.forTest(this._documentsDirectory);

  Directory? _documentsDirectory;

  Future<Directory> get _directory async {
    final override = _documentsDirectory;
    if (override != null) return override;
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'wallpapers'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// 弹出系统文件选择器，只让选图片。返回本地临时路径；取消返回 null。
  /// 用静态方法 pickFile（file_picker 13.x），跟 AI 对话页选截图同一套。
  static Future<String?> pickImagePath() async {
    final file = await FilePicker.pickFile(type: FileType.image);
    return file?.path;
  }

  /// 把选中的图片拷进私有目录，返回新路径。文件名 = 组 id 加扩展名。
  Future<String> copyIntoApp(String groupId, String sourcePath) async {
    final dir = await _directory;
    final ext = p.extension(sourcePath).toLowerCase();
    final safeExt = ext == '.png' || ext == '.webp' || ext == '.jpeg'
        ? ext
        : '.jpg';
    final target = File(p.join(dir.path, '$groupId$safeExt'));
    final source = File(sourcePath);
    await source.copy(target.path);
    return target.path;
  }

  /// 删掉一组壁纸对应的图片文件。文件不存在也算成功（幂等）。
  Future<void> deleteImage(String groupId) async {
    final dir = await _directory;
    for (final ext in const ['.jpg', '.png', '.webp', '.jpeg']) {
      final file = File(p.join(dir.path, '$groupId$ext'));
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  /// 图片还在不在。设置页/渲染层都用它判断要不要回落纯色。
  Future<bool> exists(String imagePath) => File(imagePath).exists();
}
