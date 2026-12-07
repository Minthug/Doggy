import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/providers/auth_provider.dart';
import '../../domain/providers/legal_provider.dart';
import '../../data/models/legal_documents.dart';
import '../widgets/legal_consent_section.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nicknameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordConfirmController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();

  DateTime? _birthDate;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  LegalConsent? _consent;
  bool _isLoading = false;

  @override
  void dispose() {
    _nicknameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _passwordConfirmController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(1995, 1, 1),
      firstDate: DateTime(1930),
      lastDate: DateTime.now(),
      helpText: '생년월일 선택',
    );
    if (picked != null) setState(() => _birthDate = picked);
  }

  String? _formatDate(DateTime? date) {
    if (date == null) return null;
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Future<void> _signUp() async {
    final isValid = _formKey.currentState!.validate();
    if (!isValid) return;
    final consent = _consent;
    if (consent == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('필수 약관 내용을 확인하고 동의해주세요'),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      await ref
          .read(authActionProvider)
          .signUp(
            _emailController.text.trim(),
            _passwordController.text,
            _nicknameController.text.trim(),
            consent: consent,
            phone: _phoneController.text.trim(),
            address: _addressController.text.trim(),
            birthDate: _formatDate(_birthDate),
          );
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(context, '/home', (_) => false);
      }
    } catch (e) {
      debugPrint('[SignUp Error] $e');
      if (mounted) {
        String msg = '회원가입에 실패했습니다. 다시 시도해주세요';
        final body = e.toString();
        if (e is DioException &&
            e.response?.data is Map &&
            e.response?.data['message']?.toString().contains('최신 이용약관') ==
                true) {
          ref.invalidate(legalDocumentsProvider);
          msg = '약관이 변경됐어요. 내용을 다시 확인하고 동의해주세요';
        } else if (body.contains('이미 사용 중인 이메일')) {
          msg = '이미 사용 중인 이메일입니다';
        } else if (body.contains('400')) {
          msg = '입력값을 확인해주세요';
        } else if (body.contains('SocketException') ||
            body.contains('Connection')) {
          msg = '서버에 연결할 수 없습니다. 네트워크를 확인해주세요';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(seconds: 4)),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          '회원가입',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            // 섹션: 기본 정보
            _sectionTitle('기본 정보'),
            const SizedBox(height: 12),

            // 닉네임
            TextFormField(
              controller: _nicknameController,
              decoration: _inputDeco('닉네임', Icons.person_outline),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return '닉네임을 입력해주세요';
                if (v.trim().length > 20) return '닉네임은 20자 이하로 입력해주세요';
                return null;
              },
            ),
            const SizedBox(height: 14),

            // 이메일
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: _inputDeco('이메일', Icons.email_outlined),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return '이메일을 입력해주세요';
                final emailRegex = RegExp(r'^[\w.-]+@[\w.-]+\.\w{2,}$');
                if (!emailRegex.hasMatch(v.trim())) return '올바른 이메일 형식이 아닙니다';
                return null;
              },
            ),
            const SizedBox(height: 14),

            // 비밀번호
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              decoration: _inputDeco('비밀번호 (8자 이상)', Icons.lock_outline)
                  .copyWith(
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
              validator: (v) {
                if (v == null || v.isEmpty) return '비밀번호를 입력해주세요';
                if (v.length < 8) return '비밀번호는 8자 이상이어야 합니다';
                return null;
              },
            ),
            const SizedBox(height: 14),

            // 비밀번호 확인
            TextFormField(
              controller: _passwordConfirmController,
              obscureText: _obscureConfirm,
              decoration: _inputDeco('비밀번호 확인', Icons.lock_outline).copyWith(
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureConfirm
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                ),
              ),
              validator: (v) {
                if (v == null || v.isEmpty) return '비밀번호 확인을 입력해주세요';
                if (v != _passwordController.text) return '비밀번호가 일치하지 않습니다';
                return null;
              },
            ),

            const SizedBox(height: 24),
            _sectionTitle('추가 정보'),
            const SizedBox(height: 12),
            const Text(
              '전화번호와 생년월일은 선택 항목이에요. 아래 선택 동의에 체크하지 않으면 저장하지 않아요.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),

            // 전화번호
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: _inputDeco(
                '전화번호 (선택)',
                Icons.phone_outlined,
              ),
              validator: (v) {
                if (_consent?.additionalInfoAccepted != true ||
                    v == null ||
                    v.trim().isEmpty) {
                  return null;
                }
                final phoneRegex = RegExp(r'^01[0-9]{8,9}$');
                if (!phoneRegex.hasMatch(v.trim())) {
                  return '올바른 전화번호 형식이 아닙니다 (숫자만 입력)';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),

            // 지역
            TextFormField(
              controller: _addressController,
              maxLength: 100,
              decoration: _inputDeco(
                '집주소 (도로명 또는 지번)',
                Icons.location_on_outlined,
              ),
              validator: (value) =>
                  value == null || value.trim().isEmpty ? '집주소를 입력해주세요' : null,
            ),
            const SizedBox(height: 14),

            // 생년월일
            GestureDetector(
              onTap: _pickBirthDate,
              child: AbsorbPointer(
                child: TextFormField(
                  decoration: _inputDeco(
                    _birthDate != null
                        ? '${_birthDate!.year}년 ${_birthDate!.month}월 ${_birthDate!.day}일'
                        : '생년월일 (선택)',
                    Icons.cake_outlined,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),

            AbsorbPointer(
              absorbing: _isLoading,
              child: LegalConsentSection(
                includeOptional: true,
                onChanged: (value) => setState(() => _consent = value),
              ),
            ),

            const SizedBox(height: 28),

            // 가입하기 버튼
            SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _signUp,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4CAF50),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text(
                        '가입하기',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        color: Color(0xFF4CAF50),
      ),
    );
  }

  InputDecoration _inputDeco(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFDDDDDD)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF4CAF50), width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );
  }
}
