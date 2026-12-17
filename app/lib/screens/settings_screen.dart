import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/backup_codec.dart';
import '../services/db_service.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';
import 'ai_chat_screen.dart';
import 'appearance_screen.dart';
import 'period_table_screen.dart';
import 'semester_plans_screen.dart';
import 'timetable_import_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.db,
    required this.notifications,
    this.onDataChanged,
    this.onThemeChanged,
    this.onWallpaperChanged,
  });

  final SettingsService settings;
  final DbService db;
  final NotificationService notifications;
  final VoidCallback? onDataChanged;

  /// 配色切换后回调，让 App 重建 ThemeData。
  final ValueChanged<bool>? onThemeChanged;

  /// 壁纸选择变化后回调，让日程页重建底层图片层。
  final VoidCallback? onWallpaperChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _baseUrl = TextEditingController();
  final _apiKey = TextEditingController();
  final _model = TextEditingController();
  bool _includeConfig = false;
  bool _notifySound = false;
  bool _loading = true;

  /// API key 是密码框（obscureText），不少 Android 输入法在密码框下长按不弹
  /// 「粘贴」菜单。给个显式按钮读剪贴板，顺带一个眼睛按钮核对粘贴结果。
  bool _showKey = false;

  Future<void> _pasteKey() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      _toast('剪贴板里没有文字');
      return;
    }
    setState(() => _apiKey.text = text);
    _toast('已粘贴（点眼睛可核对）');
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final settings = widget.settings;
    _baseUrl.text = settings.baseUrl;
    _apiKey.text = settings.apiKey;
    _model.text = settings.model;
    _notifySound = settings.notifySoundEnabled;
    if (!mounted) return;
    setState(() => _loading = false);
  }

  /// 响铃开关（默认只震动）。
  ///
  /// 改完必须整轮重排：通道 id 是写进每条已排通知里的，不重排就只是
  /// 「设置变了、闹钟还按老通道响」，用户会以为开关坏了。
  Future<void> _toggleSound(bool value) async {
    await widget.settings.saveNotifySound(value);
    widget.notifications.setSoundEnabled(value);
    if (!mounted) return;
    setState(() => _notifySound = value);
    widget.onDataChanged?.call();
    _toast(value ? '到点会响铃 + 震动' : '到点只震动，不出声');
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _openAiChat() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AiChatScreen(
          settings: widget.settings,
          db: widget.db,
          notifications: widget.notifications,
        ),
      ),
    );
  }

  void _openSemesterPlans() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => SemesterPlansScreen(settings: widget.settings),
      ),
    );
  }

  void _openAppearance() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AppearanceScreen(
          settings: widget.settings,
          onThemeChanged: widget.onThemeChanged,
          onWallpaperChanged: widget.onWallpaperChanged,
        ),
      ),
    );
  }

  void _openPeriodTable() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PeriodTableScreen(settings: widget.settings),
      ),
    );
  }

  Future<void> _openTimetableImport() async {
    final imported = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) =>
            TimetableImportScreen(settings: widget.settings, db: widget.db),
      ),
    );
    if (imported == true) widget.onDataChanged?.call();
  }

  Future<void> _save() async {
    await widget.settings.save(
      baseUrl: _baseUrl.text,
      apiKey: _apiKey.text,
      model: _model.text,
    );
    _toast('配置已保存');
  }

  Future<void> _clear() async {
    await widget.settings.clear();
    _baseUrl.clear();
    _apiKey.clear();
    _model.clear();
    _toast('配置已清除');
  }

  Future<void> _export() async {
    try {
      final data = await widget.db.exportData();
      final json = encodeBackup(data, includeConfig: _includeConfig);
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final file = File('${dir.path}/todo_backup_$stamp.json');
      await file.writeAsString(json);
      await Share.shareXFiles([
        XFile(file.path, mimeType: 'application/json'),
      ], subject: '待办 App 备份');
      _toast(_includeConfig ? '已导出（含配置，API key 明文）' : '已导出（不含 API key）');
    } catch (e) {
      _toast('导出失败：$e');
    }
  }

  Future<void> _import() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      final path = file?.path;
      if (path == null) return;
      final decoded = decodeBackup(await File(path).readAsString());
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('确认覆盖恢复'),
          content: const Text('将覆盖当前所有课程、事件和任务，且不可撤销。确定继续？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('覆盖恢复'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await widget.db.restore(decoded);
      if (decoded.config.isNotEmpty) {
        await widget.settings.save(
          baseUrl: decoded.config[SettingsService.keyBaseUrl] ?? '',
          apiKey: decoded.config[SettingsService.keyApiKey] ?? '',
          model: decoded.config[SettingsService.keyModel] ?? '',
        );
        await _load();
      }
      widget.onDataChanged?.call();
      _toast(
        '恢复成功：${decoded.courses.length} 课程 / '
        '${decoded.events.length} 事件 / ${decoded.tasks.length} 任务',
      );
    } on FormatException catch (e) {
      _toast('导入失败：${e.message}（原数据未改动）');
    } catch (e) {
      _toast('导入失败：$e（原数据未改动）');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.tonal(
          key: const Key('settings_ai_chat'),
          onPressed: _openAiChat,
          child: const Text('AI 对话录入'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          key: const Key('settings_semester_plans'),
          onPressed: _openSemesterPlans,
          child: const Text('学期方案（新建课程时一键套用）'),
        ),
        OutlinedButton(
          key: const Key('settings_period_table'),
          onPressed: _openPeriodTable,
          child: const Text('作息表（课表导入时按它换算节次时间）'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          key: const Key('settings_timetable_import'),
          onPressed: _openTimetableImport,
          child: const Text('课表导入（丢 .xls 文件 / 截图 / 粘贴文字）'),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          key: const Key('settings_notify_sound'),
          value: _notifySound,
          onChanged: _toggleSound,
          contentPadding: EdgeInsets.zero,
          title: const Text('提醒响铃'),
          subtitle: const Text('关掉只震动（默认）；打开则响铃 + 震动'),
        ),
        const Divider(height: 24),
        const Text(
          'AI 供应商（OpenAI 兼容）',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('settings_base'),
          controller: _baseUrl,
          decoration: const InputDecoration(
            labelText: 'baseURL',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('settings_key'),
          controller: _apiKey,
          obscureText: !_showKey,
          decoration: InputDecoration(
            labelText: 'API key',
            border: const OutlineInputBorder(),
            // 密码框在部分输入法下长按不出粘贴菜单，显式给两个按钮。
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const Key('settings_key_paste'),
                  tooltip: '从剪贴板粘贴',
                  icon: const Icon(Icons.content_paste_rounded),
                  onPressed: _pasteKey,
                ),
                IconButton(
                  key: const Key('settings_key_toggle'),
                  tooltip: _showKey ? '隐藏 key' : '显示 key',
                  icon: Icon(_showKey
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                  onPressed: () => setState(() => _showKey = !_showKey),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('settings_model'),
          controller: _model,
          decoration: const InputDecoration(
            labelText: 'model',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                key: const Key('settings_save'),
                onPressed: _save,
                child: const Text('保存'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                key: const Key('settings_clear'),
                onPressed: _clear,
                child: const Text('清除'),
              ),
            ),
          ],
        ),
        const Divider(height: 32),
        const Text(
          '备份与恢复',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        CheckboxListTile(
          value: _includeConfig,
          onChanged: (value) => setState(() => _includeConfig = value ?? false),
          title: const Text('包含配置（API key 明文写入，谨慎分享）'),
        ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const Key('settings_export'),
                onPressed: _export,
                child: const Text('导出备份'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                key: const Key('settings_import'),
                onPressed: _import,
                child: const Text('覆盖恢复'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          '默认备份不含 API key；恢复为覆盖式，失败会整体回滚。',
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
        const Divider(height: 32),
        const ExpansionTile(
          title: Text('后台提醒白名单指引（国产 ROM）'),
          children: [
            Text(
              'OriginOS（iQOO/vivo）：设置搜索「自启动」开启 → 近期任务卡片下滑加锁 → '
              '设置搜索「后台耗电管理」允许后台高耗电；关掉睡眠模式与超级省电。',
            ),
            SizedBox(height: 8),
            Text(
              'MIUI（小米/红米）：设置 → 应用设置 → 应用管理 → 本 App → '
              '省电策略选「无限制」；自启动开启；锁定近期任务卡片。',
            ),
            SizedBox(height: 8),
            Text(
              'EMUI/HarmonyOS（华为）：设置 → 应用 → 应用启动管理 → 本 App 关自动管理，'
              '手动允许自启动/关联启动/后台活动；受保护应用加入白名单。',
            ),
            SizedBox(height: 8),
            Text('国产 ROM 冻结是系统级限制，无法保证所有机型都准时提醒。'),
          ],
        ),
        const Divider(height: 32),
        FilledButton.tonal(
          key: const Key('settings_appearance'),
          onPressed: _openAppearance,
          child: const Text('外观（配色方案 + 日程页壁纸）'),
        ),
      ],
    );
  }
}
