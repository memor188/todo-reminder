import 'dart:io';

import 'package:flutter/material.dart';

import '../appearance/app_palette.dart';
import '../models/wallpaper_group.dart';
import '../services/settings_service.dart';
import '../services/wallpaper_store.dart';

/// 外观设置：配色方案（基础/夜间）+ 壁纸组（多组、可改名、透明度、动效）。
///
/// 两个维度独立，自由组合：选了夜间仍可用自己的照片，选了照片也不影响配色。
/// 壁纸只在日程页生效；课表页等页面永远纯色（用户 2026-12-17 拍板）。
class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({
    super.key,
    required this.settings,
    required this.onThemeChanged,
    this.onWallpaperChanged,
    this._store,
  });

  final SettingsService settings;

  /// 切配色后回调 App 重建 ThemeData。
  final ValueChanged<bool>? onThemeChanged;

  /// 壁纸选择变化后回调（让日程页重建底层图片层）。
  final VoidCallback? onWallpaperChanged;

  final WallpaperStore? _store;

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  late WallpaperStore _store;
  late List<WallpaperGroup> _groups;
  String? _activeId;
  bool _dark = false;

  @override
  void initState() {
    super.initState();
    _store = widget._store ?? WallpaperStore();
    _groups = List.of(widget.settings.wallpaperGroups);
    _activeId = widget.settings.activeWallpaperId;
    _dark = widget.settings.isDarkTheme;
    // 选中的组若已失效（文件/数据被清），回落无壁纸。
    if (_activeId != null &&
        !_groups.any((g) => g.id == _activeId)) {
      _activeId = null;
    }
  }

  Future<void> _setTheme(bool dark) async {
    await widget.settings.saveDarkTheme(dark);
    setState(() => _dark = dark);
    widget.onThemeChanged?.call(dark);
  }

  Future<void> _select(String id) async {
    // 空串是「无壁纸」的哨兵（Radio 的 value 不能为 null）。
    final resolved = id.isEmpty ? null : id;
    await widget.settings.saveActiveWallpaperId(resolved);
    setState(() => _activeId = resolved);
    widget.onWallpaperChanged?.call();
  }

  Future<void> _persistGroups(List<WallpaperGroup> next) async {
    await widget.settings.saveWallpaperGroups(next);
    if (_activeId != null && !next.any((g) => g.id == _activeId)) {
      await widget.settings.saveActiveWallpaperId(null);
      _activeId = null;
      widget.onWallpaperChanged?.call();
    }
    if (!mounted) return;
    setState(() => _groups = next);
  }

  Future<void> _editGroup({WallpaperGroup? existing}) async {
    final result = await showDialog<WallpaperGroup>(
      context: context,
      builder: (context) => _WallpaperGroupDialog(
        existing: existing,
        store: _store,
      ),
    );
    if (result == null) return;
    final next = [..._groups];
    final index = next.indexWhere((g) => g.id == result.id);
    if (index >= 0) {
      next[index] = result;
    } else {
      next.add(result);
    }
    await _persistGroups(next);
  }

  Future<void> _deleteGroup(WallpaperGroup group) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除壁纸'),
        content: Text('确定删除「${group.name}」？图片也会一并清掉。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('confirm_delete_wallpaper'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _store.deleteImage(group.id);
    await _persistGroups(
        _groups.where((g) => g.id != group.id).toList());
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('外观')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('配色方案',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ListTile(
            key: const Key('theme_light'),
            title: const Text('基础 · 象牙白'),
            leading: Radio<int>(
              value: 0,
              groupValue: _dark ? 1 : 0,
              onChanged: (value) => _setTheme(value == 1),
            ),
            onTap: () => _setTheme(false),
          ),
          ListTile(
            key: const Key('theme_dark'),
            title: const Text('夜间 · 深色'),
            leading: Radio<int>(
              value: 1,
              groupValue: _dark ? 1 : 0,
              onChanged: (value) => _setTheme(value == 1),
            ),
            onTap: () => _setTheme(true),
          ),
          const Divider(height: 32),
          Row(
            children: [
              const Text('日程页壁纸',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const Spacer(),
              IconButton(
                key: const Key('add_wallpaper'),
                tooltip: '新建壁纸组',
                icon: const Icon(Icons.add),
                onPressed: () => _editGroup(),
              ),
            ],
          ),
          const Text(
            '照片只在日程页透出；配色方案全 App 生效，两者可自由组合。',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          ListTile(
            key: const Key('wallpaper_none'),
            title: const Text('无壁纸'),
            leading: Radio<String>(
              value: '',
              groupValue: _activeId ?? '',
              onChanged: (value) => _select(value ?? ''),
            ),
            selected: _activeId == null,
            selectedTileColor: palette.chip,
            onTap: () => _select(''),
          ),
          for (final group in _groups)
            ListTile(
              key: Key('wallpaper_${group.id}'),
              leading: Radio<String>(
                value: group.id,
                groupValue: _activeId ?? '',
                onChanged: (value) => _select(value ?? ''),
              ),
              title: Text(group.name),
              subtitle: Text(
                '透明度 ${(group.opacity * 100).round()}%'
                '${group.kenBurns ? ' · 缓动' : ''}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: Key('edit_wallpaper_${group.id}'),
                    tooltip: '编辑',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _editGroup(existing: group),
                  ),
                  IconButton(
                    key: Key('delete_wallpaper_${group.id}'),
                    tooltip: '删除',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _deleteGroup(group),
                  ),
                ],
              ),
              selected: _activeId == group.id,
              selectedTileColor: palette.chip,
              onTap: () => _select(group.id),
            ),
          const SizedBox(height: 12),
          const Text(
            '换手机恢复备份后壁纸需重新选图（备份只带配置，不带图片）。',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

/// 新建/编辑一组壁纸。选图后拷进私有目录，字段即时预览。
class _WallpaperGroupDialog extends StatefulWidget {
  const _WallpaperGroupDialog({this.existing, required this.store});

  final WallpaperGroup? existing;
  final WallpaperStore store;

  @override
  State<_WallpaperGroupDialog> createState() => _WallpaperGroupDialogState();
}

class _WallpaperGroupDialogState extends State<_WallpaperGroupDialog> {
  late String _id;
  late String _name;
  late String _imagePath;
  late double _opacity;
  late bool _kenBurns;
  late TextEditingController _nameController;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _id = existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    _name = existing?.name ?? WallpaperGroup.defaultName;
    _imagePath = existing?.imagePath ?? '';
    _opacity = existing?.opacity ?? WallpaperGroup.defaultOpacity;
    _kenBurns = existing?.kenBurns ?? false;
    _nameController = TextEditingController(text: _name);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final source = await WallpaperStore.pickImagePath();
    if (source == null) return;
    final copied = await widget.store.copyIntoApp(_id, source);
    if (!mounted) return;
    setState(() => _imagePath = copied);
  }

  void _save() {
    if (_imagePath.isEmpty) {
      setState(() => _error = '请先选一张图片');
      return;
    }
    final group = WallpaperGroup(
      id: _id,
      name: _name.trim().isEmpty ? WallpaperGroup.defaultName : _name.trim(),
      imagePath: _imagePath,
      opacity: _opacity,
      kenBurns: _kenBurns,
    );
    Navigator.pop(context, group);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? '新建壁纸组' : '编辑壁纸组'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('wallpaper_name'),
              controller: _nameController,
              onChanged: (value) => _name = value,
              decoration: const InputDecoration(labelText: '名字'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 120,
              child: _imagePath.isEmpty
                  ? const Center(child: Text('还没选图片'))
                  : Image.file(
                      File(_imagePath),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Center(child: Text('图片读不出来，请重选')),
                    ),
            ),
            TextButton(
              key: const Key('wallpaper_pick'),
              onPressed: _pickImage,
              child: Text(_imagePath.isEmpty ? '选图片' : '重选图片'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('透明度'),
                Expanded(
                  child: Slider(
                    key: const Key('wallpaper_opacity'),
                    value: _opacity,
                    min: WallpaperGroup.minOpacity,
                    max: WallpaperGroup.maxOpacity,
                    divisions: 8,
                    label: '${(_opacity * 100).round()}%',
                    onChanged: (value) => setState(() => _opacity = value),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              key: const Key('wallpaper_kenburns'),
              value: _kenBurns,
              title: const Text('缓慢动效'),
              subtitle: const Text('照片缓慢推近拉远（不开视频）'),
              contentPadding: EdgeInsets.zero,
              onChanged: (value) => setState(() => _kenBurns = value),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('wallpaper_save'),
          onPressed: _save,
          child: const Text('保存'),
        ),
      ],
    );
  }
}
