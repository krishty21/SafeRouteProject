import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/custom_button.dart';
import '../../core/widgets/custom_text_field.dart';
import '../../core/widgets/loading_overlay.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String? _verificationId;
  bool _isLoading = false;
  bool _codeSent = false;
  String? _errorMessage;

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _sendOTP() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final phone = '+91${_phoneController.text}';
    debugPrint('Attempting phone verification for $phone');

    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phone,
        verificationCompleted: (PhoneAuthCredential credential) async {
          await _auth.signInWithCredential(credential);
          if (mounted) {
            context.go('/auth-loading');
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          debugPrint('Phone verification failed (${e.code}): ${e.message}');
          if (mounted) {
            setState(() {
              // Show more specific error message
              if (e.code == 'invalid-phone-number') {
                _errorMessage =
                    'Invalid phone number format. Please check and try again.';
              } else {
                _errorMessage = e.message ?? 'Verification failed';
              }
              _isLoading = false;
            });
          }
        },
        codeSent: (String verificationId, int? resendToken) {
          setState(() {
            _verificationId = verificationId;
            _codeSent = true;
            _isLoading = false;
          });
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          setState(() {
            _verificationId = verificationId;
            _codeSent = true;
            _isLoading = false;
          });
        },
        timeout: const Duration(seconds: 30),
      );
    } catch (e) {
      debugPrint('Unexpected error during OTP send: $e');
      if (mounted) {
        setState(() {
          _errorMessage = 'Error: ${e.toString()}';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _verifyOTP() async {
    if (_otpController.text.length != 6) {
      setState(() {
        _errorMessage = 'Please enter a valid 6-digit OTP';
      });
      return;
    }
    if (_verificationId == null) {
      setState(() {
        _errorMessage = 'OTP session expired. Please resend OTP.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    debugPrint('Verifying OTP');

    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: _otpController.text,
      );

      await _auth.signInWithCredential(credential);

      // Clear loading state before navigation
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }

      // Navigate to profile setup
      if (mounted) {
        context.go('/auth-loading');
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('OTP verification failed (${e.code}): ${e.message}');
      if (mounted) {
        setState(() {
          _errorMessage = e.message ?? 'Invalid OTP';
          _isLoading = false;
        });
      }
    } catch (e) {
      // Handle any other errors
      debugPrint('Unexpected OTP verification error: $e');
      if (mounted) {
        setState(() {
          _errorMessage = 'An error occurred. Please try again.';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LoadingOverlay(
        isLoading: _isLoading,
        message: _codeSent ? 'Verifying OTP...' : 'Sending OTP...',
        child: Container(
          decoration: const BoxDecoration(
            gradient: AppColors.backgroundGradient,
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Card(
                  elevation: 8,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Logo/Icon
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              gradient: AppColors.primaryGradient,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.shield,
                              size: 48,
                              color: Colors.white,
                            ),
                          ),

                          const SizedBox(height: 24),

                          // Title
                          Text(
                            'Welcome to SafeRoute',
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                            textAlign: TextAlign.center,
                          ),

                          const SizedBox(height: 8),

                          Text(
                            _codeSent
                                ? 'Enter the OTP sent to your phone'
                                : 'Your safety companion',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: AppColors.textSecondary),
                            textAlign: TextAlign.center,
                          ),

                          const SizedBox(height: 32),

                          // Phone Number Input
                          if (!_codeSent) ...[
                            CustomTextField(
                              label: 'Phone Number',
                              hint: 'Enter your 10-digit phone number',
                              controller: _phoneController,
                              keyboardType: TextInputType.phone,
                              maxLength: 10,
                              prefixIcon: const Padding(
                                padding: EdgeInsets.all(12),
                                child: Text(
                                  '+91',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Please enter your phone number';
                                }
                                if (value.length != 10) {
                                  return 'Phone number must be 10 digits';
                                }
                                if (!RegExp(r'^[0-9]+$').hasMatch(value)) {
                                  return 'Only numbers are allowed';
                                }
                                return null;
                              },
                            ),
                          ],

                          // OTP Input
                          if (_codeSent) ...[
                            CustomTextField(
                              label: 'OTP',
                              hint: 'Enter 6-digit OTP',
                              controller: _otpController,
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              prefixIcon: const Icon(Icons.lock_outline),
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Please enter OTP';
                                }
                                if (value.length != 6) {
                                  return 'OTP must be 6 digits';
                                }
                                return null;
                              },
                            ),
                          ],

                          // Error Message
                          if (_errorMessage != null) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.error.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.error),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.error_outline,
                                    color: AppColors.error,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _errorMessage!,
                                      style: const TextStyle(
                                        color: AppColors.error,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          const SizedBox(height: 24),

                          // Submit Button
                          CustomButton(
                            label: _codeSent ? 'Verify OTP' : 'Send OTP',
                            onPressed: _codeSent ? _verifyOTP : _sendOTP,
                            icon: _codeSent
                                ? Icons.check_circle_outline
                                : Icons.send,
                            isLoading: _isLoading,
                          ),

                          // Resend OTP
                          if (_codeSent) ...[
                            const SizedBox(height: 16),
                            CustomButton(
                              label: 'Resend OTP',
                              variant: ButtonVariant.text,
                              onPressed: () {
                                setState(() {
                                  _codeSent = false;
                                  _otpController.clear();
                                  _errorMessage = null;
                                });
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
