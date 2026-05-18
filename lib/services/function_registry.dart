import 'package:flutter_gemma/flutter_gemma.dart';
import '../data/database.dart';

typedef ToolHandler = Future<Map<String, dynamic>> Function(Map<String, dynamic> args);

class FunctionRegistry {
  static final Map<String, ToolHandler> _handlers = {
    'query_treatment_protocol': _queryTreatmentProtocol,
    'check_referral_needed': _checkReferralNeeded,
    'get_medication_guidance': _getMedicationGuidance,
  };

  static final List<Tool> tools = [
    const Tool(
      name: 'query_treatment_protocol',
      description:
          'Look up the step-by-step treatment protocol for a medical condition. Returns care steps, danger signs, and follow-up timeline.',
      parameters: {
        'type': 'object',
        'properties': {
          'condition': {
            'type': 'string',
            'description':
                'Condition ID: wound_cut, burn_minor, fever, diarrhea, skin_infection, eye_infection, snake_bite, respiratory_fast_breathing, malnutrition, dehydration, animal_bite, scabies, sprain, headache_severe, chest_pain, ear_pain, allergic_reaction, toothache, pregnancy_danger, newborn_danger',
          },
          'severity': {
            'type': 'string',
            'enum': ['mild', 'moderate', 'severe'],
            'description': 'Estimated severity based on visual assessment',
          },
        },
        'required': ['condition', 'severity'],
      },
    ),
    const Tool(
      name: 'check_referral_needed',
      description:
          'Determine if the patient needs hospital referral or can be managed at home. Returns urgency level (GREEN/YELLOW/RED) and reason.',
      parameters: {
        'type': 'object',
        'properties': {
          'condition': {
            'type': 'string',
            'description': 'The condition ID',
          },
          'symptoms': {
            'type': 'string',
            'description': 'Comma-separated observed symptoms',
          },
          'danger_signs_present': {
            'type': 'array',
            'items': {'type': 'string'},
            'description': 'List of danger signs observed',
          },
        },
        'required': ['condition', 'symptoms', 'danger_signs_present'],
      },
    ),
    const Tool(
      name: 'get_medication_guidance',
      description:
          'Get weight-based dosing guidance for a medication. Returns clear instructions for health workers.',
      parameters: {
        'type': 'object',
        'properties': {
          'medication': {
            'type': 'string',
            'description': 'Medication name: paracetamol, ORS, zinc, etc.',
          },
          'patient_weight_kg': {
            'type': 'number',
            'description': 'Patient weight in kg. Use 0 if unknown (adult assumed).',
          },
          'patient_age_months': {
            'type': 'number',
            'description': 'Patient age in months. Use 0 for adults.',
          },
        },
        'required': ['medication', 'patient_weight_kg'],
      },
    ),
  ];

  static Future<Map<String, dynamic>> dispatch(
      String name, Map<String, dynamic> args) async {
    final handler = _handlers[name];
    if (handler == null) return {'error': 'Unknown tool: $name'};
    try {
      return await handler(args);
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> _queryTreatmentProtocol(
      Map<String, dynamic> args) async {
    final conditionId = args['condition'] as String;
    final severity = args['severity'] as String;
    final protocol = await ProtocolDatabase.queryProtocol(conditionId);
    if (protocol == null) {
      return {'error': 'Condition not found: $conditionId'};
    }
    return {
      'condition': protocol['name'],
      'severity': severity,
      'steps': protocol['steps'],
      'danger_signs': protocol['danger_signs'],
      'referral_threshold': protocol['referral_threshold'],
      'follow_up_days': protocol['follow_up_days'],
      'always_refer': protocol['always_refer'] == 1,
    };
  }

  static Future<Map<String, dynamic>> _checkReferralNeeded(
      Map<String, dynamic> args) async {
    final conditionId = args['condition'] as String;
    final dangerSigns = (args['danger_signs_present'] as List<dynamic>)
        .map((e) => e.toString())
        .toList();
    final protocol = await ProtocolDatabase.queryProtocol(conditionId);
    final alwaysRefer = protocol?['always_refer'] == 1;

    if (alwaysRefer || dangerSigns.isNotEmpty) {
      return {
        'urgency': 'RED',
        'reason': alwaysRefer
            ? 'This condition always requires hospital care.'
            : 'Danger signs present: ${dangerSigns.join(", ")}',
        'action': 'Go to hospital NOW. Do not delay.',
        'referral_threshold': protocol?['referral_threshold'] ?? '',
      };
    }

    return {
      'urgency': 'YELLOW',
      'reason': 'No danger signs at this time.',
      'action': 'Manage at home. Return if danger signs develop.',
      'referral_threshold': protocol?['referral_threshold'] ?? '',
    };
  }

  static Future<Map<String, dynamic>> _getMedicationGuidance(
      Map<String, dynamic> args) async {
    final medication = (args['medication'] as String).toLowerCase().trim();
    final weightKg = (args['patient_weight_kg'] as num).toDouble();
    final ageMonths = (args['patient_age_months'] as num?)?.toDouble() ?? 0;

    if (medication.contains('paracetamol')) {
      if (weightKg <= 0) {
        return {
          'medication': 'Paracetamol',
          'dose': 'Adult: 500-1000 mg every 6 hours. Max 4g per day.',
        };
      }
      final dose = (weightKg * 15).clamp(0, 1000).round();
      return {
        'medication': 'Paracetamol',
        'dose': '$dose mg every 6 hours. Max 4 doses per day.',
        'weight_kg': weightKg,
      };
    }

    if (medication.contains('ors') || medication.contains('rehydration')) {
      final mlNeeded = weightKg > 0 ? (weightKg * 75).round() : 0;
      return {
        'medication': 'ORS',
        'dose': mlNeeded > 0
            ? '$mlNeeded ml over 4 hours. Give sips continuously.'
            : '200-400 ml after each loose stool.',
        'how_to_make': '1 litre water + 6 flat teaspoons sugar + half teaspoon salt.',
      };
    }

    if (medication.contains('zinc')) {
      return {
        'medication': 'Zinc tablet',
        'dose':
            ageMonths < 6 ? '10 mg daily for 14 days' : '20 mg daily for 14 days',
      };
    }

    return {
      'medication': medication,
      'note': 'Refer to protocol card or doctor for specific dosing.',
    };
  }
}
