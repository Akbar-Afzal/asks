// ASKS — AI Verification screen (paper Step 8, Requirement 4, Screen 4)
// "I understood: ... Is this correct?  [CONFIRM] [EDIT] [REJECT]"
// The screen shows and speaks what the AI understood. NOTHING is saved
// until CONFIRM (paper section 7.1). The shopkeeper taps a button or says
// "Haan" (Confirm), "Nahi" (Reject) or "Badlo" (Edit).
//   CONFIRM -> saved as it is, back to the Dashboard.
//   EDIT    -> the filled-in form opens; saving there also ends here.
//   REJECT  -> nothing saved, back to Speak / Photo.
// CONFIRM is off while something is missing (price, method, customer);
// the screen says what, and EDIT fills it in.
// Step 9: Udhaar is checked against the credit limit before asking; the
// warning is shown and spoken. Above the limit CONFIRM is off and OVERRIDE
// (Owner / Shopkeeper PIN) saves it, recorded in the Audit Log.
// Step 12: CONFIRM / EDIT only for a person allowed that kind of entry
// (sale = Sales, payment / expense = Payments).

import 'package:flutter/material.dart';

import '../../../core/session/session.dart';
import '../../auth/models/permissions.dart';
import '../../customers/models/credit_check.dart';
import '../../customers/screens/credit_widgets.dart';
import '../../expenses/screens/add_expense_screen.dart';
import '../../expenses/services/expense_service.dart';
import '../../payments/screens/record_payment_screen.dart';
import '../../payments/services/payment_service.dart';
import '../../transactions/screens/new_sale_screen.dart';
import '../models/parsed_entry.dart';
import '../nlu/verify_answer.dart';
import '../services/ai_save_service.dart';
import '../services/speech_service.dart';
import '../services/voice_reply_service.dart';
import 'understood_card.dart';

enum VerifyResult { saved, rejected }

class AiVerificationScreen extends StatefulWidget {
  final String shopId;
  final String userId;
  final ParsedEntry entry;
  final String language; // shop language: 'en' | 'ur' | 'roman_ur'

  /// True when the entry was spoken: after asking, the app listens for
  /// the answer by itself. Otherwise the mic button starts listening.
  final bool listenForAnswer;

  const AiVerificationScreen({
    super.key,
    required this.shopId,
    required this.userId,
    required this.entry,
    required this.language,
    this.listenForAnswer = false,
  });

  @override
  State<AiVerificationScreen> createState() => _AiVerificationScreenState();
}

class _AiVerificationScreenState extends State<AiVerificationScreen> {
  final _speech = SpeechService();
  final _reply = VoiceReplyService();
  final _saver = AiSaveService();
  late final String? _missing = AiSaveService.missing(widget.entry);

  bool? _speechReady; // null = not tried yet
  bool _listening = false;
  bool _saving = false;
  bool _leaving = false;

  /// A button or the mic was used while the question was being spoken:
  /// do not start listening by itself after it.
  bool _acted = false;
  String? _heard;
  String? _error;

  /// Step 9: null until loaded, or when the entry gives no Udhaar.
  CreditCheck? _credit;
  bool _creditLoaded = false;

  bool get _blocked => _credit?.isBlocked ?? false;
  bool get _canConfirm =>
      _allowed && _missing == null && !_blocked && _creditLoaded;

  /// Step 12: may the logged-in person save this kind of entry?
  bool get _allowed => switch (widget.entry.kind) {
        EntryKind.sale => Session.can(Permission.sales),
        EntryKind.payment ||
        EntryKind.expense =>
          Session.can(Permission.payments),
        EntryKind.unknown => true,
      };

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      _credit = await _saver.creditCheck(widget.entry);
    } catch (_) {
      // Shown as no check; SaleService checks again when saving.
    }
    if (!mounted) return;
    setState(() => _creditLoaded = true);
    await _askAndListen();
  }

  @override
  void dispose() {
    // Errors here only mean the plugin never started; nothing to clean.
    if (_speechReady == true) _speech.cancel().catchError((_) {});
    _reply.stop();
    super.dispose();
  }

  Future<void> _askAndListen() async {
    await _reply.ask(widget.entry, widget.language,
        complete: _missing == null, credit: _credit);
    if (!mounted || _leaving || _acted) return;
    if (widget.listenForAnswer && _canConfirm) await _listen();
  }

  Future<bool> _ensureSpeech() async {
    if (_speechReady != null) return _speechReady!;
    final ready = await _speech.init(
      onStatus: (status) {
        if (!mounted) return;
        if (status == 'done' || status == 'notListening') {
          setState(() => _listening = false);
        }
      },
      onError: (error) {
        if (!mounted) return;
        setState(() {
          _listening = false;
          _error = error == 'error_no_match' || error == 'error_speech_timeout'
              ? 'Nothing was heard. Tap the mic, or tap a button.'
              : 'Voice error: $error';
        });
      },
    ).catchError((_) => false);
    _speechReady = ready;
    return ready;
  }

  Future<void> _listen() async {
    await _reply.stop();
    if (!await _ensureSpeech()) {
      if (mounted) {
        setState(() => _error = 'Voice is not available on this phone. '
            'Please tap a button.');
      }
      return;
    }
    if (!mounted || _leaving) return;
    setState(() {
      _listening = true;
      _heard = null;
      _error = null;
    });
    try {
      await _speech.listen(
        language: widget.language,
        onWords: (words, isFinal) {
          if (!mounted) return;
          setState(() => _heard = words);
          if (isFinal) _answer(parseVerifyAnswer(words));
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _listening = false;
        _error = 'Could not start listening: $e';
      });
    }
  }

  Future<void> _stopVoice() async {
    await _reply.stop();
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
    }
  }

  void _answer(VerifyAnswer answer) {
    setState(() => _listening = false);
    switch (answer) {
      case VerifyAnswer.confirm:
        if (_missing != null) {
          setState(() => _error = _missing);
        } else if (_blocked) {
          setState(() => _error = _credit!.explanation);
        } else {
          _confirm();
        }
      case VerifyAnswer.edit:
        _edit();
      case VerifyAnswer.reject:
        _reject();
      case VerifyAnswer.unclear:
        setState(
            () => _error = 'Not clear. Say "Haan" or "Nahi", or tap a button.');
    }
  }

  Future<void> _override() async {
    final check = _credit;
    if (_saving || check == null || _missing != null) return;
    _acted = true;
    await _stopVoice();
    if (!mounted) return;
    final override = await showCreditOverrideDialog(context, check);
    if (override == null || !mounted) return;
    await _confirm(creditOverride: override);
  }

  Future<void> _confirm({CreditOverride? creditOverride}) async {
    if (_saving || _missing != null || !_allowed) return;
    if (_blocked && creditOverride == null) return;
    _acted = true;
    setState(() {
      _saving = true;
      _error = null;
    });
    await _stopVoice();
    try {
      await _saver.save(widget.entry,
          shopId: widget.shopId,
          userId: widget.userId,
          creditOverride: creditOverride);
      if (!mounted) return;
      _leaving = true;
      Navigator.of(context).pop(VerifyResult.saved);
    } on CreditBlockedException catch (e) {
      // The balance changed since the check: show the new one.
      if (mounted) {
        setState(() {
          _credit = e.check;
          _error = e.check.explanation;
        });
      }
    } on ArgumentError catch (e) {
      if (mounted) setState(() => _error = e.message.toString());
    } on PaymentException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on ExpenseException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _reject() async {
    if (_saving) return;
    _acted = true;
    _leaving = true;
    await _stopVoice();
    if (mounted) Navigator.of(context).pop(VerifyResult.rejected);
  }

  Future<void> _edit() async {
    if (_saving) return;
    _acted = true;
    await _stopVoice();
    final e = widget.entry;
    final Widget form;
    switch (e.kind) {
      case EntryKind.sale:
        form = NewSaleScreen(
          shopId: widget.shopId,
          userId: widget.userId,
          draft: AiSaveService.saleDraft(e),
        );
      case EntryKind.payment:
        form = RecordPaymentScreen(
          customerId: await _saver.customerIdFor(e.customerName),
          userId: widget.userId,
          initialAmountPaisa: e.amountPaisa,
          initialMethod: e.method,
        );
      case EntryKind.expense:
        form = AddExpenseScreen(
          userId: widget.userId,
          initialCategory: e.expenseCategory,
          initialAmountPaisa: e.amountPaisa,
        );
      case EntryKind.unknown:
        return;
    }
    if (!mounted) return;
    final saved = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => form));
    if (!mounted) return;
    if (saved == true) {
      _leaving = true;
      Navigator.of(context).pop(VerifyResult.saved);
    }
  }

  // ---- UI ----

  Widget _choice({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback? onPressed,
    bool loading = false,
  }) {
    return Expanded(
      child: SizedBox(
        height: 84,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 4),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              loading
                  ? const SizedBox(
                      height: 28,
                      width: 28,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    )
                  : Icon(icon, size: 30),
              const SizedBox(height: 4),
              FittedBox(
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _saving;
    return Scaffold(
      appBar: AppBar(title: const Text('AI Verification')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            UnderstoodCard(
              entry: widget.entry,
              language: widget.language,
              onSpeak: () => _reply.ask(widget.entry, widget.language,
                  complete: _missing == null, credit: _credit),
            ),
            const SizedBox(height: 16),
            const Text(
              'Is this correct?',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            if (_missing != null)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  border: Border.all(color: Colors.orange.shade700),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.edit_note,
                        color: Colors.orange.shade900, size: 28),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_missing!,
                          style: TextStyle(
                              fontSize: 17, color: Colors.orange.shade900)),
                    ),
                  ],
                ),
              ),
            if (_credit != null) CreditBox(check: _credit!),
            const SizedBox(height: 16),
            Row(
              children: [
                _choice(
                  label: 'CONFIRM',
                  icon: Icons.check_circle,
                  color: Colors.green.shade700,
                  loading: _saving,
                  onPressed: (!_canConfirm || busy) ? null : _confirm,
                ),
                const SizedBox(width: 8),
                _choice(
                  label: 'EDIT',
                  icon: Icons.edit,
                  color: Colors.blue.shade700,
                  onPressed: (busy || !_allowed) ? null : _edit,
                ),
                const SizedBox(width: 8),
                _choice(
                  label: 'REJECT',
                  icon: Icons.cancel,
                  color: Colors.red.shade700,
                  onPressed: busy ? null : _reject,
                ),
              ],
            ),
            if (_blocked && _missing == null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: busy ? null : _override,
                icon: const Icon(Icons.lock_open),
                label: const Text('OVERRIDE (Owner PIN)',
                    style: TextStyle(fontSize: 18)),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 60),
                  foregroundColor: Colors.red.shade700,
                  side: BorderSide(color: Colors.red.shade700),
                ),
              ),
            ],
            if (!_allowed)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                    'You are not allowed to save this kind of entry. '
                    'Ask the Owner.',
                    style: TextStyle(fontSize: 16, color: Colors.red.shade700)),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!,
                    style: const TextStyle(color: Colors.red, fontSize: 16)),
              ),
            const SizedBox(height: 20),
            Center(
              child: OutlinedButton.icon(
                key: const Key('answerMic'),
                onPressed: busy
                    ? null
                    : () {
                        _acted = true;
                        _listening ? _stopVoice() : _listen();
                      },
                icon: Icon(_listening ? Icons.stop : Icons.mic, size: 28),
                label: Text(
                  _listening ? 'Listening...' : 'Say "Haan" or "Nahi"',
                  style: const TextStyle(fontSize: 18),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 56),
                  foregroundColor: _listening ? Colors.red : null,
                ),
              ),
            ),
            if (_heard != null && _heard!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('You said: "$_heard"',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16)),
              ),
            const SizedBox(height: 12),
            const Text(
              'Nothing is saved until you CONFIRM.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}
