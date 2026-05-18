import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ProtocolsScreen extends StatefulWidget {
  const ProtocolsScreen({super.key});

  @override
  State<ProtocolsScreen> createState() => _ProtocolsScreenState();
}

class _ProtocolsScreenState extends State<ProtocolsScreen> {
  List<Map<String, dynamic>> _conditions = [];
  String _search = '';
  bool _loading = true;

  static const _categoryMeta = {
    'emergency':      (_CategoryMeta('Emergency', Icons.emergency, Color(0xFFB71C1C), Color(0xFFFFEBEE))),
    'wound':          (_CategoryMeta('Wound Care', Icons.healing, Color(0xFF1565C0), Color(0xFFE3F2FD))),
    'systemic':       (_CategoryMeta('General', Icons.thermostat, Color(0xFFE65100), Color(0xFFFFF3E0))),
    'respiratory':    (_CategoryMeta('Breathing', Icons.air, Color(0xFF0277BD), Color(0xFFE1F5FE))),
    'digestive':      (_CategoryMeta('Digestive', Icons.water_drop, Color(0xFF2E7D32), Color(0xFFE8F5E9))),
    'skin':           (_CategoryMeta('Skin', Icons.person, Color(0xFF6A1B9A), Color(0xFFF3E5F5))),
    'eye':            (_CategoryMeta('Eye', Icons.visibility, Color(0xFF00695C), Color(0xFFE0F2F1))),
    'ear':            (_CategoryMeta('Ear', Icons.hearing, Color(0xFF4527A0), Color(0xFFEDE7F6))),
    'dental':         (_CategoryMeta('Dental', Icons.sentiment_satisfied, Color(0xFF558B2F), Color(0xFFF9FBE7))),
    'neurological':   (_CategoryMeta('Neurological', Icons.psychology, Color(0xFF37474F), Color(0xFFECEFF1))),
    'musculoskeletal':(_CategoryMeta('Muscle/Bone', Icons.fitness_center, Color(0xFF4E342E), Color(0xFFEFEBE9))),
    'nutrition':      (_CategoryMeta('Nutrition', Icons.restaurant, Color(0xFF558B2F), Color(0xFFF1F8E9))),
    'maternal':       (_CategoryMeta('Pregnancy', Icons.pregnant_woman, Color(0xFFC62828), Color(0xFFFFEBEE))),
    'newborn':        (_CategoryMeta('Newborn', Icons.child_care, Color(0xFFAD1457), Color(0xFFFCE4EC))),
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final raw = await rootBundle.loadString('assets/data/protocols.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    setState(() {
      _conditions = List<Map<String, dynamic>>.from(data['conditions'] as List);
      _loading = false;
    });
  }

  List<Map<String, dynamic>> get _filtered {
    if (_search.isEmpty) return _conditions;
    final q = _search.toLowerCase();
    return _conditions.where((c) {
      return (c['name'] as String).toLowerCase().contains(q) ||
          (c['category'] as String).toLowerCase().contains(q);
    }).toList();
  }

  Map<String, List<Map<String, dynamic>>> get _grouped {
    final Map<String, List<Map<String, dynamic>>> out = {};
    for (final c in _filtered) {
      final cat = c['category'] as String;
      out.putIfAbsent(cat, () => []).add(c);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Health Directory', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF1565C0),
        foregroundColor: Colors.white,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              onChanged: (v) => setState(() => _search = v),
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Search conditions...',
                hintStyle: const TextStyle(color: Colors.white60),
                prefixIcon: const Icon(Icons.search, color: Colors.white70),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.15),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF1565C0)))
          : _filtered.isEmpty
              ? const Center(child: Text('No conditions found', style: TextStyle(color: Colors.grey)))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: _grouped.entries.map((entry) {
                    final meta = _categoryMeta[entry.key] ??
                        _CategoryMeta(entry.key, Icons.medical_services, Colors.grey, Colors.grey.shade100);
                    return _CategorySection(
                      meta: meta,
                      conditions: entry.value,
                    );
                  }).toList(),
                ),
    );
  }
}

class _CategorySection extends StatelessWidget {
  final _CategoryMeta meta;
  final List<Map<String, dynamic>> conditions;

  const _CategorySection({required this.meta, required this.conditions});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8, top: 8),
          child: Row(
            children: [
              Icon(meta.icon, color: meta.color, size: 18),
              const SizedBox(width: 8),
              Text(
                meta.label.toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: meta.color,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ),
        ...conditions.map((c) => _ConditionCard(condition: c, meta: meta)),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _ConditionCard extends StatelessWidget {
  final Map<String, dynamic> condition;
  final _CategoryMeta meta;

  const _ConditionCard({required this.condition, required this.meta});

  @override
  Widget build(BuildContext context) {
    final dangerSigns = List<String>.from(condition['danger_signs'] as List? ?? []);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => _ProtocolDetailScreen(condition: condition, meta: meta),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: meta.bgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(meta.icon, color: meta.color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      condition['name'] as String,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                    if (dangerSigns.isNotEmpty)
                      Text(
                        '${dangerSigns.length} danger sign${dangerSigns.length > 1 ? 's' : ''}',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: Colors.grey[400]),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProtocolDetailScreen extends StatelessWidget {
  final Map<String, dynamic> condition;
  final _CategoryMeta meta;

  const _ProtocolDetailScreen({required this.condition, required this.meta});

  @override
  Widget build(BuildContext context) {
    final steps = List<String>.from(condition['steps'] as List? ?? []);
    final dangerSigns = List<String>.from(condition['danger_signs'] as List? ?? []);
    final meds = List<Map<String, dynamic>>.from(condition['medications'] as List? ?? []);
    final referral = condition['referral_threshold'] as String? ?? '';
    final followUp = condition['follow_up_days'];

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(condition['name'] as String,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: meta.color,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (dangerSigns.isNotEmpty) ...[
            _SectionCard(
              color: const Color(0xFFB71C1C),
              bgColor: const Color(0xFFFFEBEE),
              icon: Icons.warning_amber_rounded,
              title: 'DANGER SIGNS — Go to hospital if:',
              children: dangerSigns
                  .map((s) => _BulletRow(text: s, color: const Color(0xFFB71C1C)))
                  .toList(),
            ),
            const SizedBox(height: 12),
          ],
          _SectionCard(
            color: const Color(0xFF1565C0),
            bgColor: const Color(0xFFE3F2FD),
            icon: Icons.checklist,
            title: 'What To Do',
            children: steps.asMap().entries.map((e) {
              return _NumberedRow(number: e.key + 1, text: e.value);
            }).toList(),
          ),
          if (meds.isNotEmpty) ...[
            const SizedBox(height: 12),
            _SectionCard(
              color: const Color(0xFF2E7D32),
              bgColor: const Color(0xFFE8F5E9),
              icon: Icons.medication,
              title: 'Medicines',
              children: meds.map((m) {
                final name = m['name'] as String? ?? '';
                final dose = m['dose'] as String? ??
                    (m['dose_per_kg'] != null
                        ? '${m['dose_per_kg']} mg/kg  •  ${m['frequency'] ?? ''}'
                        : '');
                return _MedRow(name: name, dose: dose);
              }).toList(),
            ),
          ],
          if (referral.isNotEmpty) ...[
            const SizedBox(height: 12),
            _SectionCard(
              color: const Color(0xFFE65100),
              bgColor: const Color(0xFFFFF3E0),
              icon: Icons.local_hospital,
              title: 'Refer to Hospital If',
              children: [_BulletRow(text: referral, color: const Color(0xFFE65100))],
            ),
          ],
          if (followUp != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_today, color: Colors.grey, size: 18),
                  const SizedBox(width: 10),
                  Text(
                    'Follow up in $followUp days',
                    style: const TextStyle(fontSize: 14, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final Color color;
  final Color bgColor;
  final IconData icon;
  final String title;
  final List<Widget> children;

  const _SectionCard({
    required this.color,
    required this.bgColor,
    required this.icon,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(11),
                topRight: Radius.circular(11),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: color, size: 18),
                const SizedBox(width: 8),
                Text(title,
                    style: TextStyle(
                        fontWeight: FontWeight.bold, color: color, fontSize: 13)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}

class _BulletRow extends StatelessWidget {
  final String text;
  final Color color;

  const _BulletRow({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Icon(Icons.circle, size: 7, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14, height: 1.4))),
        ],
      ),
    );
  }
}

class _NumberedRow extends StatelessWidget {
  final int number;
  final String text;

  const _NumberedRow({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: const Color(0xFF1565C0),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text('$number',
                  style: const TextStyle(
                      color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14, height: 1.4))),
        ],
      ),
    );
  }
}

class _MedRow extends StatelessWidget {
  final String name;
  final String dose;

  const _MedRow({required this.name, required this.dose});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.circle, size: 7, color: Color(0xFF2E7D32)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                if (dose.isNotEmpty)
                  Text(dose, style: TextStyle(fontSize: 13, color: Colors.grey[600])),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryMeta {
  final String label;
  final IconData icon;
  final Color color;
  final Color bgColor;

  const _CategoryMeta(this.label, this.icon, this.color, this.bgColor);
}
