import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/ui/core/wecare_theme.dart';
import 'package:wecare/ui/core/wecare_widgets.dart';

/// Validated Sign In & Create Account flow for:
/// - Family Member Account (Mobile App)
/// - Combined Admin Account (Volunteer + Ward RWA Desktop App)
class RoleAuthScreen extends StatefulWidget {
  const RoleAuthScreen({
    super.key,
    required this.repository,
    required this.speechService,
    required this.initialRole,
  });

  final EcosystemRepository repository;
  final VoiceSpeechService speechService;
  final AppRole initialRole;

  @override
  State<RoleAuthScreen> createState() => _RoleAuthScreenState();
}

class _RoleAuthScreenState extends State<RoleAuthScreen> {
  bool _isCreateMode = false;
  bool _requireVolunteerKyc = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _emailOrPhoneCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final TextEditingController _confirmPasswordCtrl = TextEditingController();
  final TextEditingController _wardAddressCtrl = TextEditingController(
    text: 'Indiranagar Ward 12, Green Park',
  );
  final TextEditingController _kycSummaryCtrl = TextEditingController(
    text: 'College ID & Ward Verification',
  );

  bool get _isAdmin => widget.initialRole == AppRole.admin;

  @override
  void initState() {
    super.initState();
    _prefillSignInDefaults();
  }

  void _prefillSignInDefaults() {
    if (_isAdmin) {
      _nameCtrl.clear();
      _emailOrPhoneCtrl.text = 'admin@ward12rwa.org';
    } else {
      _nameCtrl.clear();
      _emailOrPhoneCtrl.text = '+91 6238025057';
    }
  }

  void _switchMode(bool createMode) {
    if (_isCreateMode == createMode) return;
    setState(() {
      _isCreateMode = createMode;
      _errorMessage = null;
      _passwordCtrl.clear();
      _confirmPasswordCtrl.clear();
      if (createMode) {
        _nameCtrl.clear();
        _emailOrPhoneCtrl.clear();
      } else {
        _prefillSignInDefaults();
      }
    });
  }

  Future<void> _submit() async {
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final String? error;
    if (_isCreateMode) {
      error = await widget.repository.registerAccount(
        fullName: _nameCtrl.text,
        role: widget.initialRole,
        contact: _emailOrPhoneCtrl.text,
        wardLabel: _wardAddressCtrl.text,
        password: _passwordCtrl.text,
        confirmPassword: _confirmPasswordCtrl.text,
        volunteerPendingKyc: _isAdmin && _requireVolunteerKyc,
        kycSummary: _kycSummaryCtrl.text,
      );
    } else {
      error = await widget.repository.signInWithCredentials(
        role: widget.initialRole,
        identifier: _emailOrPhoneCtrl.text,
        password: _passwordCtrl.text,
      );
    }

    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      _errorMessage = error;
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailOrPhoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _wardAddressCtrl.dispose();
    _kycSummaryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final roleAccounts = widget.repository.accountsForRole(widget.initialRole);
    final accentColor =
        _isAdmin ? WeCareColors.terracottaDark : WeCareColors.calmIndigo;
    final cardDecoration = _isAdmin
        ? WeCareDecorations.coralCard()
        : WeCareDecorations.cobaltCard();

    return Scaffold(
      backgroundColor: WeCareColors.warmIvory,
      body: SafeArea(
        child: Column(
          children: [
            SeniorSubPageHeader(
              title: _isAdmin
                  ? 'Admin Portal (Volunteer & Ward RWA)'
                  : 'Family Member Account',
              onBackHome: () =>
                  widget.repository.setAuthStage(AuthEntryStage.welcome),
              speechService: widget.speechService,
              localeCode: widget.repository.localeCode,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Device Form Factor Badge
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Chip(
                        backgroundColor: _isAdmin
                            ? WeCareColors.terracottaSoftBg
                            : WeCareColors.indigoSoftBg,
                        avatar: Icon(
                          _isAdmin
                              ? Icons.desktop_windows_rounded
                              : Icons.smartphone_rounded,
                          color: accentColor,
                        ),
                        label: Text(
                          _isAdmin
                              ? 'Desktop App • Combined Volunteer & RWA Admin'
                              : 'Mobile App • Family Caregiver Portal',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: accentColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Sign In / Create Account Switcher
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 56),
                          child: ElevatedButton(
                            onPressed: () => _switchMode(false),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: !_isCreateMode
                                  ? accentColor
                                  : WeCareColors.cardWhite,
                              foregroundColor: !_isCreateMode
                                  ? Colors.white
                                  : WeCareColors.charcoalInk,
                              side: BorderSide(color: accentColor, width: 1.5),
                            ),
                            child: const Text('Sign In'),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 56),
                          child: ElevatedButton(
                            onPressed: () => _switchMode(true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isCreateMode
                                  ? accentColor
                                  : WeCareColors.cardWhite,
                              foregroundColor: _isCreateMode
                                  ? Colors.white
                                  : WeCareColors.charcoalInk,
                              side: BorderSide(color: accentColor, width: 1.5),
                            ),
                            child: const Text('Create Account'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Credential Form Card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: cardDecoration,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _isCreateMode
                                ? (_isAdmin
                                    ? 'Register New Admin / Volunteer Account'
                                    : 'Register New Family Caregiver')
                                : (_isAdmin
                                    ? 'Sign In to Admin Portal'
                                    : 'Sign In to Family Caregiver App'),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _isCreateMode
                                ? 'Create a password-protected account for your ward or family.'
                                : 'Enter your registered contact and password (seeded demo password: wecare123).',
                            style: const TextStyle(
                              fontSize: 15,
                              color: WeCareColors.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (_isCreateMode) ...[
                            TextField(
                              controller: _nameCtrl,
                              textCapitalization: TextCapitalization.words,
                              style: const TextStyle(fontSize: 18),
                              decoration: const InputDecoration(
                                labelText: 'Full Name',
                                hintText: 'e.g. Meera Nair',
                                prefixIcon: Icon(Icons.person_outline_rounded),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextField(
                            controller: _emailOrPhoneCtrl,
                            keyboardType: TextInputType.emailAddress,
                            style: const TextStyle(fontSize: 18),
                            decoration: InputDecoration(
                              labelText: _isAdmin
                                  ? 'Ward Admin / Volunteer Email'
                                  : 'Email or Mobile Number',
                              hintText: _isAdmin
                                  ? 'name@ward12rwa.org or 10-digit mobile'
                                  : 'you@example.com or +91 98XXXXXXXX',
                              prefixIcon:
                                  const Icon(Icons.alternate_email_rounded),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _passwordCtrl,
                            obscureText: _obscurePassword,
                            style: const TextStyle(fontSize: 18),
                            decoration: InputDecoration(
                              labelText: _isCreateMode
                                  ? 'Create Password (min. 6 characters)'
                                  : 'Password',
                              prefixIcon:
                                  const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                tooltip: _obscurePassword
                                    ? 'Show password'
                                    : 'Hide password',
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_rounded
                                      : Icons.visibility_off_rounded,
                                ),
                              ),
                            ),
                          ),
                          if (_isCreateMode) ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: _confirmPasswordCtrl,
                              obscureText: _obscureConfirmPassword,
                              style: const TextStyle(fontSize: 18),
                              decoration: InputDecoration(
                                labelText: 'Confirm Password',
                                prefixIcon:
                                    const Icon(Icons.lock_reset_rounded),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                    () => _obscureConfirmPassword =
                                        !_obscureConfirmPassword,
                                  ),
                                  tooltip: _obscureConfirmPassword
                                      ? 'Show confirm password'
                                      : 'Hide confirm password',
                                  icon: Icon(
                                    _obscureConfirmPassword
                                        ? Icons.visibility_rounded
                                        : Icons.visibility_off_rounded,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _wardAddressCtrl,
                              style: const TextStyle(fontSize: 18),
                              decoration: const InputDecoration(
                                labelText: 'Ward / Colony / City',
                                prefixIcon:
                                    Icon(Icons.location_on_outlined),
                              ),
                            ),
                          ],
                          if (_isAdmin && _isCreateMode) ...[
                            const SizedBox(height: 8),
                            SwitchListTile(
                              value: _requireVolunteerKyc,
                              onChanged: (v) =>
                                  setState(() => _requireVolunteerKyc = v),
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Volunteer Field Badge (Pending Ward 12 KYC)',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: const Text(
                                'Enable to require RWA Secretary approval before accepting senior escorts.',
                              ),
                            ),
                            if (_requireVolunteerKyc) ...[
                              TextField(
                                controller: _kycSummaryCtrl,
                                style: const TextStyle(fontSize: 18),
                                decoration: const InputDecoration(
                                  labelText: 'ID & Police Clearance Status',
                                  prefixIcon: Icon(Icons.badge_outlined),
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ],
                          if (_errorMessage != null) ...[
                            const SizedBox(height: 14),
                            Semantics(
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
                                        _errorMessage!,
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
                            ),
                          ],
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: _isSubmitting ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accentColor,
                            ),
                            icon: _isSubmitting
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(
                                    _isCreateMode
                                        ? Icons.person_add_rounded
                                        : Icons.login_rounded,
                                  ),
                            label: Text(
                              _isSubmitting
                                  ? 'Verifying...'
                                  : _isCreateMode
                                      ? (_isAdmin
                                          ? 'Create Admin Account & Open Desktop'
                                          : 'Create Family Account & Open App')
                                      : (_isAdmin
                                          ? 'Sign In to Desktop Admin'
                                          : 'Sign In to Family Mobile App'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    if (roleAccounts.isNotEmpty) ...[
                      Semantics(
                        header: true,
                        child: Text(
                          'Quick Demo Sign-In (${_isAdmin ? "Desktop Admin" : "Mobile Family"})',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...roleAccounts.map((acc) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                widget.repository.switchToAccount(acc),
                            icon: Icon(
                              _isAdmin
                                  ? Icons.admin_panel_settings_rounded
                                  : Icons.family_restroom_rounded,
                            ),
                            label: Text('${acc.fullName} (${acc.contact})'),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
