import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/location/location_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../home/home_screen.dart';
import '../onboarding/welcome_screen.dart';
import '../settings/settings_controller.dart';

/// شاشة بداية خفيفة باسم التطبيق تظهر لمدة 1.5 ثانية ثم تنتقل للرئيسية أو شاشة الترحيب.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.settingsController,
    this.locationController,
    this.showWelcome = false,
  });

  final SettingsController settingsController;
  final LocationController? locationController;
  final bool showWelcome;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;
  Timer? _navigationTimer;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: AppDurations.fade,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();

    _navigationTimer = Timer(AppDurations.splash, _openHome);
  }

  void _openHome() {
    if (!mounted) {
      return;
    }
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: AppDurations.pageTransition,
        pageBuilder: (context, animation, secondaryAnimation) {
          if (widget.showWelcome) {
            return WelcomeScreen(
              settingsController: widget.settingsController,
              locationController: widget.locationController,
            );
          }
          return HomeScreen(
            settingsController: widget.settingsController,
            locationController: widget.locationController,
          );
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _fadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      color: palette.primarySoft,
                      borderRadius: BorderRadius.circular(AppRadii.lg),
                      border: Border.all(color: palette.border),
                    ),
                    child: Icon(
                      Icons.spa_rounded,
                      size: 42,
                      color: palette.primary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    l10n.appName,
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                          color: palette.primary,
                        ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    l10n.splashTagline,
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
