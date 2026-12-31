import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';

import '../errors.dart';
import '../material.dart';
import '../navigation.dart';
import '../scope.dart';
import '../stylz_sense.dart';
import '../theme.dart';
import '../widgets/button.dart';
import '../widgets/header.dart';
import '../widgets/page_frame.dart';
import '../widgets/step_parts.dart';

/// Signs the shopper in with their phone number, then closes itself. `ensureSignedIn` opens it.
class StylzSignInScreen extends StatefulWidget {
  const StylzSignInScreen({super.key, this.source});

  /// What the shopper was doing, as given to `ensureSignedIn`. It decides the words at the top.
  final String? source;

  @override
  State<StylzSignInScreen> createState() => _StylzSignInScreenState();
}

class _StylzSignInScreenState extends State<StylzSignInScreen> {
  static const _resendWait = Duration(seconds: 60);

  final _number = TextEditingController();
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  late final StylzSense _sense = StylzSenseScope.read(context)!;

  String? _sentTo;
  bool _enteringCode = false;
  bool _sending = false;
  bool _checking = false;
  StylzException? _error;
  Timer? _countdown;
  int _secondsLeft = 0;

  bool get _numberIsComplete => _number.text.length == 10;

  @override
  void dispose() {
    _countdown?.cancel();
    _number.dispose();
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _countDown(Duration wait) {
    _countdown?.cancel();
    _secondsLeft = wait.inSeconds;
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _secondsLeft = max(0, wait.inSeconds - timer.tick));
      if (_secondsLeft == 0) timer.cancel();
    });
  }

  Future<void> _submitNumber() async {
    if (!_numberIsComplete) {
      setState(() => _error = const StylzException(
            StylzErrorKind.invalid,
            'Enter a valid 10-digit mobile number.',
          ));
      return;
    }
    if (_number.text == _sentTo && _secondsLeft > 0) return _enterCode();
    await _send(_number.text);
  }

  Future<void> _send(String number) async {
    if (_sending || _checking) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _sense.session.requestOtp(number);
      if (!mounted) return;
      _sentTo = number;
      _code.clear();
      _countDown(_resendWait);
      _enterCode();
    } on StylzException catch (error) {
      if (!mounted) return;
      _error = error;
      if (error.retryAfter case final wait? when _enteringCode) _countDown(wait);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _enterCode() {
    if (_enteringCode) return _codeFocus.requestFocus();
    ModalRoute.of(context)?.addLocalHistoryEntry(LocalHistoryEntry(onRemove: _backToNumber));
    setState(() {
      _enteringCode = true;
      _error = null;
    });
  }

  void _backToNumber() {
    if (!mounted || _sense.session.isSignedIn) return;
    setState(() {
      _enteringCode = false;
      _error = null;
    });
  }

  Future<void> _verify() async {
    if (_checking || _sending || _code.text.length != 4) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      await _sense.session.verifyOtp(_code.text);
      if (mounted) closeStylzPage<void>(context);
    } on StylzException catch (error) {
      if (!mounted) return;
      _error = _explained(error);
      if (error.kind == StylzErrorKind.invalid || error.kind == StylzErrorKind.signInNeeded) {
        _code.clear();
        _codeFocus.requestFocus();
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  /// The server gives the same vague answer for a wrong code and an expired one, and a 401 once the request for the
  /// code is too old.
  StylzException _explained(StylzException error) => switch (error.status) {
        400 => const StylzException(
            StylzErrorKind.invalid,
            'That code is wrong or has expired. Check it, or ask for a new one.',
          ),
        401 => const StylzException(
            StylzErrorKind.invalid,
            'That code has expired. Please ask for a new one.',
          ),
        _ => error,
      };

  @override
  Widget build(BuildContext context) => StylzPageFrame(
        title: 'Verify your mobile',
        child: StylzReadable(
          padding: const EdgeInsets.all(20),
          child: _enteringCode ? _codeStep(context) : _numberStep(context),
        ),
      );

  Widget _numberStep(BuildContext context) {
    final pitch = _pitches[widget.source] ??
        const _Pitch(
          'Your picks, made more personal.',
          'Your mobile links your profile so you can use it again.',
        );
    return Column(
      key: const ValueKey('number'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StylzHeader(kicker: pitch.kicker, title: pitch.title, message: pitch.message),
        const SizedBox(height: 24),
        TextField(
          controller: _number,
          autofocus: true,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.telephoneNumberNational],
          inputFormatters: [_IndianMobileFormatter()],
          contextMenuBuilder: stylzContextMenu,
          scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
          decoration: const InputDecoration(
            labelText: 'Mobile number',
            floatingLabelBehavior: FloatingLabelBehavior.always,
            prefixText: '+91  ',
          ),
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _submitNumber(),
        ),
        ..._errorBelow(),
        const SizedBox(height: 16),
        StylzButton(
          'Send verification code',
          busy: _sending,
          onPressed: _numberIsComplete ? _submitNumber : null,
        ),
        const SizedBox(height: 16),
        _Terms(sense: _sense),
      ],
    );
  }

  Widget _codeStep(BuildContext context) {
    final theme = StylzTheme.of(context);
    final number = _sentTo!;
    return Column(
      key: const ValueKey('code'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StylzHeader(
          title: 'Enter your code.',
          message: 'We sent it to +91 ${number.substring(0, 5)} ${number.substring(5)}.',
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _code,
          focusNode: _codeFocus,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          textAlign: TextAlign.center,
          style: theme.heading.copyWith(letterSpacing: 12),
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          contextMenuBuilder: stylzContextMenu,
          scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
          decoration: const InputDecoration(
            labelText: '4-digit code',
            floatingLabelBehavior: FloatingLabelBehavior.always,
          ),
          onChanged: (_) {
            setState(() => _error = null);
            _verify();
          },
          onSubmitted: (_) => _verify(),
        ),
        ..._errorBelow(),
        const SizedBox(height: 16),
        StylzButton(
          'Verify & continue',
          busy: _checking,
          onPressed: _code.text.length == 4 ? _verify : null,
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StylzButton(
              'Change number',
              kind: StylzButtonKind.text,
              expand: false,
              onPressed: () => Navigator.of(context).pop(),
            ),
            StylzButton(
              _secondsLeft > 0
                  ? 'Resend in ${waitInWords(Duration(seconds: _secondsLeft))}'
                  : 'Resend code',
              kind: StylzButtonKind.text,
              expand: false,
              busy: _sending,
              onPressed: _secondsLeft > 0 ? null : () => _send(number),
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _errorBelow() => [
        if (_error case final error?) ...[const SizedBox(height: 10), StylzErrorText(error)],
      ];
}

/// Accepts a number typed or pasted with +91, a leading 0 or spaces, and keeps its 10 digits.
class _IndianMobileFormatter extends TextInputFormatter {
  static final _zeros = RegExp('^0+');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '').replaceFirst(_zeros, '');
    if (digits.length >= 12 && digits.startsWith('91')) {
      digits = digits.substring(2).replaceFirst(_zeros, '');
    }
    // An 11th digit after 91 may be the country code still being typed.
    final longest = digits.startsWith('91') ? 11 : 10;
    if (digits.length > longest) digits = digits.substring(0, longest);
    if (digits == newValue.text) return newValue;
    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
  }
}

class _Terms extends StatelessWidget {
  const _Terms({required this.sense});

  final StylzSense sense;

  @override
  Widget build(BuildContext context) {
    final links = {
      'Terms & Conditions': Uri.tryParse(sense.config?.termsUrl ?? ''),
      'Privacy Policy': Uri.tryParse(sense.config?.privacyUrl ?? ''),
    }..removeWhere((_, link) => link == null || !link.hasScheme);
    if (links.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        Text(
          'By continuing, you agree to our',
          style: StylzTheme.of(context).smallMuted,
          textAlign: TextAlign.center,
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            for (final MapEntry(key: label, value: link) in links.entries)
              StylzButton(
                label,
                kind: StylzButtonKind.text,
                expand: false,
                onPressed: () => sense.guard(() => sense.host.openLink(context, link!)),
              ),
          ],
        ),
      ],
    );
  }
}

class _Pitch {
  const _Pitch(this.title, this.message, {this.kicker});

  final String title;
  final String message;
  final String? kicker;
}

const _personal = '1 of 3 · Make it personal';
const _questions = '3 quick questions and your stylist gets to work.';
const _pickUp = "Enter your number and we'll pick up right where you left off.";

const _pitches = {
  'score_badge': _Pitch(
    'Would your stylist say yes?',
    "3 questions and we'll tell you if this one's made for you.",
    kicker: _personal,
  ),
  'search': _Pitch('Your AI stylist is ready when you are', _questions, kicker: _personal),
  'just_for_you': _Pitch('Your edit, made just for you', _questions, kicker: _personal),
  'profile': _Pitch('Your style, in one place', _questions, kicker: _personal),
  'try_on': _Pitch(
    'One code before your preview.',
    'Verify your mobile to try this on. No face scan or body shape is needed.',
    kicker: 'Pro try-on',
  ),
  'my_try_ons': _Pitch('Your try-ons are waiting', _pickUp),
  'expired': _Pitch('Welcome back', _pickUp),
};
