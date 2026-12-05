import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/auth_security.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/l10n/app_localizations.dart';
import 'package:wecare/ui/core/wecare_theme.dart';
import 'package:wecare/ui/core/wecare_widgets.dart';

/// Elderly-first Senior Sign-In (Family QR, Phone + OTP, or 4-Digit Quick PIN)
/// and 3-Step Assisted Registration Wizard.
class SeniorAuthScreen extends StatefulWidget {
  const SeniorAuthScreen({
    super.key,
    required this.repository,
    required this.speechService,
    required this.isSetupFlow,
  });

  final EcosystemRepository repository;
  final VoiceSpeechService speechService;
  final bool isSetupFlow;

  @override
  State<SeniorAuthScreen> createState() => _SeniorAuthScreenState();
}

class _SeniorAuthScreenState extends State<SeniorAuthScreen> {
  final TextEditingController _phoneCtrl = TextEditingController(
    text: '8281363016',
  );
  final TextEditingController _otpCtrl = TextEditingController();
  final TextEditingController _pinCtrl = TextEditingController();
  bool _useQuickPin = false;
  bool _obscurePin = true;
  bool _otpSent = false;
  bool _biometricEnabled = true;
  bool _isSubmitting = false;
  String? _authError;

  // 3-Step Assisted Setup controllers
  int _step = 1;
  String? _setupError;
  final TextEditingController _nameCtrl = TextEditingController(
    text: 'Harry',
  );
  final TextEditingController _ageCtrl = TextEditingController(text: '72');
  final TextEditingController _setupPhoneCtrl = TextEditingController();
  final TextEditingController _setupPinCtrl = TextEditingController();
  SeniorViewMode _selectedMode = SeniorViewMode.simple;

  String _bloodGroup = 'O+ Positive';
  final Set<String> _conditions = {'Hypertension (BP)', 'Diabetes'};
  final TextEditingController _allergyCtrl = TextEditingController(
    text: 'Penicillin',
  );
  final TextEditingController _addressCtrl = TextEditingController(
    text: 'House #14, 2nd Cross, Green Park, Ward 12',
  );

  final TextEditingController _nbrNameCtrl = TextEditingController(
    text: 'Justin (Next Door)',
  );
  final TextEditingController _nbrPhoneCtrl = TextEditingController(
    text: '+91 9495973951',
  );
  final TextEditingController _kinNameCtrl = TextEditingController(
    text: 'Surya (Family — Bengaluru)',
  );
  final TextEditingController _kinPhoneCtrl = TextEditingController(
    text: '+91 6238025057',
  );

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    _pinCtrl.dispose();
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _setupPhoneCtrl.dispose();
    _setupPinCtrl.dispose();
    _allergyCtrl.dispose();
    _addressCtrl.dispose();
    _nbrNameCtrl.dispose();
    _nbrPhoneCtrl.dispose();
    _kinNameCtrl.dispose();
    _kinPhoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _handlePhoneSignIn() async {
    setState(() => _authError = null);

    if (_useQuickPin) {
      setState(() => _isSubmitting = true);
      final error = await widget.repository.verifySeniorPinAndSignIn(
        rawPhone: _phoneCtrl.text,
        pin: _pinCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _authError = error;
      });
      return;
    }

    if (!_otpSent) {
      final error = widget.repository.requestSeniorOtp(_phoneCtrl.text);
      setState(() {
        _authError = error;
        if (error == null) {
          _otpSent = true;
          _otpCtrl.clear();
        }
      });
      return;
    }

    setState(() => _isSubmitting = true);
    final error = await widget.repository.verifySeniorOtpAndSignIn(
      rawPhone: _phoneCtrl.text,
      otp: _otpCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      _authError = error;
    });
  }

  void _advanceFromStep1() {
    if (_nameCtrl.text.trim().length < 2) {
      setState(() => _setupError = 'Please enter your full name.');
      return;
    }
    final age = int.tryParse(_ageCtrl.text.trim());
    if (age == null || age < 40 || age > 120) {
      setState(() => _setupError = 'Please enter an age between 40 and 120.');
      return;
    }
    if (!AuthSecurity.isValidPhone(_setupPhoneCtrl.text)) {
      setState(
        () => _setupError =
            'Please enter a valid 10-digit mobile number for this Senior account.',
      );
      return;
    }
    if (_setupPinCtrl.text.trim().isNotEmpty) {
      final pinError = AuthSecurity.validatePin(_setupPinCtrl.text);
      if (pinError != null) {
        setState(() => _setupError = pinError);
        return;
      }
    }
    setState(() {
      _setupError = null;
      _step = 2;
    });
  }

  void _advanceFromStep2() {
    if (_addressCtrl.text.trim().length < 5) {
      setState(
        () => _setupError =
            'Please enter your home address so neighbours can find you in an emergency.',
      );
      return;
    }
    setState(() {
      _setupError = null;
      _step = 3;
    });
  }

  Future<void> _finishOnboarding() async {
    setState(() {
      _isSubmitting = true;
      _setupError = null;
    });
    final age = int.tryParse(_ageCtrl.text.trim()) ?? 72;
    final error = await widget.repository.completeSeniorOnboarding(
      name: _nameCtrl.text,
      age: age,
      localeCode: widget.repository.localeCode,
      viewMode: _selectedMode,
      bloodGroup: _bloodGroup,
      conditions:
          _conditions.isEmpty ? 'None listed' : _conditions.join(' & '),
      allergies:
          _allergyCtrl.text.trim().isEmpty ? 'None' : _allergyCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      neighbourName: _nbrNameCtrl.text.trim(),
      neighbourPhone: _nbrPhoneCtrl.text.trim(),
      emergencyContactName: _kinNameCtrl.text.trim(),
      emergencyContactPhone: _kinPhoneCtrl.text.trim(),
      seniorPhone: _setupPhoneCtrl.text.trim(),
      quickPin: _setupPinCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      _setupError = error;
    });
  }

  Widget _buildErrorBanner(String message) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: WeCareColors.sosSoftBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: WeCareColors.sosCrimsonDark,
            width: 1.5,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: WeCareColors.sosCrimsonDark,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: WeCareColors.sosCrimsonDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: WeCareColors.warmIvory,
      body: SafeArea(
        child: Column(
          children: [
            SeniorSubPageHeader(
              title: widget.isSetupFlow
                  ? 'New Senior Account (Step $_step of 3)'
                  : 'Senior Sign In (Zero Passwords)',
              onBackHome: () {
                if (widget.isSetupFlow && _step > 1) {
                  setState(() {
                    _setupError = null;
                    _step -= 1;
                  });
                } else if (widget.isSetupFlow) {
                  widget.repository.setAuthStage(AuthEntryStage.seniorAuth);
                } else {
                  widget.repository.setAuthStage(AuthEntryStage.welcome);
                }
              },
              speechService: widget.speechService,
              localeCode: widget.repository.localeCode,
              readSummary: widget.isSetupFlow
                  ? 'Step $_step of 3. Fill in simple details or ask your family to help.'
                  : 'Ask Surya for the Family QR code, or sign in with your 10 digit phone number and OTP or 4 digit PIN.',
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: widget.isSetupFlow
                    ? _buildSetupWizard(context, l10n)
                    : _buildSignIn(context, l10n),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSignIn(BuildContext context, AppLocalizations l10n) {
    final pendingOtp = widget.repository.pendingSeniorOtpCode;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // QR Handshake Card (Warm Clarity Emerald)
        Container(
          padding: const EdgeInsets.all(20),
          decoration: WeCareDecorations.emeraldCard(),
          child: Column(
            children: [
              Text(
                l10n.qrHandshakeTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              const Text(
                'Easiest way: Family member Surya shows the QR code — 1 scan logs you in with zero typing.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: WeCareColors.inkMuted),
              ),
              const SizedBox(height: 14),
              const VisualQrPreviewCard(codeLabel: 'WECARE-W12-N14'),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => widget.repository.completeSeniorSignIn(),
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 26),
                  label: const Text('Scan Family QR Code (Instant)'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 10-Digit Phone + OTP or Quick PIN (Warm Clarity Cobalt)
        Container(
          padding: const EdgeInsets.all(20),
          decoration: WeCareDecorations.cobaltCard(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Or Sign In With Phone Number',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: ChoiceChip(
                      selected: !_useQuickPin,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: (_) => setState(() {
                        _useQuickPin = false;
                        _authError = null;
                      }),
                      label: const Text('SMS OTP Code'),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: ChoiceChip(
                      selected: _useQuickPin,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: (_) => setState(() {
                        _useQuickPin = true;
                        _authError = null;
                      }),
                      label: const Text('4-Digit Quick PIN'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                onChanged: (_) {
                  if (_otpSent || _authError != null) {
                    setState(() {
                      _otpSent = false;
                      _authError = null;
                    });
                  }
                },
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                decoration: const InputDecoration(
                  labelText: '10-Digit Mobile Number',
                  prefixText: '+91 ',
                  prefixIcon: Icon(Icons.phone_android_rounded),
                ),
              ),
              const SizedBox(height: 12),
              if (!_useQuickPin && _otpSent && pendingOtp != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: WeCareDecorations.goldenCard(),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.sms_rounded,
                        color: WeCareColors.amberBorder,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Verification OTP: $pendingOtp — enter these 4 digits below.',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: WeCareColors.charcoalInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _otpCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 6,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Enter 4-Digit OTP',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_useQuickPin) ...[
                TextField(
                  controller: _pinCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  obscureText: _obscurePin,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 6,
                  ),
                  decoration: InputDecoration(
                    labelText: '4-Digit Quick PIN (Demo: 1234)',
                    counterText: '',
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePin = !_obscurePin),
                      tooltip: _obscurePin ? 'Show PIN' : 'Hide PIN',
                      icon: Icon(
                        _obscurePin
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              SwitchListTile(
                value: _biometricEnabled,
                onChanged: (v) => setState(() => _biometricEnabled = v),
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Remember Login on This Phone',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              if (_authError != null) ...[
                const SizedBox(height: 8),
                _buildErrorBanner(_authError!),
              ],
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _handlePhoneSignIn,
                style: ElevatedButton.styleFrom(
                  backgroundColor: WeCareColors.calmIndigo,
                ),
                icon: Icon(
                  _useQuickPin
                      ? Icons.pin_rounded
                      : _otpSent
                          ? Icons.verified_rounded
                          : Icons.sms_rounded,
                ),
                label: Text(
                  _useQuickPin
                      ? 'Verify PIN & Enter Home'
                      : _otpSent
                          ? 'Confirm OTP & Enter Home'
                          : 'Send OTP Code',
                ),
              ),
              if (!_useQuickPin && _otpSent) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    final error =
                        widget.repository.requestSeniorOtp(_phoneCtrl.text);
                    setState(() {
                      _authError = error;
                      _otpCtrl.clear();
                    });
                  },
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Resend OTP Code'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        OutlinedButton.icon(
          onPressed: () =>
              widget.repository.setAuthStage(AuthEntryStage.seniorSetup),
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('New Senior? Create Account (3 Easy Steps)'),
        ),
      ],
    );
  }

  Widget _buildSetupWizard(BuildContext context, AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(
          value: _step / 3,
          minHeight: 10,
          borderRadius: BorderRadius.circular(8),
          backgroundColor: WeCareColors.warmBorder,
          color: WeCareColors.deepSageAccessible,
        ),
        const SizedBox(height: 18),
        if (_step == 1) ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: WeCareDecorations.emeraldCard(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Step 1: About You & Screen Comfort',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _nameCtrl,
                  style: const TextStyle(fontSize: 19),
                  decoration: const InputDecoration(labelText: 'Your Name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _ageCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontSize: 19),
                  decoration: const InputDecoration(labelText: 'Age'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _setupPhoneCtrl,
                  keyboardType: TextInputType.phone,
                  style: const TextStyle(fontSize: 19),
                  decoration: const InputDecoration(
                    labelText: 'Senior 10-Digit Mobile Number',
                    prefixText: '+91 ',
                    hintText: '98XXXXXXXX',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _setupPinCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  obscureText: true,
                  style: const TextStyle(fontSize: 19),
                  decoration: const InputDecoration(
                    labelText: 'Optional 4-Digit Quick PIN',
                    hintText: 'For fast future sign-in',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Preferred Screen View:',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: ChoiceChip(
                        selected: _selectedMode == SeniorViewMode.simple,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (_) => setState(
                          () => _selectedMode = SeniorViewMode.simple,
                        ),
                        label: const Text('Simple Mode (4 Giant Buttons)'),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: ChoiceChip(
                        selected: _selectedMode == SeniorViewMode.intermediate,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (_) => setState(
                          () => _selectedMode = SeniorViewMode.intermediate,
                        ),
                        label: const Text('Intermediate Mode (4 Visual Cards)'),
                      ),
                    ),
                  ],
                ),
                if (_setupError != null) ...[
                  const SizedBox(height: 14),
                  _buildErrorBanner(_setupError!),
                ],
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: _advanceFromStep1,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Next: Medical Card (Step 2)'),
                ),
              ],
            ),
          ),
        ] else if (_step == 2) ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: WeCareDecorations.cobaltCard(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Step 2: Quick Medical Card',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Shared ONLY with neighbours during an active SOS.',
                  style: TextStyle(fontSize: 16, color: WeCareColors.inkMuted),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Blood Group:',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    'O+ Positive',
                    'A+ Positive',
                    'B+ Positive',
                    'AB+ Positive',
                  ].map((bg) {
                    return ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: ChoiceChip(
                        selected: _bloodGroup == bg,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (_) => setState(() => _bloodGroup = bg),
                        label: Text(bg),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Health Conditions:',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    'Hypertension (BP)',
                    'Diabetes',
                    'Heart Care',
                    'Asthma',
                  ].map((cond) {
                    final selected = _conditions.contains(cond);
                    return ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: FilterChip(
                        selected: selected,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (v) {
                          setState(() {
                            if (v) {
                              _conditions.add(cond);
                            } else {
                              _conditions.remove(cond);
                            }
                          });
                        },
                        label: Text(cond),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _allergyCtrl,
                  style: const TextStyle(fontSize: 18),
                  decoration: const InputDecoration(
                    labelText: 'Critical Allergies (if any)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _addressCtrl,
                  style: const TextStyle(fontSize: 18),
                  decoration: const InputDecoration(
                    labelText: 'Home Address',
                  ),
                ),
                if (_setupError != null) ...[
                  const SizedBox(height: 14),
                  _buildErrorBanner(_setupError!),
                ],
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: _advanceFromStep2,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Next: Trusted Neighbours (Step 3)'),
                ),
              ],
            ),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: WeCareDecorations.coralCard(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Step 3: Zero-App Nearest Neighbour & Family',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.zeroAppNote,
                  style: const TextStyle(
                    fontSize: 16,
                    color: WeCareColors.deepSageAccessible,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _nbrNameCtrl,
                  style: const TextStyle(fontSize: 18),
                  decoration: const InputDecoration(
                    labelText: 'Nearest Neighbour Name',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _nbrPhoneCtrl,
                  keyboardType: TextInputType.phone,
                  style: const TextStyle(fontSize: 18),
                  decoration: const InputDecoration(
                    labelText: 'Neighbour Phone Number',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _kinNameCtrl,
                  style: const TextStyle(fontSize: 18),
                  decoration: const InputDecoration(
                    labelText: 'Emergency Family Contact Name',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _kinPhoneCtrl,
                  keyboardType: TextInputType.phone,
                  style: const TextStyle(fontSize: 18),
                  decoration: const InputDecoration(
                    labelText: 'Family Phone Number',
                  ),
                ),
                if (_setupError != null) ...[
                  const SizedBox(height: 14),
                  _buildErrorBanner(_setupError!),
                ],
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _finishOnboarding,
                  icon: const Icon(Icons.check_circle_rounded, size: 26),
                  label: Text(
                    _isSubmitting
                        ? 'Creating Senior Account...'
                        : 'Finish Setup & Open WeCare',
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
