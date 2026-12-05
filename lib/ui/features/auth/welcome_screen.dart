import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/l10n/app_localizations.dart';
import 'package:wecare/ui/core/wecare_theme.dart';
import 'package:wecare/ui/core/wecare_widgets.dart';

/// Calm Craft Welcome Screen with language choice, Read Aloud, and clear paths.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    super.key,
    required this.repository,
    required this.speechService,
    required this.onOpenPresenterProfiles,
  });

  final EcosystemRepository repository;
  final VoiceSpeechService speechService;
  final VoidCallback onOpenPresenterProfiles;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: WeCareColors.warmIvory,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Language + Read Aloud Row
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  LanguageSwitchPill(
                    currentLocale: repository.localeCode,
                    onSelected: repository.setLocaleCode,
                  ),
                  ReadAloudButton(
                    textToRead:
                        'Welcome to WeCare, Age With Dignity. Independent at home, never alone. Tap Senior or Family Member to begin.',
                    speechService: speechService,
                    localeCode: repository.localeCode,
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Warm Sunrise Hero Card
              Container(
                padding: const EdgeInsets.all(24),
                decoration: WeCareDecorations.sunriseHero(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CalmIconMedallion(
                          icon: Icons.volunteer_activism_rounded,
                          iconColor: Colors.white,
                          backgroundColor: WeCareColors.deepSageAccessible,
                          size: 60,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  l10n.appTitle,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineLarge,
                                ),
                              ),
                              Text(
                                l10n.appTagline,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: WeCareColors.deepSageAccessible,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Independent at home.\nNever alone.',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Daily medicine alarms that work even without Wi-Fi, 1-tap help from nearby neighbours, and safe digital guidance.',
                      style: TextStyle(
                        fontSize: 17,
                        height: 1.48,
                        color: WeCareColors.charcoalInk,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              Text(
                'Who is using WeCare today?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),

              // Primary Card 1: Senior Account (Mobile App)
              _WelcomeRoleCard(
                title: 'I Am a Senior Citizen',
                subtitle:
                    'Mobile App • Zero passwords via Family QR, OTP or 4-digit PIN',
                icon: Icons.elderly_rounded,
                accentColor: WeCareColors.deepSageAccessible,
                softBg: WeCareColors.sageSoftBg,
                cardDecoration: WeCareDecorations.emeraldCard(),
                onTap: () => repository.setAuthStage(AuthEntryStage.seniorAuth),
              ),
              const SizedBox(height: 12),

              // Primary Card 2: Family Member Account (Mobile App)
              _WelcomeRoleCard(
                title: 'Family Member Account',
                subtitle:
                    'Mobile App • Wellness pulse, remote medicines & UPI bills',
                icon: Icons.family_restroom_rounded,
                accentColor: WeCareColors.calmIndigo,
                softBg: WeCareColors.indigoSoftBg,
                cardDecoration: WeCareDecorations.cobaltCard(),
                onTap: () => repository.setAuthStage(AuthEntryStage.familyAuth),
              ),
              const SizedBox(height: 12),

              // Primary Card 3: Combined Volunteer & RWA Admin (Desktop App)
              _WelcomeRoleCard(
                title: 'Admin Account (Volunteer & RWA)',
                subtitle:
                    'Desktop App • Volunteer escorts, KYC & Ward 12 oversight',
                icon: Icons.admin_panel_settings_rounded,
                accentColor: WeCareColors.terracottaDark,
                softBg: WeCareColors.terracottaSoftBg,
                cardDecoration: WeCareDecorations.coralCard(),
                onTap: () => repository.setAuthStage(AuthEntryStage.adminAuth),
              ),
              const SizedBox(height: 20),

              // Quick Account Switcher / Presenter Shortcut
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: WeCareColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: WeCareColors.warmBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      repository.isSupabaseConnected
                          ? 'Cloud Sync: Connected to Supabase ✓'
                          : '${repository.accounts.length} Ready Accounts • Offline Pill Alarms Ready',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: WeCareColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: onOpenPresenterProfiles,
                          icon: const Icon(Icons.bolt_rounded),
                          label: const Text('Accounts & QR'),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => repository.enterPresenterDemo(
                            role: AppRole.splitDemo,
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WeCareColors.calmIndigo,
                          ),
                          icon: const Icon(Icons.dashboard_rounded),
                          label: Text(l10n.roleSplitDemo),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WelcomeRoleCard extends StatelessWidget {
  const _WelcomeRoleCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.softBg,
    required this.cardDecoration,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final Color softBg;
  final BoxDecoration cardDecoration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: '$title. $subtitle',
      child: InkWell(
        onTap: onTap,
        focusColor: WeCareColors.calmIndigo.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(24),
        child: Container(
          constraints: const BoxConstraints(minHeight: 90),
          padding: const EdgeInsets.all(18),
          decoration: cardDecoration,
          child: Row(
            children: [
              CalmIconMedallion(
                icon: icon,
                iconColor: accentColor,
                backgroundColor: softBg,
                size: 56,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 16,
                        color: WeCareColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, color: accentColor),
            ],
          ),
        ),
      ),
    );
  }
}
