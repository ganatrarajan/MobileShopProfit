import '../../../core/utils/app_feedback.dart';
import 'package:flutter/material.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/services/install_referrer_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/custom_button.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../../../core/widgets/confirm_phone_dialog.dart';
import '../data/auth_repository.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _mobileController = TextEditingController();
  final _emailController = TextEditingController();
  final _shopNameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _referralCodeController = TextEditingController();

  final _authRepository = AuthRepository();
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  bool _isValidatingReferral = false;
  bool? _isReferralValid;
  String? _referralValidationMsg;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _prefillReferralFromInstall();
  }

  Future<void> _prefillReferralFromInstall() async {
    final code = await InstallReferrerService().getPendingReferralCode();
    if (!mounted || code == null || code.isEmpty) return;
    if (_referralCodeController.text.trim().isEmpty) {
      setState(() {
        _referralCodeController.text = code;
      });
      await _validateReferralCode();
    }
  }

    void _showErrorAndScrollToTop(String title, String errorMessage) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isLoading = false;
      _errorMessage = errorMessage;
    });

    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }

    if (mounted) {
      AppFeedback.showError(
        context,
        title: title,
        error: errorMessage,
      );
    }
  }

  Future<void> _validateReferralCode() async {
    final code = _referralCodeController.text.trim();
    if (code.isEmpty) {
      setState(() {
        _isReferralValid = null;
        _referralValidationMsg = null;
      });
      return;
    }

    setState(() {
      _isValidatingReferral = true;
      _isReferralValid = null;
      _referralValidationMsg = null;
    });

    try {
      final res = await _authRepository.validateReferralCode(code);
      if (mounted) {
        setState(() {
          _isValidatingReferral = false;
          _isReferralValid = res.success;
          _referralValidationMsg = res.message.isNotEmpty
              ? res.message
              : (res.success ? 'Valid referral code!' : 'Invalid referral code.');
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isValidatingReferral = false;
          _isReferralValid = false;
          _referralValidationMsg = 'Could not verify referral code.';
        });
      }
    }
  }

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    final mobile = _mobileController.text.trim();

    final confirmed = await showConfirmPhoneDialog(
      context: context,
      mobileNumber: mobile,
      title: 'Confirm Mobile Number',
      message: 'An SMS OTP verification code will be sent to complete your registration:',
    );

    if (confirmed != true) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await _authRepository.sendRegisterOtp(
        name: _nameController.text.trim(),
        mobile: mobile,
        email: _emailController.text.trim().isEmpty ? null : _emailController.text.trim(),
        shopName: _shopNameController.text.trim(),
        password: _passwordController.text,
        passwordConfirmation: _confirmPasswordController.text,
        referralCode: _referralCodeController.text.trim().isEmpty ? null : _referralCodeController.text.trim(),
      );

      if (mounted) {
        if (response.success && response.data != null) {
          final rawData = response.data;
          final Map<String, dynamic> data = (rawData is Map && rawData.containsKey('data') && rawData['data'] is Map)
              ? Map<String, dynamic>.from(rawData['data'])
              : (rawData is Map ? Map<String, dynamic>.from(rawData) : {});

          if (data['otp_skipped'] == true) {
            Navigator.pushNamedAndRemoveUntil(context, AppRoutes.dashboard, (route) => false);
            return;
          }

          Navigator.pushNamed(
            context,
            AppRoutes.otpVerification,
            arguments: {
              'verification_id': data['verification_id'],
              'mobile': data['mobile'] ?? mobile,
              'cooldown_seconds': data['cooldown_seconds'] ?? 60,
              'otp_debug': data['otp_debug'],
            },
          );
        } else {
          setState(() {
            _errorMessage = response.message;
          AppFeedback.showError(context, title: 'Registration Failed', error: response.message);
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          AppFeedback.showError(context, title: 'Registration Error', error: e.toString());
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _nameController.dispose();
    _mobileController.dispose();
    _emailController.dispose();
    _shopNameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _referralCodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('New Shop Account'),
        backgroundColor: AppColors.primary,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
                  controller: _scrollController,
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Register Your Shop',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Start tracking sales, job cards, and profit intelligence.',
                  style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 24),
                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.errorLight,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.error.withOpacity(0.5)),
                    ),
                    child: Text(_errorMessage!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
                  ),
                  const SizedBox(height: 20),
                ],
                CustomTextField(
                  label: 'Owner Full Name *',
                  hint: 'e.g. Rajan Kumar',
                  controller: _nameController,
                  prefixIcon: Icons.person_outline_rounded,
                  validator: (val) => (val == null || val.isEmpty) ? 'Enter owner name' : null,
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  label: 'Mobile Number *',
                  hint: 'e.g. 9876543210',
                  controller: _mobileController,
                  keyboardType: TextInputType.phone,
                  prefixIcon: Icons.phone_android_rounded,
                  validator: (val) => (val == null || val.length < 10) ? 'Enter valid 10-digit mobile' : null,
                ),
                const MobileHelperBanner(
                  message: 'An SMS OTP verification code will be sent to this mobile number.',
                ),
                const SizedBox(height: 8),
                CustomTextField(
                  label: 'Shop Name *',
                  hint: 'e.g. City Mobile Care & Sales',
                  controller: _shopNameController,
                  prefixIcon: Icons.storefront_rounded,
                  validator: (val) => (val == null || val.isEmpty) ? 'Enter shop name' : null,
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  label: 'Email Address (Optional)',
                  hint: 'e.g. owner@shop.com',
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  prefixIcon: Icons.email_outlined,
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  label: 'Password *',
                  hint: 'At least 8 characters',
                  controller: _passwordController,
                  isPassword: true,
                  prefixIcon: Icons.lock_outline_rounded,
                  validator: (val) => (val == null || val.length < 8) ? 'Minimum 8 characters required' : null,
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  label: 'Confirm Password *',
                  hint: 'Re-enter password',
                  controller: _confirmPasswordController,
                  isPassword: true,
                  prefixIcon: Icons.lock_clock_outlined,
                  validator: (val) {
                    if (val == null || val.isEmpty) return 'Confirm password';
                    if (val != _passwordController.text) return 'Passwords do not match';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  label: 'Referral Code (Optional)',
                  hint: 'e.g. RAJA4X9B',
                  controller: _referralCodeController,
                  prefixIcon: Icons.card_giftcard_rounded,
                  onChanged: (_) {
                    if (_isReferralValid != null || _referralValidationMsg != null) {
                      setState(() {
                        _isReferralValid = null;
                        _referralValidationMsg = null;
                      });
                    }
                  },
                  suffixIcon: TextButton(
                    onPressed: _isValidatingReferral ? null : _validateReferralCode,
                    child: _isValidatingReferral
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text(
                            'Apply',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
                if (_referralValidationMsg != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        _isReferralValid == true ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                        size: 16,
                        color: _isReferralValid == true ? AppColors.success : AppColors.error,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _referralValidationMsg!,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _isReferralValid == true ? AppColors.success : AppColors.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 28),
                CustomButton(
                  text: 'Create Shop & Register Owner',
                  isLoading: _isLoading,
                  onPressed: _handleRegister,
                  icon: Icons.check_circle_outline_rounded,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
