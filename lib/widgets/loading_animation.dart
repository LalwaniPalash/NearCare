import 'package:flutter/material.dart';

class LoadingAnimation extends StatefulWidget {
  final String stage; // 'vision', 'reasoning', 'done'

  const LoadingAnimation({super.key, required this.stage});

  @override
  State<LoadingAnimation> createState() => _LoadingAnimationState();
}

class _LoadingAnimationState extends State<LoadingAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 1),
      vsync: this,
    )..repeat(reverse: true);
    _pulse = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _stageLabel => switch (widget.stage) {
        'vision' => 'Analysing image...',
        'assessment' => 'Assessing condition...',
        'care_steps' => 'Building care plan...',
        'danger' => 'Checking danger signs...',
        'finalizing' => 'Finalising response...',
        'reasoning' => 'Preparing care plan...',
        _ => 'Processing...',
      };

  String get _stageDetail => switch (widget.stage) {
        'vision' => 'Gemma 4 is examining the photo',
        'assessment' => 'Identifying urgency level',
        'care_steps' => 'Generating step-by-step guidance',
        'danger' => 'Identifying warning signs',
        'finalizing' => 'Almost done',
        'reasoning' => 'Gemma 4 is preparing a care plan',
        _ => '',
      };

  IconData get _icon => switch (widget.stage) {
        'vision' => Icons.remove_red_eye_outlined,
        'assessment' => Icons.monitor_heart_outlined,
        'care_steps' => Icons.medical_services_outlined,
        'danger' => Icons.warning_amber_outlined,
        'finalizing' => Icons.check_circle_outline,
        'reasoning' => Icons.psychology_outlined,
        _ => Icons.hourglass_empty,
      };

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ScaleTransition(
              scale: _pulse,
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _icon,
                  size: 40,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _stageLabel,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            if (_stageDetail.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _stageDetail,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey[600],
                ),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Running on-device. No internet needed.',
              style: TextStyle(fontSize: 12, color: Colors.grey[500]),
            ),
          ],
        ),
      ),
    );
  }
}
