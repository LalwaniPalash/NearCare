import 'dart:convert';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'gemma_service.dart';

class HistoryEntry {
  final int? id;
  final DateTime timestamp;
  final String? description;
  final String? imagePath;
  final String urgency;
  final String whatISee;
  final List<String> steps;
  final List<String> dangerSigns;
  final String referralAdvice;
  final int followUpDays;

  const HistoryEntry({
    this.id,
    required this.timestamp,
    this.description,
    this.imagePath,
    required this.urgency,
    required this.whatISee,
    required this.steps,
    required this.dangerSigns,
    required this.referralAdvice,
    required this.followUpDays,
  });

  String get descriptionPreview {
    if (description != null && description!.trim().isNotEmpty) {
      return description!.trim();
    }
    return 'Photo assessment';
  }

  Map<String, dynamic> toMap() => {
        'timestamp': timestamp.millisecondsSinceEpoch,
        'description': description,
        'image_path': imagePath,
        'urgency': urgency,
        'what_i_see': whatISee,
        'steps_json': jsonEncode(steps),
        'danger_signs_json': jsonEncode(dangerSigns),
        'referral_advice': referralAdvice,
        'follow_up_days': followUpDays,
      };

  factory HistoryEntry.fromMap(Map<String, dynamic> map) => HistoryEntry(
        id: map['id'] as int?,
        timestamp:
            DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int),
        description: map['description'] as String?,
        imagePath: map['image_path'] as String?,
        urgency: map['urgency'] as String,
        whatISee: map['what_i_see'] as String? ?? '',
        steps: List<String>.from(
            jsonDecode(map['steps_json'] as String? ?? '[]') as List),
        dangerSigns: List<String>.from(
            jsonDecode(map['danger_signs_json'] as String? ?? '[]') as List),
        referralAdvice: map['referral_advice'] as String? ?? '',
        followUpDays: map['follow_up_days'] as int? ?? 0,
      );

  factory HistoryEntry.fromResult({
    required AssessmentResult result,
    String? description,
    String? imagePath,
  }) =>
      HistoryEntry(
        timestamp: DateTime.now(),
        description: description?.trim().isNotEmpty == true ? description : null,
        imagePath: imagePath,
        urgency: result.urgency,
        whatISee: result.whatISee,
        steps: result.steps,
        dangerSigns: result.dangerSigns,
        referralAdvice: result.referralAdvice,
        followUpDays: result.followUpDays,
      );
}

class HistoryService {
  static final HistoryService _instance = HistoryService._();
  factory HistoryService() => _instance;
  HistoryService._();

  Database? _db;

  Future<Database> get _database async {
    _db ??= await _openDb();
    return _db!;
  }

  Future<Database> _openDb() async {
    final dbPath = join(await getDatabasesPath(), 'nearcare_history.db');
    return openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, _) => db.execute('''
        CREATE TABLE assessments (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          timestamp INTEGER NOT NULL,
          description TEXT,
          image_path TEXT,
          urgency TEXT NOT NULL,
          what_i_see TEXT,
          steps_json TEXT,
          danger_signs_json TEXT,
          referral_advice TEXT,
          follow_up_days INTEGER
        )
      '''),
    );
  }

  Future<void> save(HistoryEntry entry) async {
    final db = await _database;
    await db.insert('assessments', entry.toMap());
  }

  Future<List<HistoryEntry>> loadAll() async {
    final db = await _database;
    final rows =
        await db.query('assessments', orderBy: 'timestamp DESC');
    return rows.map(HistoryEntry.fromMap).toList();
  }

  Future<void> delete(int id) async {
    final db = await _database;
    await db.delete('assessments', where: 'id = ?', whereArgs: [id]);
  }
}
