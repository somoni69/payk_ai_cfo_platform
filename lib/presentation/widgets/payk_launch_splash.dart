import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/theme_extensions.dart';
import 'payk_logo.dart';

/// Pure solid-surface launch splash animation using PAYK brand marks.
///
/// Motion choreography (compositor-only Transform + Opacity, zero glass/neon):
/// 1. App mark (`app_icon_master.png`) enters with ease-out scale + lift.
/// 2. Smooth cross-reveal into the full horizontal wordmark
///    (`payk_logo_transparent.png`) with a crisp 2.5px brand accent line.
/// 3. Holds cleanly until both the choreography and initial auth check finish,
///    then exits smoothly with a 240ms fade-lift and unmounts.
class PaykLaunchSplashOverlay extends StatefulWidget {
  const PaykLaunchSplashOverlay({
    super.key,
    required this.isReady,
    required this.onCompleted,
    this.introDuration = const Duration(milliseconds: 1180),
    this.exitDuration = const Duration(milliseconds: 240),
  });

  /// True once initial auth/session resolution has completed.
  final bool isReady;

  /// Invoked after the exit transition finishes so the overlay can unmount.
  final VoidCallback onCompleted;

  final Duration introDuration;
  final Duration exitDuration;

  @override
  State<PaykLaunchSplashOverlay> createState() =>
      _PaykLaunchSplashOverlayState();
}

class _PaykLaunchSplashOverlayState extends State<PaykLaunchSplashOverlay>
    with TickerProviderStateMixin {
  static const Curve _easeOut = Cubic(0.23, 1.0, 0.32, 1.0);
  static const String _iconAsset = 'assets/images/app_icon_master.png';
  static const String _wordmarkAsset =
      'assets/images/payk_logo_transparent.png';

  late final AnimationController _introController;
  late final AnimationController _pulseController;
  late final AnimationController _exitController;

  // Stage 1: App icon entrance (0.00 -> 0.36) and clean lift-out (0.40 -> 0.58)
  late final Animation<double> _iconEnterOpacity;
  late final Animation<double> _iconEnterScale;
  late final Animation<double> _iconEnterDy;
  late final Animation<double> _iconExitOpacity;
  late final Animation<double> _iconExitScale;
  late final Animation<double> _iconExitDy;

  // Stage 2: Wordmark reveal (0.46 -> 0.76) + crisp brand accent line (0.54 -> 0.84)
  late final Animation<double> _wordmarkOpacity;
  late final Animation<double> _wordmarkScale;
  late final Animation<double> _wordmarkDy;
  late final Animation<double> _accentScaleX;

  // Stage 3: Calm pulse on the accent bar only if auth is still pending
  late final Animation<double> _pulseOpacity;

  // Stage 4: Clean exit reveal
  late final Animation<double> _exitOpacity;
  late final Animation<double> _exitScale;

  var _started = false;
  var _precached = false;
  var _introDone = false;
  var _exitStarted = false;
  var _completedNotified = false;
  var _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _introController = AnimationController(
      vsync: this,
      duration: widget.introDuration,
    )..addStatusListener(_onIntroStatus);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _exitController = AnimationController(
      vsync: this,
      duration: widget.exitDuration,
    )..addStatusListener(_onExitStatus);

    _iconEnterOpacity = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.0, 0.28, curve: _easeOut),
    );
    _iconEnterScale = Tween<double>(begin: 0.86, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.0, 0.36, curve: _easeOut),
      ),
    );
    _iconEnterDy = Tween<double>(begin: 10.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.0, 0.36, curve: _easeOut),
      ),
    );

    _iconExitOpacity = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.40, 0.58, curve: _easeOut),
      ),
    );
    _iconExitScale = Tween<double>(begin: 1.0, end: 0.92).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.40, 0.58, curve: _easeOut),
      ),
    );
    _iconExitDy = Tween<double>(begin: 0.0, end: -8.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.40, 0.58, curve: _easeOut),
      ),
    );

    _wordmarkOpacity = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.46, 0.72, curve: _easeOut),
    );
    _wordmarkScale = Tween<double>(begin: 0.94, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.46, 0.76, curve: _easeOut),
      ),
    );
    _wordmarkDy = Tween<double>(begin: 8.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.46, 0.76, curve: _easeOut),
      ),
    );
    _accentScaleX = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.54, 0.84, curve: _easeOut),
      ),
    );

    _pulseOpacity = Tween<double>(begin: 1.0, end: 0.35).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _exitOpacity = Tween<double>(
      begin: 1.0,
      end: 0.0,
    ).animate(CurvedAnimation(parent: _exitController, curve: _easeOut));
    _exitScale = Tween<double>(
      begin: 1.0,
      end: 1.03,
    ).animate(CurvedAnimation(parent: _exitController, curve: _easeOut));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
      final iconPx = (84 * dpr).ceil().clamp(1, 512);
      final wordmarkPx = (54 * dpr).ceil().clamp(1, 512);
      unawaited(
        precacheImage(
          ResizeImage(
            const AssetImage(_iconAsset),
            width: iconPx,
            height: iconPx,
          ),
          context,
        ).catchError((_) {}),
      );
      unawaited(
        precacheImage(
          ResizeImage(const AssetImage(_wordmarkAsset), height: wordmarkPx),
          context,
        ).catchError((_) {}),
      );
    }

    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (!_started) {
      _started = true;
      if (_reducedMotion) {
        _introController.value = 1.0;
        _introDone = true;
        if (widget.isReady) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _finishImmediately();
          });
        }
      } else {
        _introController.forward();
      }
    }
  }

  @override
  void didUpdateWidget(covariant PaykLaunchSplashOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isReady && widget.isReady) {
      _maybeStartExit();
    }
  }

  void _onIntroStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _introDone = true;
    if (widget.isReady) {
      _maybeStartExit();
    } else if (!_reducedMotion && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
  }

  void _maybeStartExit() {
    if (!_introDone || !widget.isReady || _exitStarted) return;
    if (_pulseController.isAnimating) {
      _pulseController.stop();
    }
    if (_reducedMotion) {
      _finishImmediately();
      return;
    }
    _exitStarted = true;
    _exitController.forward();
  }

  void _onExitStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _finishImmediately();
    }
  }

  void _finishImmediately() {
    if (_completedNotified || !mounted) return;
    _completedNotified = true;
    widget.onCompleted();
  }

  @override
  void dispose() {
    _introController.dispose();
    _pulseController.dispose();
    _exitController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bgColor = Theme.of(context).scaffoldBackgroundColor;

    return AbsorbPointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: Listenable.merge([
            _introController,
            _pulseController,
            _exitController,
          ]),
          builder: (context, _) {
            final iconOpacity =
                (_iconEnterOpacity.value * _iconExitOpacity.value).clamp(
                  0.0,
                  1.0,
                );
            final iconScale = _iconEnterScale.value * _iconExitScale.value;
            final iconDy = _iconEnterDy.value + _iconExitDy.value;
            final accentOpacity = _pulseController.isAnimating
                ? _pulseOpacity.value
                : _wordmarkOpacity.value;

            return Opacity(
              opacity: _exitOpacity.value,
              child: ColoredBox(
                color: bgColor,
                child: Transform.scale(
                  scale: _exitScale.value,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 40),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (iconOpacity > 0.001)
                            Opacity(
                              opacity: iconOpacity,
                              child: Transform.translate(
                                offset: Offset(0, iconDy),
                                child: Transform.scale(
                                  scale: iconScale,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(22),
                                    child: Image.asset(
                                      _iconAsset,
                                      width: 84,
                                      height: 84,
                                      cacheWidth:
                                          (84 *
                                                  (MediaQuery.maybeDevicePixelRatioOf(
                                                        context,
                                                      ) ??
                                                      2.0))
                                              .ceil()
                                              .clamp(1, 512),
                                      cacheHeight:
                                          (84 *
                                                  (MediaQuery.maybeDevicePixelRatioOf(
                                                        context,
                                                      ) ??
                                                      2.0))
                                              .ceil()
                                              .clamp(1, 512),
                                      fit: BoxFit.cover,
                                      filterQuality: FilterQuality.high,
                                      semanticLabel: 'PAYK Business',
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (_wordmarkOpacity.value > 0.001)
                            Opacity(
                              opacity: _wordmarkOpacity.value,
                              child: Transform.translate(
                                offset: Offset(0, _wordmarkDy.value),
                                child: Transform.scale(
                                  scale: _wordmarkScale.value,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: PaykLogo(
                                          height: 54,
                                          lightAssetPath: _wordmarkAsset,
                                          darkAssetPath: _wordmarkAsset,
                                        ),
                                      ),
                                      const SizedBox(height: 18),
                                      Opacity(
                                        opacity: accentOpacity.clamp(0.0, 1.0),
                                        child: Transform.scale(
                                          scaleX: _accentScaleX.value,
                                          scaleY: 1.0,
                                          child: Container(
                                            width: 56,
                                            height: 2.5,
                                            decoration: BoxDecoration(
                                              color: colors.brand,
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Clean solid-surface bootstrap view for `/splash` route so there is never a
/// visual jump or raw spinner underneath [PaykLaunchSplashOverlay].
class PaykBootstrapView extends StatelessWidget {
  const PaykBootstrapView({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const FittedBox(
                fit: BoxFit.scaleDown,
                child: PaykLogo(
                  height: 54,
                  lightAssetPath: 'assets/images/payk_logo_transparent.png',
                  darkAssetPath: 'assets/images/payk_logo_transparent.png',
                ),
              ),
              const SizedBox(height: 18),
              Container(
                width: 56,
                height: 2.5,
                decoration: BoxDecoration(
                  color: colors.brand,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
