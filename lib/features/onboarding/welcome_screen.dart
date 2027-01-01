import 'package:flutter/material.dart';

import '../../core/location/location_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../home/home_screen.dart';
import '../settings/settings_controller.dart';
import 'onboarding_service.dart';

/// شاشة ترحيب قصيرة من 3 بطاقات يمكن تخطيها فوراً بدون أي تعقيد.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.settingsController,
    this.locationController,
    this.service,
    this.popOnFinish = false,
  });

  final SettingsController settingsController;
  final LocationController? locationController;
  final OnboardingService? service;
  final bool popOnFinish;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final PageController _pageController = PageController();
  late final OnboardingService _service;
  int _pageIndex = 0;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? const OnboardingService();
  }

  Future<void> _finish() async {
    await _service.markSeen();
    if (!mounted) {
      return;
    }
    if (widget.popOnFinish) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => HomeScreen(
          settingsController: widget.settingsController,
          locationController: widget.locationController,
        ),
      ),
    );
  }

  void _next() {
    if (_pageIndex < 2) {
      _pageController.nextPage(
        duration: AppDurations.pageTransition,
        curve: Curves.easeOut,
      );
    } else {
      _finish();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final slides = <(IconData, String, String)>[
      (
        Icons.schedule_rounded,
        l10n.welcomeSlide1Title,
        l10n.welcomeSlide1Body,
      ),
      (
        Icons.menu_book_rounded,
        l10n.welcomeSlide2Title,
        l10n.welcomeSlide2Body,
      ),
      (
        Icons.lock_outline_rounded,
        l10n.welcomeSlide3Title,
        l10n.welcomeSlide3Body,
      ),
    ];

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: _finish,
                  child: Text(l10n.welcomeSkip),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: slides.length,
                  onPageChanged: (i) => setState(() => _pageIndex = i),
                  itemBuilder: (context, i) {
                    final slide = slides[i];
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 88,
                              height: 88,
                              decoration: BoxDecoration(
                                color: palette.primarySoft,
                                borderRadius:
                                    BorderRadius.circular(AppRadii.lg),
                                border: Border.all(color: palette.border),
                              ),
                              child: Icon(
                                slide.$1,
                                size: 42,
                                color: palette.primary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            Text(
                              slide.$2,
                              style: Theme.of(context).textTheme.headlineSmall,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              slide.$3,
                              style: Theme.of(context).textTheme.bodyLarge,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List<Widget>.generate(slides.length, (i) {
                  final active = i == _pageIndex;
                  return Container(
                    width: active ? 22 : 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: active ? palette.primary : palette.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _next,
                  child: Text(
                    _pageIndex == slides.length - 1
                        ? l10n.welcomeStart
                        : l10n.welcomeNext,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
