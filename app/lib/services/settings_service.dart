import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/period_table.dart';
import '../models/semester_plan.dart';
import '../models/wallpaper_group.dart';

/// AI 供应商配置 + 学期方案：只存本地，不进业务表、不进默认备份。
class SettingsService {
  SettingsService([this._prefs]);

  final SharedPreferences? _prefs;
  final Map<String, String> _memory = {};

  /// 无插件环境下的内存模式，供 widget 测试注入替身。
  factory SettingsService.inMemory({
    String baseUrl = defaultBaseUrl,
    String apiKey = '',
    String model = defaultModel,
  }) {
    final service = SettingsService();
    service._memory.addAll({
      keyBaseUrl: baseUrl,
      keyApiKey: apiKey,
      keyModel: model,
    });
    return service;
  }

  static const String keyBaseUrl = 'ai_base_url';
  static const String keyApiKey = 'ai_api_key';
  static const String keyModel = 'ai_model';
  static const String keySemesterPlans = 'semester_plans';
  static const String keyPeriodTable = 'period_table';
  static const String keyNotifySound = 'notify_sound';
  static const String keyAppearanceTheme = 'appearance_theme';
  static const String keyWallpaperGroups = 'wallpaper_groups';
  static const String keyWallpaperActiveId = 'wallpaper_active_id';

  static const String defaultBaseUrl = 'https://api.deepseek.com';

  /// DeepSeek 现行模型名。
  ///
  /// `deepseek-chat` 与 `deepseek-reasoner` 已于 2026-07-24 下线（虽然还能应答，
  /// 但官方模型列表里没有了，而且**不接受图片**）。识图必须用 `deepseek-flash`
  /// （V4.1-Flash，原生多模态）。
  static const String defaultModel = 'deepseek-flash';

  /// 已下线的旧模型名。只在官方域名下自动纠正，用户换成别家供应商时不动他的配置。
  static const Set<String> retiredDeepSeekModels = {
    'deepseek-chat',
    'deepseek-reasoner',
  };

  static Future<SettingsService> load() async =>
      SettingsService(await SharedPreferences.getInstance());

  String get baseUrl =>
      _prefs?.getString(keyBaseUrl) ?? _memory[keyBaseUrl] ?? defaultBaseUrl;
  String get apiKey => _prefs?.getString(keyApiKey) ?? _memory[keyApiKey] ?? '';

  String get model {
    final raw =
        _prefs?.getString(keyModel) ?? _memory[keyModel] ?? defaultModel;
    if (raw.trim().isEmpty) return defaultModel;
    // 老版本把 deepseek-chat 存进了手机，直接沿用会导致识图失败，
    // 所以读出来时就纠正（官方域名下才纠正）。
    if (baseUrl.contains('deepseek.com') &&
        retiredDeepSeekModels.contains(raw.trim())) {
      return defaultModel;
    }
    return raw;
  }

  Map<String, String> toMap() => {
    keyBaseUrl: baseUrl,
    keyApiKey: apiKey,
    keyModel: model,
  };

  Future<void> save({
    required String baseUrl,
    required String apiKey,
    required String model,
  }) async {
    final values = {
      keyBaseUrl: baseUrl.trim(),
      keyApiKey: apiKey.trim(),
      keyModel: model.trim(),
    };
    if (_prefs == null) {
      _memory.addAll(values);
      return;
    }
    await _prefs.setString(keyBaseUrl, values[keyBaseUrl]!);
    await _prefs.setString(keyApiKey, values[keyApiKey]!);
    await _prefs.setString(keyModel, values[keyModel]!);
  }

  Future<void> clear() async {
    if (_prefs == null) {
      _memory.remove(keyBaseUrl);
      _memory.remove(keyApiKey);
      _memory.remove(keyModel);
      return;
    }
    await _prefs.remove(keyBaseUrl);
    await _prefs.remove(keyApiKey);
    await _prefs.remove(keyModel);
  }

  /// 到点提醒是否响铃。默认 false = **只震动**（2026-11-22 用户要求：
  /// 「提醒方式变成震动，响铃可选」）。
  ///
  /// 旧版本没有这个键，读不到就当 false——正好是老用户升级后默认变震动。
  bool get notifySoundEnabled {
    final fromPrefs = _prefs?.getBool(keyNotifySound);
    if (fromPrefs != null) return fromPrefs;
    return _memory[keyNotifySound] == 'true';
  }

  Future<void> saveNotifySound(bool enabled) async {
    if (_prefs == null) {
      _memory[keyNotifySound] = enabled ? 'true' : 'false';
      return;
    }
    await _prefs.setBool(keyNotifySound, enabled);
  }

  /// 外观配色：'light'（默认，现状象牙白）或 'dark'（夜间深色）。
  /// 读不到/存坏了都回落 light，不让一条脏配置让整页变黑看不清。
  bool get isDarkTheme {
    final raw =
        _prefs?.getString(keyAppearanceTheme) ?? _memory[keyAppearanceTheme];
    return raw == 'dark';
  }

  Future<void> saveDarkTheme(bool dark) async {
    final value = dark ? 'dark' : 'light';
    if (_prefs == null) {
      _memory[keyAppearanceTheme] = value;
      return;
    }
    await _prefs.setString(keyAppearanceTheme, value);
  }

  /// 自定义壁纸组。存坏了按空处理；透明度越界在 fromMap 里收敛。
  List<WallpaperGroup> get wallpaperGroups {
    final raw = _prefs?.getString(keyWallpaperGroups) ??
        _memory[keyWallpaperGroups];
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) =>
              WallpaperGroup.fromMap(item.cast<String, dynamic>()))
          .whereType<WallpaperGroup>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveWallpaperGroups(List<WallpaperGroup> groups) async {
    final raw = jsonEncode(groups.map((g) => g.toMap()).toList());
    if (_prefs == null) {
      _memory[keyWallpaperGroups] = raw;
      return;
    }
    await _prefs.setString(keyWallpaperGroups, raw);
  }

  /// 当前选中的壁纸组 id。null = 无壁纸。
  /// 指向已删除的组时按无壁纸处理（调用方 saveWallpaperGroups 时会清理）。
  String? get activeWallpaperId =>
      _prefs?.getString(keyWallpaperActiveId) ??
      _memory[keyWallpaperActiveId];

  Future<void> saveActiveWallpaperId(String? id) async {
    if (_prefs == null) {
      if (id == null) {
        _memory.remove(keyWallpaperActiveId);
      } else {
        _memory[keyWallpaperActiveId] = id;
      }
      return;
    }
    if (id == null) {
      await _prefs.remove(keyWallpaperActiveId);
    } else {
      await _prefs.setString(keyWallpaperActiveId, id);
    }
  }

  /// 当前选中的壁纸组对象；没选或 id 失效返回 null。
  WallpaperGroup? get activeWallpaper {
    final id = activeWallpaperId;
    if (id == null) return null;
    for (final group in wallpaperGroups) {
      if (group.id == id) return group;
    }
    return null;
  }

  /// 学期方案列表。存坏了按空处理，不让一条脏数据把录入页拖垮。
  List<SemesterPlan> get semesterPlans {
    final raw =
        _prefs?.getString(keySemesterPlans) ?? _memory[keySemesterPlans];
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => SemesterPlan.fromMap(item.cast<String, dynamic>()))
          .whereType<SemesterPlan>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveSemesterPlans(List<SemesterPlan> plans) async {
    final raw = jsonEncode(plans.map((plan) => plan.toMap()).toList());
    if (_prefs == null) {
      _memory[keySemesterPlans] = raw;
      return;
    }
    await _prefs.setString(keySemesterPlans, raw);
  }

  /// 作息表（节次 → 钟点）。没存过或存坏了都回落到汕大默认值——
  /// 导入课表时宁可节次算错几节课，也不能因为一份脏配置整页打不开。
  PeriodTable get periodTable {
    final raw = _prefs?.getString(keyPeriodTable) ?? _memory[keyPeriodTable];
    if (raw == null || raw.isEmpty) return PeriodTable.shantouDefault;
    try {
      return PeriodTable.fromJson(jsonDecode(raw)) ??
          PeriodTable.shantouDefault;
    } catch (_) {
      return PeriodTable.shantouDefault;
    }
  }

  Future<void> savePeriodTable(PeriodTable table) async {
    final raw = jsonEncode(table.toJson());
    if (_prefs == null) {
      _memory[keyPeriodTable] = raw;
      return;
    }
    await _prefs.setString(keyPeriodTable, raw);
  }
}
