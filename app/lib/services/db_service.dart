import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/course.dart';
import '../models/event_item.dart';
import '../models/task.dart';
import 'backup_codec.dart';

/// 三张业务表：课程是规则，事件/任务是一次性实例。显示层才混排。
class AppData {
  const AppData({
    required this.courses,
    required this.events,
    required this.tasks,
  });

  final List<Course> courses;
  final List<EventItem> events;
  final List<TaskItem> tasks;
}

class DbService {
  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null) return existing;
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'todo_app.db'),
      version: 6,
      onCreate: _createTables,
      onUpgrade: _upgradeTables,
    );
    _database = db;
    return db;
  }

  Future<void> init() async => database;

  Future<void> _createTables(Database db, int version) async {
    await db.execute('''
      CREATE TABLE courses(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        day_of_week INTEGER NOT NULL,
        start_time TEXT NOT NULL,
        end_time TEXT NOT NULL,
        location TEXT,
        color TEXT,
        note TEXT,
        semester_start TEXT NOT NULL,
        semester_end TEXT NOT NULL,
        week_parity INTEGER NOT NULL DEFAULT 0,
        teacher TEXT,
        weeks TEXT,
        remind_before_minutes INTEGER NOT NULL DEFAULT 10
      )
    ''');
    // 上面 courses 的 DEFAULT 10 是历史兼容值，别跟着 defaultCourseLeadMinutes(30) 改：
    // 正常路径都经 Course 模型显式写入提前量，这个 DEFAULT 只在裸 SQL 插入时兜底；
    // 老库 v5→v6 迁移也用 10（见下方 _upgradeTables），免得老课程提醒突然提前 20 分钟。
    await db.execute('''
      CREATE TABLE events(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        start_at TEXT NOT NULL,
        location TEXT,
        note TEXT,
        done INTEGER NOT NULL DEFAULT 0,
        remind_before_minutes INTEGER NOT NULL DEFAULT 0,
        priority INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE tasks(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        due_date TEXT NOT NULL,
        due_time TEXT,
        location TEXT,
        note TEXT,
        done INTEGER NOT NULL DEFAULT 0,
        remind_before_minutes INTEGER NOT NULL DEFAULT 0,
        priority INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  /// v1 → v2：课程补 note 字段（课程也要能写「带教材」这类备注）。
  /// v2 → v3：事件和任务补 remind_before_minutes（提前量，V3）。
  /// v3 → v4：事件和任务补 priority（优先级标签，V3）。
  /// v4 → v5：课程补 teacher 和 weeks（教师、精确周次，V4 课表导入）。
  /// v5 → v6：课程补 remind_before_minutes（课程提前量可配置，2026-11-23）。
  ///   默认值给 10 而不是 0——加字段前课程就是固定提前 10 分钟，
  ///   老用户升级后提醒时刻不能突然变成上课那一秒。
  ///   2026-11-28 起新建课程默认改成 30，但这里迁移仍给 10：老库里的课
  ///   本来就是 10，升级不该偷偷改用户的提醒时刻。两者是有意不同。
  ///
  /// 每步都用 PRAGMA 先查列，避免「列已存在」时 ALTER 报错。
  Future<void> _upgradeTables(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await _addColumnIfMissing(db, 'courses', 'note', 'TEXT');
    }
    if (oldVersion < 3) {
      await _addColumnIfMissing(
        db,
        'events',
        'remind_before_minutes',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'tasks',
        'remind_before_minutes',
        'INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (oldVersion < 5) {
      // 真实课表的周次是任意集合（3-12,15-18），week_parity 表达不了；
      // teacher 则来自教务系统导出文件。
      await _addColumnIfMissing(db, 'courses', 'teacher', 'TEXT');
      await _addColumnIfMissing(db, 'courses', 'weeks', 'TEXT');
    }
    if (oldVersion < 6) {
      await _addColumnIfMissing(
        db,
        'courses',
        'remind_before_minutes',
        'INTEGER NOT NULL DEFAULT 10',
      );
    }
    if (oldVersion < 4) {
      await _addColumnIfMissing(
        db,
        'events',
        'priority',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'tasks',
        'priority',
        'INTEGER NOT NULL DEFAULT 0',
      );
    }
  }

  Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    final names = columns.map((row) => row['name']).toSet();
    if (names.contains(column)) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
  }

  Future<int> insertCourse(Course item) async =>
      (await database).insert('courses', item.toMap()..remove('id'));
  Future<int> insertEvent(EventItem item) async =>
      (await database).insert('events', item.toMap()..remove('id'));
  Future<int> insertTask(TaskItem item) async =>
      (await database).insert('tasks', item.toMap()..remove('id'));

  /// 编辑用：按 id 取完整对象（显示层的 TimelineEntry 字段不全）。
  Future<Course?> findCourse(int id) async {
    final rows = await (await database).query(
      'courses',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Course.fromMap(rows.first);
  }

  Future<EventItem?> findEvent(int id) async {
    final rows = await (await database).query(
      'events',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : EventItem.fromMap(rows.first);
  }

  Future<TaskItem?> findTask(int id) async {
    final rows = await (await database).query(
      'tasks',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : TaskItem.fromMap(rows.first);
  }

  Future<void> updateCourse(Course item) async {
    final id = item.id;
    if (id == null) throw ArgumentError('更新课程需要 id');
    await (await database).update(
      'courses',
      item.toMap(),
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> updateEvent(EventItem item) async {
    final id = item.id;
    if (id == null) throw ArgumentError('更新事件需要 id');
    await (await database).update(
      'events',
      item.toMap(),
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> updateTask(TaskItem item) async {
    final id = item.id;
    if (id == null) throw ArgumentError('更新任务需要 id');
    await (await database).update(
      'tasks',
      item.toMap(),
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteCourse(int id) async =>
      (await database).delete('courses', where: 'id = ?', whereArgs: [id]);

  Future<void> deleteEvent(int id) async =>
      (await database).delete('events', where: 'id = ?', whereArgs: [id]);

  Future<void> deleteTask(int id) async =>
      (await database).delete('tasks', where: 'id = ?', whereArgs: [id]);

  Future<void> setTaskDone(int id, {required bool done}) async {
    await (await database).update(
      'tasks',
      {'done': done ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 事件型待办也支持勾选（2026-11-25）。
  ///
  /// 表里从 V1 起就有 `done` 列，只是一直没有写入接口 —— 日程页只能给任务
  /// 打勾，考试、讲座这种做完了也没地方标记。
  Future<void> setEventDone(int id, {required bool done}) async {
    await (await database).update(
      'events',
      {'done': done ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<AppData> queryAll() async {
    final db = await database;
    final courses = await db.query(
      'courses',
      orderBy: 'day_of_week, start_time',
    );
    final events = await db.query('events', orderBy: 'start_at');
    final tasks = await db.query('tasks', orderBy: 'due_date, due_time');
    return AppData(
      courses: courses.map(Course.fromMap).toList(),
      events: events.map(EventItem.fromMap).toList(),
      tasks: tasks.map(TaskItem.fromMap).toList(),
    );
  }

  Future<BackupData> exportData() async {
    final data = await queryAll();
    return BackupData(
      courses: data.courses,
      events: data.events,
      tasks: data.tasks,
    );
  }

  /// 覆盖式恢复：事务内清空三表再写入，任何失败整体回滚。
  Future<void> restore(BackupData data) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('courses');
      await txn.delete('events');
      await txn.delete('tasks');
      for (final item in data.courses) {
        await txn.insert('courses', item.toMap()..remove('id'));
      }
      for (final item in data.events) {
        await txn.insert('events', item.toMap()..remove('id'));
      }
      for (final item in data.tasks) {
        await txn.insert('tasks', item.toMap()..remove('id'));
      }
    });
  }
}
