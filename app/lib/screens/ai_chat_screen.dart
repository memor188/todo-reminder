import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/course.dart';
import '../models/event_item.dart';
import '../models/semester_plan.dart';
import '../models/task.dart';
import '../models/timeline.dart';
import '../models/week_set.dart';
import '../services/ai_service.dart';
import '../services/db_service.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';

/// 一段真实的微信公众号活动通知，用来演示「AI 从一大段话里抽有效信息」。
///
/// 原文含 emoji、报名链接、口号，这些都不该进事项标题，只该进备注。
const String sampleLongNotice =
    '🔔【活动提醒】工学院党委“党旗下的青春”（第四十七期）——东海岸校区新生专场活动 '
    '⏰活动时间：2026年11月22日（周日）15:00—17:00 '
    '🎯 活动地点：东海岸校区E教101-阶梯教室 '
    '参与对象：工学院2026级全体新生（入党申请人如无特殊情况均需参加）'
    '✅请各位报名同学提前10分钟到场签到，仍有意向参加的同学，'
    '可填写下方报名问卷：https://v.wjx.cn/vm/Pc9A5ho.aspx '
    '🔥期待在活动现场见到大家！不见不散~';

/// 从相册选出的图片：名字用于推断 MIME，字节直接喂给多模态模型。
class PickedNoticeImage {
  const PickedNoticeImage({required this.name, required this.bytes});

  final String name;
  final List<int> bytes;
}

/// AI 对话录入：一句话可解析出多条草稿，每条独立确认入库。
///
/// 草稿只活在内存里，用户按下「确认入库」才写表——这是需求里的硬约束：
/// AI 不许直接写数据。
class AiChatScreen extends StatefulWidget {
  const AiChatScreen({
    super.key,
    required this.settings,
    required this.db,
    required this.notifications,
    this.pickImage,
  });

  final SettingsService settings;
  final DbService db;
  final NotificationService notifications;

  /// 测试里注入假图片用；真机走 [AiChatScreen._pickImage]。
  final Future<PickedNoticeImage?> Function()? pickImage;

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

/// 一张草稿卡自己的状态（控制器独立，互不干扰）。
class DraftCard {
  DraftCard(this.draft, {String? semesterStart})
    : type = draft.type,
      dayOfWeek = draft.dayOfWeek ?? DateTime.now().weekday,
      weekParity = 0 {
    title.text = draft.title;
    date.text = draft.date ?? '';
    // AI 吐出多个具体日期时，本机换算成周次让用户核对/手改；
    // 拿不到学期起始日就留空，入库时回落成老语义（每周循环）。
    if (draft.type == DraftType.course &&
        draft.dates.isNotEmpty &&
        semesterStart != null) {
      weeks.text = WeekSet.fromDates(draft.dates, semesterStart) ?? '';
    }
    time.text = draft.time ?? '';
    endTime.text = draft.endTime ?? '';
    location.text = draft.location ?? '';
    note.text = draft.note ?? '';
  }

  final AiDraft draft;
  final title = TextEditingController();
  final date = TextEditingController();
  final time = TextEditingController();
  final endTime = TextEditingController();
  final location = TextEditingController();
  final note = TextEditingController();
  /// 精确上课周次，如 `14-16`。非空时优先于单双周按钮。
  final weeks = TextEditingController();
  DraftType type;
  int dayOfWeek;
  int weekParity;

  void dispose() {
    title.dispose();
    date.dispose();
    time.dispose();
    endTime.dispose();
    location.dispose();
    note.dispose();
    weeks.dispose();
  }
}

class _AiChatScreenState extends State<AiChatScreen> {
  final _input = TextEditingController();
  final _messages = <String>[];
  final _drafts = <DraftCard>[];
  bool _busy = false;

  @override
  void dispose() {
    _input.dispose();
    for (final card in _drafts) {
      card.dispose();
    }
    super.dispose();
  }

  void _say(String text) {
    setState(() => _messages.add(text));
  }

  Future<void> _parse() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _say('我：$text');
    _input.clear();
    await _runParse(text);
  }

  /// 选图入口：读相册 → 拦截不支持识图的模型 → 把截图和一句指令一起送 AI。
  /// 不往输入框塞文字，图片走独立的载荷通道，草稿落地复用 [_runParse]。
  Future<void> _parseImage() async {
    final blocked = _visionBlockedReason();
    if (blocked != null) {
      _say('AI：$blocked');
      return;
    }
    setState(() => _busy = true);
    PickedNoticeImage? picked;
    try {
      picked = await (widget.pickImage ?? _pickImage)();
    } catch (e) {
      picked = null;
      if (mounted) _say('AI：读取图片失败 — $e');
    }
    if (picked == null) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    _say('我：（截图）${picked.name}');
    await _runParse(
      '这是一张群通知的截图，请从图片文字里抽出要办的事。',
      imageBytes: picked.bytes,
      imageMime: _mimeOf(picked.name.toLowerCase()),
    );
  }

  static Future<PickedNoticeImage?> _pickImage() async {
    final file = await FilePicker.pickFile();
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    return PickedNoticeImage(name: file.name, bytes: bytes);
  }

  /// 官方域名下只有多模态模型能读图；别家供应商放行让他试。
  String? _visionBlockedReason() {
    final settings = widget.settings;
    if (!settings.baseUrl.contains('deepseek.com')) return null;
    if (settings.model.toLowerCase().contains('flash')) return null;
    return '当前模型 ${settings.model} 不能识图。去「我的」把模型换成 deepseek-flash，'
        '或者直接粘贴文字。';
  }

  static String _mimeOf(String lower) {
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  /// 选覆盖首次日期的学期方案；没有就选日期最近的一套。
  /// 一套都没有返回 null —— 草稿的 weeks 留空，入库走老语义。
  static String? _semesterStartFor(String? date, List<SemesterPlan> plans) {
    if (plans.isEmpty) return null;
    final day = date == null ? null : DateTime.tryParse(date);
    if (day == null) return plans.first.start;
    for (final plan in plans) {
      final from = DateTime.tryParse(plan.start);
      final to = DateTime.tryParse(plan.end);
      if (from != null && to != null && !day.isBefore(from) && !day.isAfter(to)) {
        return plan.start;
      }
    }
    return plans.first.start;
  }

  Future<void> _runParse(
    String text, {
    List<int>? imageBytes,
    String imageMime = 'image/jpeg',
  }) async {
    setState(() => _busy = true);
    try {
      final service = AiService(
        baseUrl: widget.settings.baseUrl,
        apiKey: widget.settings.apiKey,
        model: widget.settings.model,
      );
      final drafts = await service.parse(
        text,
        imageBytes: imageBytes == null ? null : Uint8List.fromList(imageBytes),
        imageMime: imageMime,
      );
      if (!mounted) return;
      final plans = widget.settings.semesterPlans;
      setState(() {
        _drafts.addAll(drafts.map((d) => DraftCard(
              d,
              semesterStart: _semesterStartFor(d.date, plans),
            )));
        _messages.add('AI：解析出 ${drafts.length} 条草稿，请核对后逐条确认。');
      });
    } catch (e) {
      _say('AI：解析失败 — $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scheduleIfNeeded(
    int id,
    DateTime fireAt,
    DateTime eventTime,
    String title,
  ) async {
    if (!fireAt.isAfter(DateTime.now())) return;
    try {
      await widget.notifications.schedule(
        id: id,
        title: title,
        body: reminderBody(title, actualLeadMinutes(eventTime, fireAt)),
        eventTime: fireAt,
      );
    } catch (_) {
      // 数据已落盘；提醒失败不回滚录入。
    }
  }

  Future<void> _confirmOne(DraftCard card) async {
    final title = card.title.text.trim();
    if (title.isEmpty) {
      _say('草稿：事项不能为空');
      return;
    }
    final dateText = normalizeDateText(card.date.text.trim());
    final timeText = normalizeTimeText(card.time.text.trim());
    final date = DateTime.tryParse(dateText);
    final minutes = timeText.isEmpty ? null : tryParseHm(timeText);

    try {
      switch (card.type) {
        case DraftType.event:
          if (date == null || minutes == null) {
            _say('草稿：事件需要完整的日期和时间');
            return;
          }
          final at = DateTime(
            date.year,
            date.month,
            date.day,
            minutes ~/ 60,
            minutes % 60,
          );
          final id = await widget.db.insertEvent(
            EventItem(
              title: title,
              startAt: at.toIso8601String(),
              location: card.location.text.trim().isEmpty
                  ? null
                  : card.location.text.trim(),
              note: card.note.text.trim().isEmpty
                  ? null
                  : card.note.text.trim(),
              // AI 不猜提前量，统一用事件默认值；用户要改可以点进条目编辑。
              remindBeforeMinutes: defaultEventLeadMinutes,
            ),
          );
          await _scheduleIfNeeded(
            100000 + id,
            resolveRemindAt(
                  eventTime: at,
                  leadMinutes: defaultEventLeadMinutes,
                  now: DateTime.now(),
                ) ??
                at,
            at,
            title,
          );
          break;
        case DraftType.task:
          if (date == null) {
            _say('草稿：任务需要日期');
            return;
          }
          final id = await widget.db.insertTask(
            TaskItem(
              title: title,
              dueDate: dateText,
              dueTime: minutes == null ? null : timeText,
              location: card.location.text.trim().isEmpty
                  ? null
                  : card.location.text.trim(),
              note: card.note.text.trim().isEmpty
                  ? null
                  : card.note.text.trim(),
              remindBeforeMinutes: defaultTaskLeadMinutes,
            ),
          );
          // 无钟点任务也提醒：当天 09:00（2026-11-21 定稿），再按提前量前移。
          final dueAt = resolveTaskReminderAt(date, timeText);
          if (dueAt != null) {
            await _scheduleIfNeeded(
              200000 + id,
              resolveRemindAt(
                    eventTime: dueAt,
                    leadMinutes: defaultTaskLeadMinutes,
                    now: DateTime.now(),
                  ) ??
                  dueAt,
              dueAt,
              title,
            );
          }
          break;
        case DraftType.course:
          final today = DateTime.now();
          final weeks = card.weeks.text.trim();
          // weeks 是相对「学期第一周」算的，所以 semesterStart 必须用学期方案
          // 的起始日；拿首次上课日当起始日会让第 14 周再往后偏 13 周。
          final plans = widget.settings.semesterPlans;
          final start = weeks.isNotEmpty
              ? (_semesterStartFor(card.draft.date, plans) ??
                  (dateText.isEmpty ? dateKey(today) : dateText))
              : (dateText.isEmpty ? dateKey(today) : dateText);
          // 有精确周次时，学期末只需要盖住最后一次课；否则维持老语义 +120 天。
          final lastDate = card.draft.dates.isEmpty
              ? null
              : DateTime.tryParse(card.draft.dates.last);
          final semesterEnd = dateKey(
            lastDate != null && weeks.isNotEmpty
                ? lastDate.add(const Duration(days: 7))
                : DateTime.parse(start).add(const Duration(days: 120)),
          );
          await widget.db.insertCourse(
            Course(
              title: title,
              dayOfWeek: card.dayOfWeek,
              startTime: timeText.isEmpty ? '08:00' : timeText,
              endTime: card.endTime.text.trim().isEmpty
                  ? '09:40'
                  : normalizeTimeText(card.endTime.text.trim()),
              location: card.location.text.trim().isEmpty
                  ? null
                  : card.location.text.trim(),
              semesterStart: start,
              semesterEnd: semesterEnd,
              weekParity: card.weekParity,
              weeks: weeks.isEmpty ? null : weeks,
            ),
          );
          break;
      }
      _removeDraft(card);
      _say('已入库：$title');
    } catch (e) {
      _say('入库失败：$e');
    }
  }

  void _removeDraft(DraftCard card) {
    setState(() => _drafts.remove(card));
    card.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI 对话录入')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final message in _messages)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text(message),
                    ),
                  ),
                for (final card in _drafts) _draftCard(card),
              ],
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                // 示例入口：新用户不知道能说什么，同时方便验收时一键填入。
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      ActionChip(
                        key: const Key('ai_sample_1'),
                        label: const Text('周五17点E栋104考试，周日交作业'),
                        onPressed: () =>
                            setState(() => _input.text = '周五17点E栋104考试，周日交作业'),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        key: const Key('ai_sample_2'),
                        label: const Text('12.03E栋103听讲座'),
                        onPressed: () =>
                            setState(() => _input.text = '12.03E栋103听讲座'),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        key: const Key('ai_sample_3'),
                        label: const Text('活动通知（一大段）'),
                        onPressed: () =>
                            setState(() => _input.text = sampleLongNotice),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('ai_input'),
                        controller: _input,
                        decoration: const InputDecoration(
                          hintText: '例如：周五17点E栋104考试，周日交作业',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      key: const Key('ai_pick_image'),
                      tooltip: '从相册选一张通知截图',
                      icon: const Icon(Icons.image_outlined),
                      onPressed: _busy ? null : _parseImage,
                    ),
                    FilledButton(
                      key: const Key('ai_parse'),
                      onPressed: _busy ? null : _parse,
                      child: Text(_busy ? '解析中' : '解析'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _draftCard(DraftCard card) {
    final index = _drafts.indexOf(card) + 1;
    return Card(
      color: Colors.blue.shade50,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '草稿 $index（可修改后确认）',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  key: Key('ai_discard_$index'),
                  tooltip: '丢弃',
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => _removeDraft(card),
                ),
              ],
            ),
            const SizedBox(height: 4),
            DropdownButtonFormField<DraftType>(
              initialValue: card.type,
              decoration: const InputDecoration(labelText: '类型'),
              items: const [
                DropdownMenuItem(value: DraftType.event, child: Text('事件')),
                DropdownMenuItem(value: DraftType.task, child: Text('任务')),
                DropdownMenuItem(value: DraftType.course, child: Text('课程')),
              ],
              onChanged: (value) =>
                  setState(() => card.type = value ?? DraftType.event),
            ),
            if (card.type == DraftType.course) ...[
              DropdownButtonFormField<int>(
                initialValue: card.dayOfWeek,
                decoration: const InputDecoration(labelText: '星期'),
                items: [
                  for (var i = 1; i <= 7; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text('周${'一二三四五六日'[i - 1]}'),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => card.dayOfWeek = value ?? 1),
              ),
              TextField(
                key: Key('ai_draft_weeks_$index'),
                controller: card.weeks,
                decoration: const InputDecoration(
                  labelText: '上课周次（如 14-16，可空）',
                  helperText: '填了就只在这几周响；留空才用下面的每周/单双周',
                ),
              ),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('每周')),
                  ButtonSegment(value: 1, label: Text('单周')),
                  ButtonSegment(value: 2, label: Text('双周')),
                ],
                selected: {card.weekParity},
                onSelectionChanged: (value) =>
                    setState(() => card.weekParity = value.first),
              ),
            ],
            TextField(
              key: Key('ai_draft_title_$index'),
              controller: card.title,
              decoration: const InputDecoration(labelText: '事项'),
            ),
            TextField(
              key: Key('ai_draft_date_$index'),
              controller: card.date,
              decoration: const InputDecoration(labelText: '日期（yyyy-MM-dd）'),
            ),
            TextField(
              key: Key('ai_draft_time_$index'),
              controller: card.time,
              decoration: const InputDecoration(labelText: '时间（HH:mm，可空）'),
            ),
            if (card.type == DraftType.course)
              TextField(
                key: Key('ai_draft_end_time_$index'),
                controller: card.endTime,
                decoration: const InputDecoration(labelText: '结束时间（HH:mm）'),
              ),
            TextField(
              key: Key('ai_draft_location_$index'),
              controller: card.location,
              decoration: const InputDecoration(labelText: '地点'),
            ),
            TextField(
              key: Key('ai_draft_note_$index'),
              controller: card.note,
              decoration: const InputDecoration(labelText: '备注'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: Key('ai_confirm_$index'),
              onPressed: () => _confirmOne(card),
              child: const Text('确认入库'),
            ),
          ],
        ),
      ),
    );
  }
}
