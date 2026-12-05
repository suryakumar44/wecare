import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/l10n/app_localizations.dart';
import 'package:wecare/ui/core/wecare_theme.dart';
import 'package:wecare/ui/core/wecare_widgets.dart';

/// Guided Visual UI for active seniors: Sunrise Living Day Hero + 4 Pillar Cards.
class SeniorIntermediateScreen extends StatelessWidget {
  const SeniorIntermediateScreen({
    super.key,
    required this.repository,
    required this.speechService,
    this.onAskJoseWeather,
    this.onReadRoutineWithJose,
  });

  final EcosystemRepository repository;
  final VoiceSpeechService speechService;
  final VoidCallback? onAskJoseWeather;
  final VoidCallback? onReadRoutineWithJose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final medsSummary = l10n.medsDueCount(repository.dueMedicinesCount);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // SOS Banner
          Semantics(
            button: true,
            excludeSemantics: true,
            label: '${l10n.sosBannerTitle}. ${l10n.sosBannerSubtitle}',
            child: InkWell(
              onTap: repository.triggerSosCountdown,
              borderRadius: BorderRadius.circular(22),
              child: Container(
                constraints: const BoxConstraints(minHeight: 80),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                decoration: WeCareDecorations.crimsonSosBanner(radius: 22),
                child: Row(
                  children: [
                    const Icon(
                      Icons.emergency_share_rounded,
                      color: Colors.white,
                      size: 32,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.sosBannerTitle,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            l10n.sosBannerSubtitle,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Sunrise Living Day Hero Card with Circular Medicine Ring
          Container(
            padding: const EdgeInsets.all(18),
            decoration: WeCareDecorations.sunriseHero(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const ExcludeSemantics(
                                child: Icon(
                                  Icons.wb_sunny_rounded,
                                  color: WeCareColors.terracottaDark,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'TODAY\'S CARE',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: WeCareColors.terracottaDark,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Semantics(
                            header: true,
                            child: Text(
                              '${l10n.goodMorning}, ${repository.medicalCard.seniorName}!',
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                    MedicineProgressRing(
                      taken: repository.takenMedicinesCount,
                      total: repository.medicines.length,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  medsSummary,
                  style: const TextStyle(
                    fontSize: 17,
                    color: WeCareColors.charcoalInk,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ReadAloudButton(
                      textToRead:
                          '${l10n.goodMorning}, ${repository.medicalCard.seniorName}! $medsSummary.',
                      speechService: speechService,
                      localeCode: repository.localeCode,
                    ),
                    ElevatedButton.icon(
                      onPressed: repository.logWellnessGood,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: repository.checkedInToday
                            ? WeCareColors.deepSageAccessible
                            : WeCareColors.cardWhite,
                        foregroundColor: repository.checkedInToday
                            ? Colors.white
                            : WeCareColors.deepSageAccessible,
                        side: const BorderSide(
                          color: WeCareColors.deepSageAccessible,
                          width: 1.75,
                        ),
                      ),
                      icon: const Icon(Icons.check_circle_rounded, size: 24),
                      label: Text(
                        repository.checkedInToday
                            ? l10n.imGoodDone
                            : l10n.imGoodButton,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          WeatherSummaryCard(
            repository: repository,
            onAskJoseWeather: onAskJoseWeather,
          ),
          if (repository.elderCareRoutine != null) ...[
            const SizedBox(height: 14),
            ElderRoutineCard(
              repository: repository,
              speechService: speechService,
              onReadWithJose: onReadRoutineWithJose,
            ),
          ],
          const SizedBox(height: 14),

          // 4 Oversized Pillar Cards with Warm Clarity Domain Gradients
          _PillarCard(
            title: l10n.tileMedicines,
            subtitle:
                '${l10n.tileMedicinesSub} (${repository.takenMedicinesCount}/${repository.medicines.length} taken)',
            icon: Icons.medication_rounded,
            accentColor: WeCareColors.deepSageAccessible,
            softBg: WeCareColors.sageFixedMint,
            decoration: WeCareDecorations.emeraldCard(),
            onTap: () => repository.setSeniorSubRoute(SeniorSubRoute.medicines),
          ),
          const SizedBox(height: 12),
          _PillarCard(
            title: l10n.tileServices,
            subtitle:
                'Zero-app Neighbour Call/WhatsApp • Fixed-Rate Plumber ₹150 • Child Pays',
            icon: Icons.handyman_rounded,
            accentColor: WeCareColors.terracottaDark,
            softBg: WeCareColors.coralPillBg,
            decoration: WeCareDecorations.coralCard(),
            onTap: () => repository.setSeniorSubRoute(SeniorSubRoute.services),
          ),
          const SizedBox(height: 12),
          _PillarCard(
            title: '${l10n.tileCommunity} — ${l10n.silverWisdomTitle}',
            subtitle: l10n.silverWisdomSub,
            icon: Icons.volunteer_activism_rounded,
            accentColor: WeCareColors.terracottaDark,
            softBg: WeCareColors.terracottaSoftBg,
            comingSoon: true,
          ),
          const SizedBox(height: 12),
          _PillarCard(
            title: l10n.tileSafety,
            subtitle: l10n.tileSafetySub,
            icon: Icons.verified_user_rounded,
            accentColor: WeCareColors.calmIndigo,
            softBg: WeCareColors.indigoSoftBg,
            comingSoon: true,
          ),
        ],
      ),
    );
  }
}

class _PillarCard extends StatelessWidget {
  const _PillarCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.softBg,
    this.decoration,
    this.onTap,
    this.comingSoon = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final Color softBg;
  final BoxDecoration? decoration;
  final VoidCallback? onTap;
  final bool comingSoon;

  @override
  Widget build(BuildContext context) {
    final effectiveAccent = comingSoon ? WeCareColors.inkMuted : accentColor;
    final effectiveSoftBg = comingSoon ? WeCareColors.surfaceSubtle : softBg;

    final cardContent = Container(
      constraints: const BoxConstraints(minHeight: 92),
      padding: const EdgeInsets.all(18),
      decoration: comingSoon
          ? WeCareDecorations.calmCard(
              color: WeCareColors.surfaceSubtle,
              borderColor: WeCareColors.strongBorder,
            )
          : (decoration ?? WeCareDecorations.calmCard()),
      child: Row(
        children: [
          CalmIconMedallion(
            icon: icon,
            iconColor: effectiveAccent,
            backgroundColor: effectiveSoftBg,
            size: 56,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: comingSoon
                            ? WeCareColors.inkMuted
                            : WeCareColors.charcoalInk,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 16,
                    color: WeCareColors.inkMuted,
                  ),
                ),
                if (comingSoon) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: WeCareColors.amberSoftBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: WeCareColors.amberBorder,
                        width: 1.25,
                      ),
                    ),
                    child: const Text(
                      'Coming Soon',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: WeCareColors.charcoalInk,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!comingSoon)
            Icon(Icons.arrow_forward_ios_rounded, color: accentColor)
          else
            const Icon(
              Icons.lock_clock_rounded,
              color: WeCareColors.inkMuted,
              size: 24,
            ),
        ],
      ),
    );

    if (comingSoon || onTap == null) {
      return Semantics(
        button: true,
        enabled: false,
        excludeSemantics: true,
        label: '$title. Coming soon. $subtitle',
        child: cardContent,
      );
    }

    return Semantics(
      button: true,
      excludeSemantics: true,
      label: '$title. $subtitle',
      child: InkWell(
        onTap: onTap,
        focusColor: WeCareColors.calmIndigo.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(24),
        child: cardContent,
      ),
    );
  }
}
