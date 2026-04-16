import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class HelpSpeechSearchScreen extends StatelessWidget {
  const HelpSpeechSearchScreen({super.key});

  static const List<_GuideStep> _steps = [
    _GuideStep(
      title: 'Press the "Start Translating" button.',
      subtitle: '',
      imagePath: 'assets/images/wordswithspeech/wordswithspeech1.png',
    ),
    _GuideStep(
      title: 'Choose the language you want to translate.',
      subtitle:
          'Audio translation is available only for Cebuano, Filipino, and English → Sinama. ',
      imagePath: 'assets/images/wordswithspeech/wordswithspeech2.png',
    ),
    _GuideStep(
      title: 'Press the ‘Record’ button.',
      subtitle:
          'Speak the word in your chosen language, then wait to stop automatically.',
      imagePath: 'assets/images/wordswithspeech/wordswithspeech3.png',
    ),
    _GuideStep(
      title: 'Wait for the Result.',
      subtitle: 'If the word is in the dictionary, it will be translate.',
      imagePath: 'assets/images/wordswithspeech/wordswithspeech4.png',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundWarmOffWhite,
      appBar: AppBar(
        backgroundColor: AppColors.primaryForestGreen,
        foregroundColor: Colors.white,
        title: const Text('Searching Words with Speech'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          const _GuideIntro(
            title: 'Speech Search Guide',
            subtitle: 'Follow steps in order. Tap any screenshot to zoom.',
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < _steps.length; i++) ...[
            _StepCard(index: i + 1, total: _steps.length, step: _steps[i]),
            if (i != _steps.length - 1) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _GuideStep {
  final String title;
  final String subtitle;
  final String imagePath;

  const _GuideStep({
    required this.title,
    required this.subtitle,
    required this.imagePath,
  });
}

class _GuideIntro extends StatelessWidget {
  final String title;
  final String subtitle;

  const _GuideIntro({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2EF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFBFD4CC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.primaryForestGreen,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(
              color: AppColors.textMutedGray,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final int index;
  final int total;
  final _GuideStep step;

  const _StepCard({
    required this.index,
    required this.total,
    required this.step,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadowColor,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.accentMutedGold,
                ),
                child: Text(
                  '$index',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Step $index of $total',
                style: const TextStyle(
                  color: AppColors.textMutedGray,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            step.title,
            style: const TextStyle(
              color: AppColors.textCharcoalGray,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            step.subtitle,
            style: const TextStyle(
              color: AppColors.textMutedGray,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 12),
          _ZoomableHelpImage(imagePath: step.imagePath),
        ],
      ),
    );
  }
}

class _ZoomableHelpImage extends StatelessWidget {
  final String imagePath;

  const _ZoomableHelpImage({required this.imagePath});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        showDialog<void>(
          context: context,
          builder: (context) => Dialog(
            backgroundColor: Colors.black87,
            insetPadding: const EdgeInsets.all(12),
            child: InteractiveViewer(
              maxScale: 4,
              child: Image.asset(imagePath, fit: BoxFit.contain),
            ),
          ),
        );
      },
      borderRadius: BorderRadius.circular(12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          color: const Color(0xFFF6F6F6),
          child: Image.asset(
            imagePath,
            fit: BoxFit.fitWidth,
            errorBuilder: (context, error, stackTrace) => Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 22),
              color: Colors.white,
              child: Text(
                'Missing image: $imagePath',
                style: const TextStyle(
                  color: AppColors.textMutedGray,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
