import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class ProtocolDatabase {
  static Database? _db;

  static Future<Database> get db async {
    _db ??= await _init();
    return _db!;
  }

  static Future<Database> _init() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'protocols.db');

    return openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE conditions (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            category TEXT NOT NULL,
            danger_signs TEXT NOT NULL,
            steps TEXT NOT NULL,
            medications TEXT NOT NULL,
            referral_threshold TEXT NOT NULL,
            follow_up_days INTEGER NOT NULL,
            always_refer INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await _seed(db);
      },
    );
  }

  static Future<void> _seed(Database db) async {
    final raw = await rootBundle.loadString('assets/data/protocols.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final conditions = data['conditions'] as List<dynamic>;

    final batch = db.batch();
    for (final c in conditions) {
      batch.insert('conditions', {
        'id': c['id'],
        'name': c['name'],
        'category': c['category'],
        'danger_signs': jsonEncode(c['danger_signs']),
        'steps': jsonEncode(c['steps']),
        'medications': jsonEncode(c['medications']),
        'referral_threshold': c['referral_threshold'],
        'follow_up_days': c['follow_up_days'],
        'always_refer': (c['always_refer'] == true) ? 1 : 0,
      });
    }
    await batch.commit();
  }

  static Future<Map<String, dynamic>?> queryProtocol(String conditionId) async {
    final database = await db;
    final rows = await database.query(
      'conditions',
      where: 'id = ?',
      whereArgs: [conditionId],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return {
      ...row,
      'danger_signs': jsonDecode(row['danger_signs'] as String),
      'steps': jsonDecode(row['steps'] as String),
      'medications': jsonDecode(row['medications'] as String),
    };
  }

  static Future<List<Map<String, dynamic>>> searchConditions(String query) async {
    final database = await db;
    final rows = await database.query(
      'conditions',
      where: 'name LIKE ? OR category LIKE ?',
      whereArgs: ['%$query%', '%$query%'],
    );
    return rows.map((row) => {
      ...row,
      'danger_signs': jsonDecode(row['danger_signs'] as String),
      'steps': jsonDecode(row['steps'] as String),
      'medications': jsonDecode(row['medications'] as String),
    }).toList();
  }

  static Future<List<Map<String, dynamic>>> allConditions() async {
    final database = await db;
    return database.query('conditions', orderBy: 'category, name');
  }
}
