import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/l10n/app_localizations.dart';
import 'package:wecare/ui/core/wecare_theme.dart';
import 'package:wecare/ui/core/wecare_widgets.dart';

/// Zero-password Senior Sign-In (QR Handshake or Phone + OTP) & 3-Step Setup.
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
  bool _otpSent = false;
  bool _biometricEnabled = true;

  // 3-Step Assisted Setup controllers
  int _step = 1;
  final TextEditingController _nameCtrl = TextEditingController(
    text: 'Harry',
  );
  final TextEditingController _ageCtrl = TextEditingController(text: '72');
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
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _allergyCtrl.dispose();
    _addressCtrl.dispose();
    _nbrNameCtrl.dispose();
    _nbrPhoneCtrl.dispose();
    _kinNameCtrl.dispose();
    _kinPhoneCtrl.dispose();
    super.dispose();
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
                  setState(() => _step -= 1);
                } else if (widget.isSetupFlow) {
                  widget.repository.setAuthStage(AuthEntryStage.seniorAuth);
                } else {
                  widget.repository.setAuthStage(AuthEntryStage.welcome);
                }
              },
              speechService: widget.speechService,
              localeCode: widget.repository.localeCode,
              readSummary: widget.isSetupFlow
                  ? 'Step $_step of 3. Fill in simple details or ask your child to help.'
                  : 'Ask Surya for the Family QR code, or sign in with your 10 digit phone number. Never type a password.',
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // QR Handshake Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: WeCareDecorations.calmCard(
            color: WeCareColors.sageSoftBg,
            borderColor: WeCareColors.deepSageAccessible,
            borderWidth: 1.75,
          ),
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

        // 10-Digit Phone + Auto-OTP + Biometric
        Container(
          padding: const EdgeInsets.all(20),
          decoration: WeCareDecorations.calmCard(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Or Sign In With Phone Number',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                decoration: const InputDecoration(
                  labelText: '10-Digit Mobile Number',
                  prefixText: '+91 ',
                ),
              ),
              const SizedBox(height: 12),
              if (_otpSent) ...[
                TextField(
                  controller: _otpCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 6,
                  ),
                  decoration: const InputDecoration(
                    labelText: '4-Digit OTP (Demo: 1234)',
                  ),
                ),
                const SizedBox(height: 12),
              ],
              SwitchListTile(
                value: _biometricEnabled,
                onChanged: (v) => setState(() => _biometricEnabled = v),
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Use Fingerprint / Face Next Time',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: () {
                  if (!_otpSent) {
                    setState(() {
                      _otpSent = true;
                      _otpCtrl.text = '1234';
                    });
                  } else {
                    widget.repository.completeSeniorSignIn();
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: WeCareColors.calmIndigo,
                ),
                icon: Icon(
                  _otpSent ? Icons.verified_rounded : Icons.sms_rounded,
                ),
                label: Text(
                  _otpSent ? 'Confirm OTP & Enter Home' : 'Send Auto-OTP',
                ),
              ),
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
            decoration: WeCareDecorations.calmCard(),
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
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: () => setState(() => _step = 2),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Next: Medical Card (Step 2)'),
                ),
              ],
            ),
          ),
        ] else if (_step == 2) ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: WeCareDecorations.calmCard(),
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
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: () => setState(() => _step = 3),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Next: Trusted Neighbours (Step 3)'),
                ),
              ],
            ),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: WeCareDecorations.calmCard(),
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
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: () async {
                    final age = int.tryParse(_ageCtrl.text.trim()) ?? 72;
                    await widget.repository.completeSeniorOnboarding(
                      name: _nameCtrl.text,
                      age: age,
                      localeCode: widget.repository.localeCode,
                      viewMode: _selectedMode,
                      bloodGroup: _bloodGroup,
                      conditions: _conditions.isEmpty
                          ? 'None listed'
                          : _conditions.join(' & '),
                      allergies: _allergyCtrl.text.trim().isEmpty
                          ? 'None'
                          : _allergyCtrl.text.trim(),
                      address: _addressCtrl.text.trim(),
                      neighbourName: _nbrNameCtrl.text.trim(),
                      neighbourPhone: _nbrPhoneCtrl.text.trim(),
                      emergencyContactName: _kinNameCtrl.text.trim(),
                      emergencyContactPhone: _kinPhoneCtrl.text.trim(),
                    );
                  },
                  icon: const Icon(Icons.check_circle_rounded, size: 26),
                  label: const Text('Finish Setup & Open WeCare'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
