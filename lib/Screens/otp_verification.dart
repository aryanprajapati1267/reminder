import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/pref_service.dart';
import '../theme/app_theme.dart';
import 'home.dart';
import 'login.dart';

class OtpVerificationScreen extends StatefulWidget {
  final String email;
  final String purpose; // 'signup', 'login', or 'reset'
  final Map<String, dynamic>? signupData; // for signup: { name, email, password }
  final Map<String, dynamic>? userData; // for login: { id, name, email }

  const OtpVerificationScreen({
    super.key,
    required this.email,
    required this.purpose,
    this.signupData,
    this.userData,
  });

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _otpFocusNode = FocusNode();

  bool _isLoading = false;
  bool _isResending = false;
  String? _errorMessage;
  int _resendCountdown = 30;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startResendTimer();
    _otpFocusNode.addListener(_onFocusChange);
    _otpController.addListener(_onOtpChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusOtp();
      }
    });
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  void _onOtpChange() {
    if (mounted) setState(() {});
  }

  void _focusOtp() {
    FocusScope.of(context).requestFocus(_otpFocusNode);
    SystemChannels.textInput.invokeMethod('TextInput.show');
  }

  @override
  void dispose() {
    _otpFocusNode.removeListener(_onFocusChange);
    _otpController.removeListener(_onOtpChange);
    _otpController.dispose();
    _otpFocusNode.dispose();
    _timer?.cancel();
    super.dispose();
  }

  void _startResendTimer() {
    setState(() {
      _resendCountdown = 30;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_resendCountdown > 0) {
        setState(() {
          _resendCountdown--;
        });
      } else {
        timer.cancel();
      }
    });
  }

  String get _pageTitle {
    switch (widget.purpose.toLowerCase()) {
      case 'login':
        return 'Verify Login';
      case 'reset':
        return 'Verify Reset Code';
      case 'signup':
      default:
        return 'Verify Your Email';
    }
  }

  Future<void> _handleVerifyOtp() async {
    if (_isLoading) return;

    final enteredOtp = _otpController.text.trim();
    if (enteredOtp.length != 6) {
      setState(() {
        _errorMessage = 'Please enter all 6 digits of the OTP';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await PrefService.verifyOtpApi(
        email: widget.email,
        otp: enteredOtp,
        purpose: widget.purpose,
      );

      if (!mounted) return;

      if (result['success'] == true) {
        if (widget.purpose.toLowerCase() == 'signup') {
          // Complete account creation
          final signupData = widget.signupData ?? {};
          final name = (signupData['name'] ?? '').toString();
          final email = (signupData['email'] ?? widget.email).toString();
          final password = (signupData['password'] ?? '').toString();

          final regResult = await PrefService.registerUser(
            name: name,
            email: email,
            password: password,
          );

          if (!mounted) return;

          setState(() {
            _isLoading = false;
          });

          if (regResult) {
            _showSnackBar('Account created successfully! Please login.', isError: false);
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (context) => const LoginScreen()),
              (route) => false,
            );
          } else {
            setState(() {
              _errorMessage = 'Account creation failed. Please try again.';
            });
          }
        } else if (widget.purpose.toLowerCase() == 'login') {
          // Complete login and session save
          final userMap = widget.userData ?? {};
          final userName = userMap['name'] as String?;
          final userEmail = userMap['email'] as String? ?? widget.email;
          final userId = userMap['id']?.toString();
          final token = userMap['token']?.toString();

          await PrefService.saveUserSession(
            email: userEmail,
            name: userName,
            userId: userId,
            token: token,
          );

          if (!mounted) return;

          setState(() {
            _isLoading = false;
          });

          _showSnackBar('Login successful!', isError: false);
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const HomeScreen()),
            (route) => false,
          );
        } else {
          // Reset password flow or callback
          setState(() {
            _isLoading = false;
          });
          Navigator.pop(context, {
            'verified': true,
            'otp': enteredOtp,
            'resetToken': result['resetToken']?.toString(),
          });
        }
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage = result['message'] as String? ?? 'Invalid or expired OTP';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Invalid or expired OTP';
      });
    }
  }

  Future<void> _handleResendOtp() async {
    if (_isResending || _resendCountdown > 0) return;

    setState(() {
      _isResending = true;
      _errorMessage = null;
    });

    try {
      Map<String, dynamic> result;
      if (widget.purpose.toLowerCase() == 'signup') {
        result = await PrefService.sendSignupOtpApi(widget.email);
      } else if (widget.purpose.toLowerCase() == 'login') {
        result = await PrefService.sendLoginOtpApi(widget.email);
      } else {
        result = await PrefService.sendResetOtpApi(widget.email);
      }

      if (!mounted) return;

      setState(() {
        _isResending = false;
      });

      if (result['success'] == true) {
        _otpController.clear();
        _startResendTimer();
        _showSnackBar('A new verification code has been sent to your email.', isError: false);
      } else {
        final msg = result['message'] as String? ?? 'Failed to resend code';
        setState(() {
          _errorMessage = msg;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isResending = false;
        _errorMessage = 'Failed to resend verification code';
      });
    }
  }

  void _showSnackBar(String message, {bool isError = true}) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? context.colors.danger : context.colors.success,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDarkMode;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Back Button
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.surfaceAlt,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.border),
                  ),
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 20,
                    color: colors.textPrimary,
                  ),
                ),
                onPressed: () {
                  if (Navigator.canPop(context)) {
                    Navigator.pop(context);
                  }
                },
              ),
              const SizedBox(height: 28),

              // Title
              Text(
                _pageTitle,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),

              // Subtitle
              Text(
                'Enter the 6-digit OTP sent to your email',
                style: TextStyle(
                  fontSize: 15,
                  color: colors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),

              // Highlighted Email Box
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark ? colors.surfaceAlt : colors.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.mark_email_read_outlined,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.email,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.primary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // 6-digit OTP input boxes (interactive overlay Stack)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _focusOtp,
                child: SizedBox(
                  height: 56,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Visual 6-digit boxes
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(6, (index) {
                          final text = _otpController.text;
                          final char = index < text.length ? text[index] : '';
                          final isFocused = (index == text.length || (index == 5 && text.length == 6)) &&
                              _otpFocusNode.hasFocus;
                          final isFilled = char.isNotEmpty;

                          return Container(
                            width: 46,
                            height: 54,
                            decoration: BoxDecoration(
                              color: colors.surfaceAlt,
                              borderRadius: BorderRadius.circular(AppRadii.md),
                              border: Border.all(
                                color: isFocused
                                    ? colors.primary
                                    : (isFilled ? colors.primary.withValues(alpha: 0.5) : colors.border),
                                width: isFocused ? 2 : 1.5,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                char,
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                          );
                        }),
                      ),

                      // Full-size interactive transparent TextField overlaid directly on top
                      Positioned.fill(
                        child: TextField(
                          controller: _otpController,
                          focusNode: _otpFocusNode,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          autofocus: true,
                          showCursor: false,
                          enableInteractiveSelection: false,
                          cursorWidth: 0,
                          cursorColor: Colors.transparent,
                          style: const TextStyle(
                            color: Colors.transparent,
                            fontSize: 1,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          decoration: const InputDecoration(
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            fillColor: Colors.transparent,
                            filled: true,
                            counterText: '',
                          ),
                          onTap: () {
                            _focusOtp();
                            _otpController.selection = TextSelection.collapsed(
                              offset: _otpController.text.length,
                            );
                          },
                          onChanged: (val) {
                            if (_errorMessage != null) {
                              setState(() {
                                _errorMessage = null;
                              });
                            }
                            if (val.length == 6) {
                              _handleVerifyOtp();
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Error display
              if (_errorMessage != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: colors.dangerSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        color: colors.danger,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            color: colors.danger,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 28),

              // Verify OTP Button
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _handleVerifyOtp,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: colors.onPrimary,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.lg),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Text(
                          'Verify OTP',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 24),

              // Resend OTP Section
              Center(
                child: _isResending
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                        ),
                      )
                    : TextButton(
                        onPressed: _resendCountdown > 0 ? null : _handleResendOtp,
                        child: Text(
                          _resendCountdown > 0
                              ? "Didn't receive code? Resend in ${_resendCountdown}s"
                              : "Didn't receive code? Resend OTP",
                          style: TextStyle(
                            color: _resendCountdown > 0 ? colors.textHint : colors.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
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
