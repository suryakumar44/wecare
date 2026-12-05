import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/medical_report_ai_service.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/l10n/app_localizations.dart';
import 'package:wecare/ui/core/wecare_theme.dart';

/// Prominent speaker button that reads card content aloud via TTS.
class ReadAloudButton extends StatelessWidget {
  const ReadAloudButton({
    super.key,
    required this.textToRead,
    required this.speechService,
    required this.localeCode,
    this.compact = false,
  });

  final String textToRead;
  final VoiceSpeechService speechService;
  final String localeCode;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: speechService,
      builder: (context, _) {
        final speaking = speechService.isSpeaking;
        return OutlinedButton.icon(
          onPressed: () {
            if (speaking) {
              speechService.stopSpeaking();
            } else {
              speechService.speak(textToRead, localeCode: localeCode);
            }
          },
          style: OutlinedButton.styleFrom(
            minimumSize: Size(compact ? 56 : 120, 56),
            padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16),
            backgroundColor: speaking
                ? WeCareColors.calmIndigo
                : WeCareColors.cobaltPillBg,
            foregroundColor:
                speaking ? Colors.white : WeCareColors.calmIndigo,
            side: BorderSide(
              color: speaking
                  ? WeCareColors.calmIndigo
                  : WeCareColors.cobaltBorderTint,
              width: 1.5,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          icon: Icon(
            speaking ? Icons.stop_circle_rounded : Icons.volume_up_rounded,
            size: 24,
          ),
          label: Text(
            speaking ? 'Stop' : l10n.readAloud,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        );
      },
    );
  }
}

/// Calm Circular Medicine Ring (2/3) so seniors grasp daily progress at a glance.
class MedicineProgressRing extends StatelessWidget {
  const MedicineProgressRing({
    super.key,
    required this.taken,
    required this.total,
  });

  final int taken;
  final int total;

  @override
  Widget build(BuildContext context) {
    final progress = total <= 0 ? 0.0 : (taken / total).clamp(0.0, 1.0);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.45);
    final diameter = 72.0 * textScale;
    return Semantics(
      label: '$taken of $total medicines taken today',
      excludeSemantics: true,
      child: SizedBox(
        width: diameter,
        height: diameter,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: diameter,
              height: diameter,
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: 9,
                backgroundColor: WeCareColors.sageFixedMint,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  WeCareColors.deepSageAccessible,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$taken/$total',
                  style: WeCareTheme.monoStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: WeCareColors.deepSageAccessible,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tinted 52x52 icon medallion for crisp, non-clinical visual hierarchy.
class CalmIconMedallion extends StatelessWidget {
  const CalmIconMedallion({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.backgroundColor,
    this.size = 54,
  });

  final IconData icon;
  final Color iconColor;
  final Color backgroundColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(icon, color: iconColor, size: size * 0.56),
      ),
    );
  }
}

/// Warm initials avatar for family, neighbours, and volunteers.
class CalmAvatarBadge extends StatelessWidget {
  const CalmAvatarBadge({
    super.key,
    required this.initials,
    required this.backgroundColor,
    this.foregroundColor = Colors.white,
    this.radius = 22,
  });

  final String initials;
  final Color backgroundColor;
  final Color foregroundColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: backgroundColor,
        child: Text(
          initials,
          style: TextStyle(
            fontSize: radius * 0.72,
            fontWeight: FontWeight.w800,
            color: foregroundColor,
          ),
        ),
      ),
    );
  }
}

/// Visual QR graphic widget used in Family QR Handshake & UPI Practice.
class VisualQrPreviewCard extends StatelessWidget {
  const VisualQrPreviewCard({
    super.key,
    required this.codeLabel,
    this.paired = false,
  });

  final String codeLabel;
  final bool paired;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      excludeSemantics: true,
      label: paired
          ? 'Verified family pairing QR code $codeLabel'
          : 'Family pairing QR code $codeLabel',
      child: Container(
        constraints: const BoxConstraints(minWidth: 156, minHeight: 156),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: paired ? WeCareColors.sageSoftBg : WeCareColors.cardWhite,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: WeCareColors.deepSageAccessible,
            width: 2.5,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              paired ? Icons.verified_rounded : Icons.qr_code_2_rounded,
              size: 84,
              color: WeCareColors.deepSageAccessible,
            ),
            const SizedBox(height: 6),
            Text(
              codeLabel,
              style: WeCareTheme.monoStyle(
                fontSize: 15,
                color: WeCareColors.deepSageAccessible,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pinned Back to Home header for every Senior sub-screen (zero dead-ends).
class SeniorSubPageHeader extends StatelessWidget {
  const SeniorSubPageHeader({
    super.key,
    required this.title,
    required this.onBackHome,
    required this.speechService,
    required this.localeCode,
    this.readSummary,
  });

  final String title;
  final VoidCallback onBackHome;
  final VoiceSpeechService speechService;
  final String localeCode;
  final String? readSummary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      decoration: const BoxDecoration(
        color: WeCareColors.cardWhite,
        border: Border(
          bottom: BorderSide(color: WeCareColors.warmBorder, width: 1.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: onBackHome,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(120, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  backgroundColor: WeCareColors.surfaceSubtle,
                  foregroundColor: WeCareColors.charcoalInk,
                  elevation: 0,
                  side: const BorderSide(
                    color: WeCareColors.strongBorder,
                    width: 1.5,
                  ),
                ),
                icon: const Icon(Icons.arrow_back_rounded, size: 22),
                label: Text(l10n.backToHome),
              ),
              if (readSummary != null)
                ReadAloudButton(
                  textToRead: readSummary!,
                  speechService: speechService,
                  localeCode: localeCode,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        ],
      ),
    );
  }
}

/// Multilingual pill (`EN | हि | मल | तं`) keeping touch targets >= 56dp high.
class LanguageSwitchPill extends StatelessWidget {
  const LanguageSwitchPill({
    super.key,
    required this.currentLocale,
    required this.onSelected,
  });

  final String currentLocale;
  final ValueChanged<String> onSelected;

  static const _options = <(String code, String label, String fullName)>[
    ('en', 'EN', 'English'),
    ('hi', 'हि', 'Hindi'),
    ('ml', 'മല', 'Malayalam'),
    ('ta', 'த', 'Tamil'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: WeCareColors.cardWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WeCareColors.strongBorder, width: 1.5),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: _options.map((entry) {
          final isSelected = currentLocale == entry.$1;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: Semantics(
              button: true,
              selected: isSelected,
              excludeSemantics: true,
              label: 'Switch language to ${entry.$3}',
              child: InkWell(
                onTap: () => onSelected(entry.$1),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? WeCareColors.deepSageAccessible
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    entry.$2,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color:
                          isSelected ? Colors.white : WeCareColors.charcoalInk,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Opens the confirmation-guarded Simple vs Intermediate picker sheet.
Future<void> showSafeModePickerSheet({
  required BuildContext context,
  required EcosystemRepository repository,
}) async {
  final l10n = AppLocalizations.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: WeCareColors.warmIvory,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.chooseViewTitle,
                  style: Theme.of(ctx).textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: 8),
              if (repository.isModeLocked)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: WeCareColors.amberSoftBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: WeCareColors.amberBorder,
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      const ExcludeSemantics(
                        child: Icon(
                          Icons.lock_rounded,
                          color: WeCareColors.amberBorder,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.modeLockedNote,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: WeCareColors.charcoalInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                const Text(
                  'Nothing changes until you tap one of the options below.',
                  style: TextStyle(fontSize: 17, color: WeCareColors.inkMuted),
                ),
              const SizedBox(height: 16),
              _ModeChoiceCard(
                title: '${l10n.viewSimple} Mode (Voice-First)',
                subtitle: '1 zero-scroll screen with 4 giant buttons + Tom.',
                selected: repository.seniorViewMode == SeniorViewMode.simple,
                enabled: !repository.isModeLocked,
                onTap: () async {
                  await repository.setSeniorViewMode(SeniorViewMode.simple);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
              ),
              const SizedBox(height: 12),
              _ModeChoiceCard(
                title: '${l10n.viewIntermediate} Mode (Guided Cards)',
                subtitle:
                    'Living Day Note + visual cards (Medicines, Services, Coming Soon features).',
                selected:
                    repository.seniorViewMode == SeniorViewMode.intermediate,
                enabled: !repository.isModeLocked,
                onTap: () async {
                  await repository.setSeniorViewMode(
                    SeniorViewMode.intermediate,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(l10n.keepCurrentView),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _ModeChoiceCard extends StatelessWidget {
  const _ModeChoiceCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      excludeSemantics: true,
      label: '$title. $subtitle',
      child: InkWell(
        onTap: enabled ? onTap : null,
        focusColor: WeCareColors.calmIndigo.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(18),
      child: Opacity(
        opacity: enabled ? 1.0 : 0.65,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected
                ? WeCareColors.sageSoftBg
                : WeCareColors.cardWhite,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? WeCareColors.deepSageAccessible
                  : WeCareColors.strongBorder,
              width: selected ? 2.5 : 1.5,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected
                    ? WeCareColors.deepSageAccessible
                    : WeCareColors.inkMuted,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: WeCareColors.charcoalInk,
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
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

/// Wraps any target button/control so Voice Assistant "Find Button" can spotlight it.
class HighlightedControlWrapper extends StatelessWidget {
  const HighlightedControlWrapper({
    super.key,
    required this.controlId,
    required this.activeHighlightId,
    required this.child,
    this.radius = 22,
  });

  final String controlId;
  final String? activeHighlightId;
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final highlighted = activeHighlightId == controlId;
    if (!highlighted) return child;
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: WeCareColors.indigoSoftBg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: WeCareColors.calmIndigo,
          width: 3,
        ),
      ),
      child: child,
    );
  }
}

/// Circular floating trigger button that opens the Jose conversation & chat page.
class JoseCircularTriggerButton extends StatelessWidget {
  const JoseCircularTriggerButton({
    super.key,
    required this.onPressed,
  });

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: 'Talk to Tom, open voice assistant and chat',
      child: Tooltip(
        message: 'Talk to Tom',
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                WeCareColors.deepSage,
                WeCareColors.deepSageAccessible,
              ],
            ),
            border: Border.all(color: WeCareColors.cardWhite, width: 3.5),
            boxShadow: [
              BoxShadow(
                color: WeCareColors.deepSageAccessible.withValues(alpha: 0.34),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              onTap: onPressed,
              customBorder: const CircleBorder(),
              focusColor: Colors.white.withValues(alpha: 0.24),
              child: const SizedBox(
                width: 68,
                height: 68,
                child: Icon(
                  Icons.mic_rounded,
                  color: Colors.white,
                  size: 34,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Elderly-friendly live weather card using detected device location.
class WeatherSummaryCard extends StatelessWidget {
  const WeatherSummaryCard({
    super.key,
    required this.repository,
    this.onAskJoseWeather,
  });

  final EcosystemRepository repository;
  final VoidCallback? onAskJoseWeather;

  IconData _weatherIcon(WeatherReport report) {
    final code = report.weatherCode;
    if (code >= 95) return Icons.thunderstorm_rounded;
    if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) {
      return Icons.water_drop_rounded;
    }
    if (code == 45 || code == 48) return Icons.foggy;
    if (code >= 2 && code <= 3) return Icons.cloud_rounded;
    return report.isDay ? Icons.wb_sunny_rounded : Icons.nights_stay_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final report = repository.currentWeather;
    final loading = repository.isLoadingWeather;
    final isRainyOrStorm =
        report != null &&
        (report.weatherCode >= 51 || (report.rainChancePercent ?? 0) >= 50);

    final decoration =
        (report == null || isRainyOrStorm)
            ? WeCareDecorations.cobaltCard()
            : WeCareDecorations.goldenCard();
    final accentColor =
        (report == null || isRainyOrStorm)
            ? WeCareColors.calmIndigo
            : WeCareColors.amberBorder;
    final badgeBg =
        (report == null || isRainyOrStorm)
            ? WeCareColors.cobaltPillBg
            : const Color(0xFFFFE0A3);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: badgeBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  report == null
                      ? Icons.my_location_rounded
                      : _weatherIcon(report),
                  color: accentColor,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      report == null
                          ? 'Local Weather'
                          : '${report.temperatureRounded} • ${report.conditionLabel}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      loading
                          ? 'Detecting your location & weather...'
                          : report == null
                              ? (repository.weatherNote ??
                                  'Tap Detect Weather for local temperature & clothing tips.')
                              : '${report.locationLabel}${report.isDeviceGpsLocation ? ' (GPS)' : ''}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: WeCareColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (report != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _WeatherMetaChip(
                  label: 'Feels ${report.feelsLikeC.round()}°C',
                ),
                _WeatherMetaChip(
                  label: 'Humidity ${report.humidityPercent}%',
                ),
                if (report.rainChancePercent != null)
                  _WeatherMetaChip(
                    label: 'Rain ${report.rainChancePercent}%',
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              report.seniorAdvice,
              style: const TextStyle(
                fontSize: 16,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: WeCareColors.charcoalInk,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: OutlinedButton.icon(
                  onPressed: loading
                      ? null
                      : () => repository.refreshWeather(
                            requestPermission: true,
                          ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accentColor,
                    side: BorderSide(color: accentColor, width: 1.5),
                    backgroundColor: WeCareColors.cardWhite,
                  ),
                  icon: loading
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: accentColor,
                          ),
                        )
                      : const Icon(Icons.my_location_rounded, size: 22),
                  label: Text(
                    report == null ? 'Detect Weather' : 'Refresh Weather',
                  ),
                ),
              ),
              if (onAskJoseWeather != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: ElevatedButton.icon(
                    onPressed: onAskJoseWeather,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.mic_rounded, size: 22),
                    label: const Text('Ask Tom'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WeatherMetaChip extends StatelessWidget {
  const _WeatherMetaChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: WeCareColors.cardWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WeCareColors.warmBorder, width: 1.2),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: WeCareColors.charcoalInk,
        ),
      ),
    );
  }
}

/// Displays AI-generated daily workout, diet, hydration, and habit guidance
/// synced from the Family Member's uploaded medical report.
class ElderRoutineCard extends StatelessWidget {
  const ElderRoutineCard({
    super.key,
    required this.repository,
    required this.speechService,
    this.onReadWithJose,
  });

  final EcosystemRepository repository;
  final VoiceSpeechService speechService;
  final VoidCallback? onReadWithJose;

  @override
  Widget build(BuildContext context) {
    final routine = repository.elderCareRoutine;
    if (routine == null) {
      return const SizedBox.shrink();
    }

    // Read ONLY the recommendations in the selected language (no PDF filename/title).
    final recommendationsSpeech =
        MedicalReportAiService.buildRecommendationsOnlySpeech(
      routine,
      localeCode: repository.localeCode,
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: WeCareDecorations.emeraldCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: WeCareColors.sageFixedMint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.health_and_safety_rounded,
                  color: WeCareColors.deepSageAccessible,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Daily Health Routine (From Family)',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${routine.generatedByAi ? "AI Plan" : "Care Plan"} • ${routine.reportTitle}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: WeCareColors.deepSageAccessible,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (routine.clinicalSummary.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              routine.clinicalSummary,
              style: const TextStyle(
                fontSize: 16,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: WeCareColors.charcoalInk,
              ),
            ),
          ],
          const SizedBox(height: 12),
          _RoutineSectionBlock(
            icon: Icons.directions_walk_rounded,
            title: 'Gentle Workout & Movement',
            items: routine.workouts,
            accentColor: WeCareColors.deepSageAccessible,
          ),
          const SizedBox(height: 10),
          _RoutineSectionBlock(
            icon: Icons.restaurant_rounded,
            title: 'Food & Nutrition',
            items: routine.foodGuidance,
            accentColor: WeCareColors.terracottaDark,
          ),
          const SizedBox(height: 10),
          _RoutineSectionBlock(
            icon: Icons.water_drop_rounded,
            title: 'Water & Hydration',
            items: [routine.hydrationGoal],
            accentColor: WeCareColors.calmIndigo,
          ),
          if (routine.dailyHabits.isNotEmpty) ...[
            const SizedBox(height: 10),
            _RoutineSectionBlock(
              icon: Icons.schedule_rounded,
              title: 'Daily Habits',
              items: routine.dailyHabits,
              accentColor: WeCareColors.amberBorder,
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: WeCareColors.amberSoftBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: WeCareColors.amberBorderTint),
            ),
            child: Text(
              routine.cautionNote,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: WeCareColors.charcoalInk,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ReadAloudButton(
                textToRead: recommendationsSpeech,
                speechService: speechService,
                localeCode: repository.localeCode,
              ),
              if (onReadWithJose != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: ElevatedButton.icon(
                    onPressed: onReadWithJose,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WeCareColors.deepSageAccessible,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.record_voice_over_rounded, size: 22),
                    label: const Text('Read with Tom'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoutineSectionBlock extends StatelessWidget {
  const _RoutineSectionBlock({
    required this.icon,
    required this.title,
    required this.items,
    required this.accentColor,
  });

  final IconData icon;
  final String title;
  final List<String> items;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: WeCareColors.cardWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WeCareColors.warmBorder, width: 1.25),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: accentColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...items.map(
            (line) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• $line',
                style: const TextStyle(
                  fontSize: 15.5,
                  height: 1.35,
                  color: WeCareColors.charcoalInk,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
