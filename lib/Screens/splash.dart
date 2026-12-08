import 'dart:async';
import 'package:flutter/material.dart';
import '../services/alarm_service.dart';
import '../services/pref_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';
import 'home.dart';
import 'login.dart';

class SplashScreen extends StatefulWidget {
  final Duration delay;
  const SplashScreen({super.key, this.delay = Duration.zero});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _minVisibleDuration = Duration(milliseconds: 800);
  static const Duration _hardCapDuration = Duration(seconds: 3);
  static const Duration _transitionDuration = Duration(milliseconds: 300);

  Timer? _timer;
  Timer? _hardCapTimer;
  bool _hasNavigated = false;
  Future<bool>? _sessionCheckFuture;

  late final AnimationController _animController;
  late final Animation<double> _easeOutAnim;

  final GlobalKey _stackKey = GlobalKey();
  final GlobalKey _iconSlotKey = GlobalKey();
  double? _targetTop;
  double? _targetLeft;
  Size? _lastMeasuredSize;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: _transitionDuration,
    );
    _easeOutAnim = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOut,
    );
    _animController.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureTargetIconPosition();
    });

    _checkSession();
  }

  void _measureTargetIconPosition() {
    if (!mounted) return;
    final stackRender = _stackKey.currentContext?.findRenderObject();
    final slotRender = _iconSlotKey.currentContext?.findRenderObject();
    if (stackRender is RenderBox &&
        slotRender is RenderBox &&
        stackRender.hasSize &&
        slotRender.hasSize) {
      final offset = slotRender.localToGlobal(Offset.zero, ancestor: stackRender);
      final currentStackSize = stackRender.size;
      if (_targetTop != offset.dy ||
          _targetLeft != offset.dx ||
          _lastMeasuredSize != currentStackSize) {
        setState(() {
          _targetTop = offset.dy;
          _targetLeft = offset.dx;
          _lastMeasuredSize = currentStackSize;
        });
      }
    }
  }

  void _checkSession() {
    // Initiate local-only session check concurrently during minimum visible splash time
    _sessionCheckFuture = _safeCheckSession();

    final effectiveMinWait =
        widget.delay > _minVisibleDuration ? widget.delay : _minVisibleDuration;
    final effectiveHardCap =
        widget.delay > _hardCapDuration ? widget.delay : _hardCapDuration;

    bool minTimeElapsed = false;
    bool checkDone = false;
    bool? resolvedSession;

    void tryNavigate() {
      if (minTimeElapsed && checkDone && !_hasNavigated && mounted) {
        _navigate(preResolvedSession: resolvedSession);
      }
    }

    _timer = Timer(effectiveMinWait, () {
      minTimeElapsed = true;
      tryNavigate();
    });

    _hardCapTimer = Timer(effectiveHardCap, () async {
      if (!_hasNavigated && mounted) {
        checkDone = true;
        await _navigate(preResolvedSession: resolvedSession ?? false);
      }
    });

    _sessionCheckFuture!.then((isValid) {
      resolvedSession = isValid;
      checkDone = true;
      tryNavigate();
    }).catchError((_) {
      resolvedSession = false;
      checkDone = true;
      tryNavigate();
    });
  }

  Future<bool> _safeCheckSession() async {
    try {
      final loggedIn = await PrefService.isLoggedIn();
      final userId = await PrefService.getUserId();
      return loggedIn && userId != null && userId.trim().isNotEmpty;
    } catch (e) {
      debugPrint('DEBUG: [Splash] Error reading session from PrefService: $e');
      return false;
    }
  }

  Future<void> _navigate({bool? preResolvedSession}) async {
    if (!mounted || _hasNavigated) return;

    if (AlarmService.isRingScreenShowing || (ModalRoute.of(context)?.isCurrent != true)) {
      debugPrint('[Splash] Ring screen is showing or splash is not current; skipping navigation');
      _hasNavigated = true;
      _timer?.cancel();
      _hardCapTimer?.cancel();
      return;
    }

    bool hasValidSession = preResolvedSession ?? false;
    if (preResolvedSession == null) {
      try {
        if (_sessionCheckFuture != null) {
          hasValidSession = await _sessionCheckFuture!;
        } else {
          hasValidSession = await _safeCheckSession();
        }
      } catch (e) {
        debugPrint('DEBUG: [Splash] Error resolving session check: $e');
        hasValidSession = false;
      }
    }

    if (!mounted || _hasNavigated) return;
    _hasNavigated = true;
    _timer?.cancel();
    _hardCapTimer?.cancel();

    try {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) =>
              hasValidSession ? const HomeScreen() : const LoginScreen(),
        ),
      );
    } catch (e) {
      debugPrint('DEBUG: [Splash] Navigation error: $e');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _hardCapTimer?.cancel();
    _animController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) && !_animController.isCompleted) {
      _animController.value = 1.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final colors = context.colors;
    final isDark = context.isDarkMode;
    if (_lastMeasuredSize != null && _lastMeasuredSize != size) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _measureTargetIconPosition();
      });
    }

    return Scaffold(
      backgroundColor: colors.background,
      body: Stack(
        key: _stackKey,
        children: [
          // Bottom subtle tinted wave background
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: size.height * 0.45,
            child: FadeTransition(
              opacity: _easeOutAnim,
              child: ClipPath(
                clipper: WaveClipper(),
                child: Container(
                  color: isDark ? colors.surface : colors.primarySoft,
                ),
              ),
            ),
          ),
          // Main content (final layout with invisible slot for the animated icon)
          SafeArea(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Spacer(flex: 3),

                  // Final layout slot for the 140x140 icon container
                  SizedBox(
                    key: _iconSlotKey,
                    width: 140,
                    height: 140,
                  ),
                  const SizedBox(height: 36),

                  // App Name
                  FadeTransition(
                    opacity: _easeOutAnim,
                    child: Text(
                      'Smart Reminder',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Subtitle
                  FadeTransition(
                    opacity: _easeOutAnim,
                    child: Text(
                      'Never miss what matters',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        color: colors.textSecondary,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),

                  const Spacer(flex: 4),

                  // Progress Indicator & Caption
                  FadeTransition(
                    opacity: _easeOutAnim,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 36,
                          height: 36,
                          child: CircularProgressIndicator(
                            strokeWidth: 3.5,
                            strokeCap: StrokeCap.round,
                            backgroundColor: colors.primarySoft,
                            valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Getting your reminders ready',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          // Icon transitioning from exact screen center to its final layout position over 300ms (ease-out)
          AnimatedBuilder(
            animation: _easeOutAnim,
            builder: (context, child) {
              final double startTop = (size.height - 140) / 2;
              final double startLeft = (size.width - 140) / 2;
              final double endTop = _targetTop ?? startTop;
              final double endLeft = _targetLeft ?? startLeft;
              final double t = _easeOutAnim.value;
              return Positioned(
                top: startTop + (endTop - startTop) * t,
                left: startLeft + (endLeft - startLeft) * t,
                width: 140,
                height: 140,
                child: child!,
              );
            },
            child: const AppLogo(size: 140, showShadow: true),
          ),
        ],
      ),
    );
  }
}

// Wave clipper matching the screenshot design
class WaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    Path path = Path();
    // Start on the left edge
    path.moveTo(0, size.height * 0.32);

    // Smooth cubic curve dipping slightly left and rising up to the right
    path.cubicTo(
      size.width * 0.28,
      size.height * 0.42,
      size.width * 0.60,
      size.height * 0.18,
      size.width,
      size.height * 0.04,
    );

    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}
