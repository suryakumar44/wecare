import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/ui/core/wecare_theme.dart';
import 'package:wecare/ui/core/wecare_widgets.dart';

/// Unified Sign In & Create Account flow for:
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

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _emailOrPhoneCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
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
    if (_isAdmin) {
      _nameCtrl.text = 'Suresh Nair & Aarav Sharma';
      _emailOrPhoneCtrl.text = 'admin@ward12rwa.org';
    } else {
      _nameCtrl.text = 'Surya';
      _emailOrPhoneCtrl.text = '+91 6238025057';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailOrPhoneCtrl.dispose();
    _passwordCtrl.dispose();
    _wardAddressCtrl.dispose();
    _kycSummaryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final roleAccounts = widget.repository.accountsForRole(widget.initialRole);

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
                            ? WeCareColors.indigoSoftBg
                            : WeCareColors.sageSoftBg,
                        avatar: Icon(
                          _isAdmin
                              ? Icons.desktop_windows_rounded
                              : Icons.smartphone_rounded,
                          color: _isAdmin
                              ? WeCareColors.calmIndigo
                              : WeCareColors.deepSageAccessible,
                        ),
                        label: Text(
                          _isAdmin
                              ? 'Desktop App • Combined Volunteer & RWA Admin'
                              : 'Mobile App • Family Caregiver Portal',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: _isAdmin
                                ? WeCareColors.calmIndigo
                                : WeCareColors.deepSageAccessible,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ElevatedButton(
                          onPressed: () => setState(() => _isCreateMode = false),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: !_isCreateMode
                                ? WeCareColors.calmIndigo
                                : WeCareColors.cardWhite,
                            foregroundColor: !_isCreateMode
                                ? Colors.white
                                : WeCareColors.charcoalInk,
                            side: const BorderSide(
                              color: WeCareColors.calmIndigo,
                            ),
                          ),
                          child: const Text('Sign In'),
                        ),
                        ElevatedButton(
                          onPressed: () => setState(() => _isCreateMode = true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _isCreateMode
                                ? WeCareColors.calmIndigo
                                : WeCareColors.cardWhite,
                            foregroundColor: _isCreateMode
                                ? Colors.white
                                : WeCareColors.charcoalInk,
                            side: const BorderSide(
                              color: WeCareColors.calmIndigo,
                            ),
                          ),
                          child: const Text('Create Account'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: WeCareDecorations.calmCard(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_isCreateMode) ...[
                            TextField(
                              controller: _nameCtrl,
                              style: const TextStyle(fontSize: 18),
                              decoration: const InputDecoration(
                                labelText: 'Full Name',
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextField(
                            controller: _emailOrPhoneCtrl,
                            style: const TextStyle(fontSize: 18),
                            decoration: InputDecoration(
                              labelText: _isAdmin
                                  ? 'Ward Admin / Volunteer Email'
                                  : 'Email or Mobile Number',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _passwordCtrl,
                            obscureText: true,
                            style: const TextStyle(fontSize: 18),
                            decoration: InputDecoration(
                              labelText: _isCreateMode
                                  ? 'Create Password (Optional for Demo)'
                                  : 'Password / Passcode (Optional in Demo)',
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (_isCreateMode) ...[
                            TextField(
                              controller: _wardAddressCtrl,
                              style: const TextStyle(fontSize: 18),
                              decoration: const InputDecoration(
                                labelText: 'Ward / Colony / City',
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (_isAdmin && _isCreateMode) ...[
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
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                          ],
                          ElevatedButton.icon(
                            onPressed: () async {
                              if (_isAdmin &&
                                  _isCreateMode &&
                                  _requireVolunteerKyc) {
                                await widget.repository.registerVolunteerWithKyc(
                                  name: _nameCtrl.text,
                                  addressLabel: _wardAddressCtrl.text,
                                  verificationSummary: _kycSummaryCtrl.text,
                                );
                              } else if (_isCreateMode) {
                                await widget.repository.createAccount(
                                  fullName: _nameCtrl.text,
                                  role: widget.initialRole,
                                  contact: _emailOrPhoneCtrl.text,
                                  wardLabel: _wardAddressCtrl.text,
                                  password: _passwordCtrl.text,
                                );
                              } else {
                                await widget.repository.signInRole(
                                  role: widget.initialRole,
                                  email: _emailOrPhoneCtrl.text,
                                  password: _passwordCtrl.text,
                                );
                              }
                            },
                            icon: Icon(
                              _isCreateMode
                                  ? Icons.person_add_rounded
                                  : Icons.login_rounded,
                            ),
                            label: Text(
                              _isCreateMode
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
                    const SizedBox(height: 16),

                    if (roleAccounts.isNotEmpty) ...[
                      Semantics(
                        header: true,
                        child: Text(
                          'Ready Accounts (${_isAdmin ? "Desktop Admin" : "Mobile Family"})',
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
