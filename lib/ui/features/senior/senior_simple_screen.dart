import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/external_launch_service.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/l10n/app_localizations.dart';
import 'package:wecare/ui/core/wecare_theme.dart';
import 'package:wecare/ui/core/wecare_widgets.dart';

/// Zero-learning, single-screen Simple Mode with 4 giant Calm Craft elements.
class SeniorSimpleScreen extends StatelessWidget {
  const SeniorSimpleScreen({
    super.key,
    required this.repository,
    required this.speechService,
    required this.launchService,
    required this.onOpenJose,
    this.onRunJosePhrase,
    this.onReadRoutineWithJose,
    this.handsFreeWakeEnabled = true,
    this.onToggleHandsFreeWake,
  });

  final EcosystemRepository repository;
  final VoiceSpeechService speechService;
  final ExternalLaunchService launchService;
  final VoidCallback onOpenJose;
  final ValueChanged<String>? onRunJosePhrase;
  final VoidCallback? onReadRoutineWithJose;
  final bool handsFreeWakeEnabled;
  final VoidCallback? onToggleHandsFreeWake;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final nextMed = repository.nextDueMedicine;
    final allMedsDone = repository.dueMedicinesCount == 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (repository.highlightedControlId != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: WeCareColors.indigoSoftBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: WeCareColors.calmIndigo, width: 2),
              ),
              child: Row(
                children: [
                  const ExcludeSemantics(
                    child: Icon(
                      Icons.my_location_rounded,
                      color: WeCareColors.calmIndigo,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tom highlighted: ${repository.highlightedControlLabel ?? "Button"}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: WeCareColors.calmIndigo,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: repository.clearHighlightedControl,
                    child: const Text('Clear'),
                  ),
                ],
              ),
            ),

          // 1. GIANT SOS BANNER (Crimson strictly reserved for SOS, >=7:1 AAA)
          HighlightedControlWrapper(
            controlId: 'sos_button',
            activeHighlightId: repository.highlightedControlId,
            radius: 26,
            child: Semantics(
              button: true,
              excludeSemantics: true,
              label: '${l10n.sosBannerTitle}. ${l10n.sosBannerSubtitle}',
              child: InkWell(
                onTap: repository.triggerSosCountdown,
                focusColor: Colors.white.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(24),
              child: Container(
                constraints: const BoxConstraints(minHeight: 92),
                padding: const EdgeInsets.all(18),
                decoration: WeCareDecorations.crimsonSosBanner(),
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.45),
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.emergency_share_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.sosBannerTitle,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.sosBannerSubtitle,
                            style: const TextStyle(
                              fontSize: 16,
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
                      size: 32,
                    ),
                  ],
                ),
              ),
            ),
            ),
          ),
          const SizedBox(height: 14),

          // 2. TALK TO JOSE (AI COMPANION)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: WeCareDecorations.coralCard(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  button: true,
                  excludeSemantics: true,
                  label:
                      'Talk to Tom. Handles medicines, plumber, calls and daily chat by voice.',
                  child: InkWell(
                    onTap: onOpenJose,
                    focusColor: WeCareColors.calmIndigo.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(16),
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                WeCareColors.warmTerracotta,
                                WeCareColors.terracottaDark,
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: WeCareColors.terracottaDark
                                    .withValues(alpha: 0.24),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.mic_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Talk to Tom',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'Tap a quick request or open Tom voice & chat anytime',
                                style: TextStyle(
                                  fontSize: 16,
                                  color: WeCareColors.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _HandsFreeWakeStatusPill(
                  enabled: handsFreeWakeEnabled,
                  onTap: onToggleHandsFreeWake,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _QuickVoicePill(
                      label: '"Call Surya"',
                      icon: Icons.call_rounded,
                      onTap: () => onRunJosePhrase != null
                          ? onRunJosePhrase!('Call Surya')
                          : onOpenJose(),
                    ),
                    _QuickVoicePill(
                      label: '"Medicine schedule"',
                      icon: Icons.medication_rounded,
                      onTap: () => onRunJosePhrase != null
                          ? onRunJosePhrase!('What is my medicine schedule?')
                          : onOpenJose(),
                    ),
                    _QuickVoicePill(
                      label: '"My tap is leaking"',
                      icon: Icons.build_rounded,
                      onTap: () => onRunJosePhrase != null
                          ? onRunJosePhrase!(
                              'My kitchen tap is leaking, send a plumber')
                          : onOpenJose(),
                    ),
                    _QuickVoicePill(
                      label: '"How is the weather?"',
                      icon: Icons.wb_sunny_rounded,
                      onTap: () => onRunJosePhrase != null
                          ? onRunJosePhrase!(
                              'How is the weather right now? Should I take any precautions?')
                          : onOpenJose(),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 3. TODAY'S MEDICINE + CALL FAMILY SURYA
          Container(
            padding: const EdgeInsets.all(18),
            decoration: WeCareDecorations.emeraldCard(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    MedicineProgressRing(
                      taken: repository.takenMedicinesCount,
                      total: repository.medicines.length,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'TODAY\'S MEDICINE',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: WeCareColors.deepSageAccessible,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            allMedsDone
                                ? l10n.medsDueCount(0)
                                : 'Next: ${nextMed.slotLabel}',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            allMedsDone
                                ? 'All scheduled pills done for today.'
                                : '${nextMed.name} • ${nextMed.dosage}',
                            style: const TextStyle(
                              fontSize: 16,
                              color: WeCareColors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                HighlightedControlWrapper(
                  controlId: 'take_medicine_button',
                  activeHighlightId: repository.highlightedControlId,
                  radius: 20,
                  child: ElevatedButton.icon(
                    onPressed:
                        allMedsDone ? null : repository.markNextMedicineTaken,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 64),
                      backgroundColor: WeCareColors.deepSageAccessible,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: WeCareColors.sageFixedMint,
                      disabledForegroundColor: WeCareColors.deepSageAccessible,
                    ),
                    icon: const Icon(Icons.medication_rounded, size: 28),
                    label: Text(
                      allMedsDone
                          ? l10n.medsDueCount(0)
                          : '${l10n.medTakeButton} • ${nextMed.slotLabel}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                HighlightedControlWrapper(
                  controlId: 'call_meera_button',
                  activeHighlightId: repository.highlightedControlId,
                  radius: 20,
                  child: OutlinedButton.icon(
                    onPressed: () => launchService.callPhone(
                      repository.medicalCard.emergencyContactPhone,
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 60),
                      backgroundColor: WeCareColors.cobaltPillBg,
                      side: const BorderSide(
                        color: WeCareColors.cobaltBorderTint,
                        width: 1.5,
                      ),
                      foregroundColor: WeCareColors.calmIndigo,
                    ),
                    icon: const CalmAvatarBadge(
                      initials: 'S',
                      backgroundColor: WeCareColors.calmIndigo,
                      radius: 15,
                    ),
                    label: const Text('Call Family Surya'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 4. DAILY CHECK-IN ("I'M DOING GOOD TODAY")
          Container(
            padding: const EdgeInsets.all(18),
            decoration: repository.checkedInToday
                ? WeCareDecorations.emeraldCard()
                : WeCareDecorations.goldenCard(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: repository.checkedInToday
                            ? WeCareColors.sageFixedMint
                            : const Color(0xFFFFE0A3),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        repository.checkedInToday
                            ? Icons.check_circle_rounded
                            : Icons.wb_sunny_rounded,
                        color: repository.checkedInToday
                            ? WeCareColors.deepSageAccessible
                            : WeCareColors.amberBorder,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Daily Check-In',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                HighlightedControlWrapper(
                  controlId: 'check_in_button',
                  activeHighlightId: repository.highlightedControlId,
                  radius: 20,
                  child: ElevatedButton.icon(
                    onPressed: repository.logWellnessGood,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 62),
                      backgroundColor: repository.checkedInToday
                          ? WeCareColors.deepSageAccessible
                          : WeCareColors.cardWhite,
                      foregroundColor: repository.checkedInToday
                          ? Colors.white
                          : WeCareColors.deepSageAccessible,
                      side: const BorderSide(
                        color: WeCareColors.deepSageAccessible,
                        width: 2,
                      ),
                    ),
                    icon: Icon(
                      repository.checkedInToday
                          ? Icons.check_circle_rounded
                          : Icons.thumb_up_alt_rounded,
                      size: 26,
                    ),
                    label: Text(
                      repository.checkedInToday
                          ? l10n.imGoodDone
                          : l10n.imGoodButton,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _HandsFreeWakeStatusPill(
                  enabled: handsFreeWakeEnabled,
                  onTap: onToggleHandsFreeWake,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    HighlightedControlWrapper(
                      controlId: 'read_aloud_button',
                      activeHighlightId: repository.highlightedControlId,
                      radius: 18,
                      child: ReadAloudButton(
                        textToRead:
                            'Good morning ${repository.medicalCard.seniorName}. ${l10n.medsDueCount(repository.dueMedicinesCount)}. Tap the red SOS button if you need urgent help.',
                        speechService: speechService,
                        localeCode: repository.localeCode,
                      ),
                    ),
                    HighlightedControlWrapper(
                      controlId: 'extra_large_text_chip',
                      activeHighlightId: repository.highlightedControlId,
                      radius: 14,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: FilterChip(
                          selected: repository.extraLargeText,
                          selectedColor: WeCareColors.amberSoftBg,
                          backgroundColor: WeCareColors.cardWhite,
                          side: BorderSide(
                            color: repository.extraLargeText
                                ? WeCareColors.amberBorder
                                : WeCareColors.strongBorder,
                            width: 1.5,
                          ),
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                          onSelected: repository.setExtraLargeText,
                          label: const Text('Extra-Large Text'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 5. LOCAL WEATHER CARD (Device GPS + Open-Meteo + Jose Assessment)
          WeatherSummaryCard(
            repository: repository,
            onAskJoseWeather: () => onRunJosePhrase != null
                ? onRunJosePhrase!(
                    'How is the weather right now? Should I take any precautions?')
                : onOpenJose(),
          ),
          if (repository.elderCareRoutine != null) ...[
            const SizedBox(height: 14),
            ElderRoutineCard(
              repository: repository,
              speechService: speechService,
              onReadWithJose: onReadRoutineWithJose ?? onOpenJose,
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickVoicePill extends StatelessWidget {
  const _QuickVoicePill({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: 'Open Tom to say $label',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: ActionChip(
          onPressed: onTap,
          materialTapTargetSize: MaterialTapTargetSize.padded,
          backgroundColor: WeCareColors.coralPillBg,
          side: const BorderSide(
            color: WeCareColors.coralBorderTint,
            width: 1.25,
          ),
          avatar: Icon(icon, size: 18, color: WeCareColors.terracottaDark),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          label: Text(
            label,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Color(0xFF3A0B00),
            ),
          ),
        ),
      ),
    );
  }
}

class _HandsFreeWakeStatusPill extends StatelessWidget {
  const _HandsFreeWakeStatusPill({required this.enabled, this.onTap});

  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bgColor = enabled ? const Color(0xFFEAF6EE) : const Color(0xFFFFF4E0);
    final borderColor =
        enabled ? const Color(0xFF6DA883) : const Color(0xFFD6A85A);
    final fgColor = enabled ? const Color(0xFF0E3320) : const Color(0xFF3A2400);
    final label = enabled
        ? 'Hands-Free: Say "Hey Tom"'
        : 'Hands-Free Paused — Tap to Resume';
    final semanticsLabel = enabled
        ? 'Hands-free wake word active. Say Hey Tom anytime, or tap to pause.'
        : 'Hands-free wake word paused. Tap to resume listening for Hey Tom.';

    return Semantics(
      button: true,
      toggled: enabled,
      excludeSemantics: true,
      label: semanticsLabel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Material(
          color: bgColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: borderColor, width: 1.25),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    enabled
                        ? Icons.hearing_rounded
                        : Icons.hearing_disabled_rounded,
                    color: fgColor,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: fgColor,
                      ),
                    ),
                  ),
                  Icon(
                    enabled ? Icons.pause_circle_outline : Icons.play_circle_outline,
                    color: fgColor,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
