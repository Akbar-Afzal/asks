// ASKS — Shop setup screen (Step 3)
// Paper Screen 1: shop name, PIN and language on ONE screen.
// Data sirf local SQLite mein save hota hai (backend se connection nahi).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/big_button.dart';
import '../services/auth_service.dart';
import 'auth_header.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _authService = AuthService();
  final _formKey = GlobalKey<FormState>();

  final _shopNameController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _pinController = TextEditingController();
  final _confirmPinController = TextEditingController();

  String _language = 'en'; // 'en' | 'ur' | 'roman_ur'
  bool _isSubmitting = false;
  String? _errorMessage;

  static const _fieldStyle = TextStyle(fontSize: 20);

  @override
  void dispose() {
    _shopNameController.dispose();
    _ownerNameController.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final phone = _phoneController.text.trim();
      await _authService.registerShop(
        shopName: _shopNameController.text.trim(),
        ownerName: _ownerNameController.text.trim(),
        phone: phone.isEmpty ? null : phone,
        language: _language,
        pin: _pinController.text,
      );

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    } on StateError {
      if (!mounted) return;
      setState(
          () => _errorMessage = 'A shop is already registered on this phone');
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // Bada button: chuni hui zaban solid, baaki outline.
  Widget _languageChoice(String code, String label) {
    final selected = _language == code;
    final textStyle = TextStyle(
      fontSize: 18,
      fontWeight: selected ? FontWeight.bold : FontWeight.normal,
    );
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(label, style: textStyle),
    );
    void choose() => setState(() => _language = code);

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: SizedBox(
          height: 56,
          child: selected
              ? ElevatedButton(onPressed: choose, child: text)
              : OutlinedButton(onPressed: choose, child: text),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const AuthHeader(subtitle: 'Set up your shop'),
            Transform.translate(
              offset: const Offset(0, -22),
              child: FormPanel(children: [
                TextFormField(
                  controller: _shopNameController,
                  style: _fieldStyle,
                  decoration: const InputDecoration(
                      labelText: 'Shop Name',
                      prefixIcon: Icon(Icons.storefront_rounded)),
                  textInputAction: TextInputAction.next,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _ownerNameController,
                  style: _fieldStyle,
                  decoration: const InputDecoration(
                      labelText: 'Owner Name',
                      prefixIcon: Icon(Icons.person_rounded)),
                  textInputAction: TextInputAction.next,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _phoneController,
                  style: _fieldStyle,
                  decoration: const InputDecoration(
                      labelText: 'Phone',
                      prefixIcon: Icon(Icons.phone_rounded)),
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 20),
                const Row(children: [
                  Icon(Icons.translate_rounded, color: AppColors.seed),
                  SizedBox(width: 8),
                  Text('Language',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ]),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _languageChoice('en', 'English'),
                    _languageChoice('ur', 'اردو'),
                    _languageChoice('roman_ur', 'Roman Urdu'),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _pinController,
                  style: _fieldStyle,
                  decoration: const InputDecoration(
                      labelText: 'Set 4-digit PIN',
                      prefixIcon: Icon(Icons.lock_rounded)),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  obscureText: true,
                  maxLength: 4,
                  validator: (v) => (v == null || v.length != 4)
                      ? 'PIN must be 4 digits'
                      : null,
                ),
                TextFormField(
                  controller: _confirmPinController,
                  style: _fieldStyle,
                  decoration: const InputDecoration(
                      labelText: 'Confirm PIN',
                      prefixIcon: Icon(Icons.lock_outline_rounded)),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  obscureText: true,
                  maxLength: 4,
                  validator: (v) =>
                      v != _pinController.text ? 'PINs do not match' : null,
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _errorMessage!,
                    style: const TextStyle(color: Colors.red, fontSize: 16),
                  ),
                ],
                const SizedBox(height: 24),
                BigButton(
                  label: 'Register',
                  icon: Icons.check_circle_rounded,
                  loading: _isSubmitting,
                  onPressed: _submit,
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
