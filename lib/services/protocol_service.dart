import 'dart:convert';
import 'package:flutter/services.dart';

class ProtocolService {
  static final ProtocolService _instance = ProtocolService._();
  factory ProtocolService() => _instance;
  ProtocolService._();

  List<Map<String, dynamic>>? _conditions;

  // Keyword → condition IDs. Longest/most-specific phrases first so they
  // match before their single-word components.
  static const List<(String, String)> _keywordMap = [
    ('dog bite', 'animal_bite'),
    ('animal bite', 'animal_bite'),
    ('snake bite', 'snake_bite'),
    ('loose stool', 'diarrhea'),
    ('pink eye', 'eye_infection'),
    ('red eye', 'eye_infection'),
    ('chest pain', 'chest_pain'),
    ('fast breathing', 'respiratory_fast_breathing'),
    ('difficulty breathing', 'respiratory_fast_breathing'),
    ('hard to breathe', 'respiratory_fast_breathing'),
    ('back acne', 'skin_infection'),
    ('skin rash', 'scabies'),
    ('newborn', 'newborn_danger'),
    ('new born', 'newborn_danger'),
    ('seizure', 'headache_severe'),
    ('convulsion', 'headache_severe'),
    ('convulsing', 'headache_severe'),
    ('fits', 'headache_severe'),
    ('shaking uncontrollably', 'headache_severe'),
    ('pregnant', 'pregnancy_danger'),
    ('pregnancy', 'pregnancy_danger'),
    ('vomit', 'diarrhea'),
    ('diarrhea', 'diarrhea'),
    ('diarrhoea', 'diarrhea'),
    ('headache', 'headache_severe'),
    ('fever', 'fever'),
    ('temperature', 'fever'),
    ('chills', 'fever'),
    ('bleed', 'wound_cut'),
    ('bleeding', 'wound_cut'),
    ('wound', 'wound_cut'),
    ('cut', 'wound_cut'),
    ('laceration', 'wound_cut'),
    ('burn', 'burn_minor'),
    ('dehydrat', 'dehydration'),
    ('sunken eyes', 'dehydration'),
    ('allerg', 'allergic_reaction'),
    ('hives', 'allergic_reaction'),
    ('anaphyla', 'allergic_reaction'),
    ('snake', 'snake_bite'),
    ('venom', 'snake_bite'),
    ('swelling', 'allergic_reaction'),
    ('bite', 'animal_bite'),
    ('dog', 'animal_bite'),
    ('monkey', 'animal_bite'),
    ('chest', 'chest_pain'),
    ('heart', 'chest_pain'),
    ('breath', 'respiratory_fast_breathing'),
    ('breathe', 'respiratory_fast_breathing'),
    ('acne', 'skin_infection'),
    ('pimple', 'skin_infection'),
    ('abscess', 'skin_infection'),
    ('boil', 'skin_infection'),
    ('skin infection', 'skin_infection'),
    ('itch', 'scabies'),
    ('rash', 'scabies'),
    ('scabies', 'scabies'),
    ('eye', 'eye_infection'),
    ('ear pain', 'ear_pain'),
    ('ear', 'ear_pain'),
    ('tooth', 'toothache'),
    ('teeth', 'toothache'),
    ('dental', 'toothache'),
    ('sprain', 'sprain'),
    ('ankle', 'sprain'),
    ('muscle pain', 'sprain'),
    ('malnutrit', 'malnutrition'),
    ('underweight', 'malnutrition'),
    ('baby', 'newborn_danger'),
    ('infant', 'newborn_danger'),
  ];

  Future<void> load() async {
    if (_conditions != null) return;
    final raw = await rootBundle.loadString('assets/data/protocols.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    _conditions = List<Map<String, dynamic>>.from(data['conditions'] as List);
  }

  /// Returns formatted ASHA/MOHFW protocol context for injection into the
  /// system prompt, or null if no match is found.
  String? buildContext(String userText) {
    if (_conditions == null || userText.trim().isEmpty) return null;
    final lower = userText.toLowerCase();

    final matched = <String>{};
    for (final (keyword, id) in _keywordMap) {
      if (lower.contains(keyword)) {
        matched.add(id);
        if (matched.length >= 2) break; // cap at 2 to keep prompt short
      }
    }
    if (matched.isEmpty) return null;

    final buffer = StringBuffer();
    buffer.writeln('REFERENCE PROTOCOLS (Government health guidelines for rural India):');

    for (final id in matched) {
      final condition = _conditions!.firstWhere(
        (c) => c['id'] == id,
        orElse: () => <String, dynamic>{},
      );
      if (condition.isEmpty) continue;

      buffer.writeln('\n[${condition['name']}]');

      final steps = List<String>.from(condition['steps'] as List? ?? []);
      if (steps.isNotEmpty) {
        buffer.writeln('Steps:');
        for (int i = 0; i < steps.length; i++) {
          buffer.writeln('${i + 1}. ${steps[i]}');
        }
      }

      final danger = List<String>.from(condition['danger_signs'] as List? ?? []);
      if (danger.isNotEmpty) {
        buffer.writeln('Danger signs: ${danger.join('; ')}');
      }

      final referral = condition['referral_threshold'] as String?;
      if (referral != null && referral.isNotEmpty) {
        buffer.writeln('Refer to hospital if: $referral');
      }

      final meds = List<Map<String, dynamic>>.from(
          condition['medications'] as List? ?? []);
      if (meds.isNotEmpty) {
        buffer.writeln('Medicines available at PHC:');
        for (final m in meds) {
          final name = m['name'] as String? ?? '';
          final dose = m['dose'] as String? ??
              (m['dose_per_kg'] != null
                  ? '${m['dose_per_kg']} mg/kg — ${m['frequency'] ?? ''}'
                  : '');
          if (name.isNotEmpty) buffer.writeln('- $name: $dose');
        }
      }
    }

    return buffer.toString().trim();
  }
}
