// ASKS — Login screen (Step 3; Session + lockout since Step 12;
// brand header + form panel since the UI pass)
// Paper Screen 1: Shop Name + PIN + LOGIN. Dono sahi hon to Dashboard khulta hai.
// "Forgot PIN?" ForgotPinScreen kholta hai: Owner PIN reset (shop name +
// owner name + registered phone) ya "Register again". Paper ki OTP recovery
// (FR1) ke liye SMS service chahiye, jo abhi nahi hai.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/session/session.dart';
import '../../../core/widgets/big_button.dart';
import '../../dashboard/screens/dashboard_screen.dart';
import '../services/auth_service.dart';
import 'auth_header.dart';
import 'forgot_pin_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _authService = AuthService();
  final _shopNameController = TextEditingController();
  final _pinController = TextEditingController();
  String? _errorMessage;
  bool _isSubmitting = false;

  static const _fieldStyle = TextStyle(fontSize: 20);

  @override
  void dispose() {
    _shopNameController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_shopNameController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Enter the shop name');
      return;
    }
    if (_pinController.text.length != 4) {
      setState(() => _errorMessage = 'PIN must be 4 digits');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final user = await _authService.login(
        shopName: _shopNameController.text,
        pin: _pinController.text,
      );
      if (!mounted) return;

      if (user == null) {
        setState(() => _errorMessage = 'Incorrect shop name or PIN');
        return;
      }

      Session.current = user;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => DashboardScreen(user: user)),
      );
    } on LoginLockedException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.toString());
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Could not log in: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthHeader(subtitle: 'Login with your PIN'),
            Transform.translate(
              offset: const Offset(0, -22),
              child: FormPanel(
                children: [
                  TextField(
                    controller: _shopNameController,
                    style: _fieldStyle,
                    decoration: const InputDecoration(
                      labelText: 'Shop Name',
                      prefixIcon: Icon(Icons.storefront_rounded),
                    ),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _pinController,
                    style: const TextStyle(fontSize: 28, letterSpacing: 12),
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(
                      labelText: 'PIN',
                      prefixIcon: Icon(Icons.lock_rounded),
                      counterText: '',
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    obscureText: true,
                    maxLength: 4,
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.red, fontSize: 16),
                    ),
                  ],
                  const SizedBox(height: 18),
                  BigButton(
                    label: 'Login',
                    icon: Icons.login_rounded,
                    loading: _isSubmitting,
                    onPressed: _submit,
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => ForgotPinScreen(
                                  shopName: _shopNameController.text.trim()),
                            )),
                    child: const Text('Forgot PIN?',
                        style: TextStyle(fontSize: 16)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
