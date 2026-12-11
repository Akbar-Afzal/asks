// ASKS — Forgot PIN screen (opened from Login).
// SMS/OTP service abhi nahi hai, is liye do raaste hain:
//  1. Owner PIN reset: shop name + owner name + registration phone match
//     hon to naya PIN set hota hai. (Staff apna PIN Owner se reset karwayen.)
//  2. Register again: is phone ka sara data mita kar Shop setup dobara.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/session/session.dart';
import '../../../core/widgets/big_button.dart';
import '../services/auth_service.dart';
import 'auth_header.dart';
import 'register_screen.dart';

class ForgotPinScreen extends StatefulWidget {
  const ForgotPinScreen({super.key, this.shopName});

  /// Pre-filled from the Login screen.
  final String? shopName;

  @override
  State<ForgotPinScreen> createState() => _ForgotPinScreenState();
}

class _ForgotPinScreenState extends State<ForgotPinScreen> {
  final _authService = AuthService();
  final _formKey = GlobalKey<FormState>();
  late final _shopNameController =
      TextEditingController(text: widget.shopName ?? '');
  final _ownerNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _pinController = TextEditingController();
  final _confirmPinController = TextEditingController();

  bool? _canRecover; // null = still checking
  bool _isSubmitting = false;
  String? _errorMessage;

  static const _fieldStyle = TextStyle(fontSize: 20);

  @override
  void initState() {
    super.initState();
    _authService.canRecoverPin().then((v) {
      if (mounted) setState(() => _canRecover = v);
    }, onError: (_) {
      if (mounted) setState(() => _canRecover = false);
    });
  }

  @override
  void dispose() {
    _shopNameController.dispose();
    _ownerNameController.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }

  Future<void> _resetPin() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final ok = await _authService.resetOwnerPin(
        shopName: _shopNameController.text,
        ownerName: _ownerNameController.text,
        phone: _phoneController.text,
        newPin: _pinController.text,
      );
      if (!mounted) return;
      if (!ok) {
        setState(() =>
            _errorMessage = 'These details do not match the registered shop');
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('PIN changed. Login with your new PIN.')));
      Navigator.of(context).pop();
    } on LoginLockedException catch (e) {
      if (mounted) setState(() => _errorMessage = e.toString());
    } on PinTakenException catch (e) {
      if (mounted) setState(() => _errorMessage = e.toString());
    } catch (e) {
      if (mounted) setState(() => _errorMessage = 'Could not reset PIN: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _registerAgain() async {
    final confirmController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Register again?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently deletes the shop and ALL its records on '
                'this phone: sales, customers, khata, stock, suppliers, '
                'staff and reports. This cannot be undone.',
                style: TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 14),
              const Text('Type DELETE to confirm:',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              TextField(
                controller: confirmController,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                onChanged: (_) => setDialog(() {}),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: confirmController.text.trim().toUpperCase() == 'DELETE'
                  ? () => Navigator.of(ctx).pop(true)
                  : null,
              child: const Text('Delete & register'),
            ),
          ],
        ),
      ),
    );
    confirmController.dispose();
    if (confirmed != true || !mounted) return;

    setState(() => _isSubmitting = true);
    try {
      await _authService.eraseShop();
      Session.current = null;
      AuthService.resetAttempts();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const RegisterScreen()),
        (_) => false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'Could not delete the data: $e';
      });
    }
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  List<Widget> _resetForm() => [
        const Text(
          'Enter the details given at shop setup. Staff: ask the Owner.',
          style: TextStyle(fontSize: 15),
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _shopNameController,
          style: _fieldStyle,
          decoration: const InputDecoration(
              labelText: 'Shop Name',
              prefixIcon: Icon(Icons.storefront_rounded)),
          textInputAction: TextInputAction.next,
          validator: _required,
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _ownerNameController,
          style: _fieldStyle,
          decoration: const InputDecoration(
              labelText: 'Owner Name', prefixIcon: Icon(Icons.person_rounded)),
          textInputAction: TextInputAction.next,
          validator: _required,
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _phoneController,
          style: _fieldStyle,
          decoration: const InputDecoration(
              labelText: 'Registered Phone',
              prefixIcon: Icon(Icons.phone_rounded)),
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          validator: _required,
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _pinController,
          style: _fieldStyle,
          decoration: const InputDecoration(
              labelText: 'New 4-digit PIN',
              prefixIcon: Icon(Icons.lock_rounded)),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          obscureText: true,
          maxLength: 4,
          validator: (v) =>
              (v == null || v.length != 4) ? 'PIN must be 4 digits' : null,
        ),
        TextFormField(
          controller: _confirmPinController,
          style: _fieldStyle,
          decoration: const InputDecoration(
              labelText: 'Confirm New PIN',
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
          Text(_errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red, fontSize: 16)),
        ],
        const SizedBox(height: 18),
        BigButton(
          label: 'Reset PIN',
          icon: Icons.lock_reset_rounded,
          loading: _isSubmitting,
          onPressed: _resetPin,
        ),
      ];

  List<Widget> _noPhone() => [
        const Text(
          'No phone was saved at setup, so the PIN cannot be reset here. '
          'Staff: ask the Owner. Owner: register again below.',
          style: TextStyle(fontSize: 16),
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 8),
          Text(_errorMessage!,
              style: const TextStyle(color: Colors.red, fontSize: 16)),
        ],
      ];

  @override
  Widget build(BuildContext context) {
    final canRecover = _canRecover;
    return Scaffold(
      body: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Stack(children: [
              const AuthHeader(subtitle: 'Forgot PIN'),
              SafeArea(
                child: IconButton(
                  tooltip: 'Back',
                  icon:
                      const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ]),
            Transform.translate(
              offset: const Offset(0, -22),
              child: FormPanel(children: [
                if (canRecover == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (canRecover)
                  ..._resetForm()
                else
                  ..._noPhone(),
                const SizedBox(height: 20),
                const Divider(),
                const SizedBox(height: 8),
                const Text(
                  'Start over? This deletes all data on this phone.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15),
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    minimumSize: const Size.fromHeight(52),
                  ),
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('Register again',
                      style: TextStyle(fontSize: 18)),
                  onPressed: _isSubmitting ? null : _registerAgain,
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
