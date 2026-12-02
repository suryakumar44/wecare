import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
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
                : WeCareColors.indigoSoftBg,
            foregroundColor:
                speaking ? Colors.white : WeCareColors.calmIndigo,
            side: const BorderSide(color: WeCareColors.calmIndigo, width: 1.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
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
                strokeWidth: 8,
                backgroundColor: WeCareColors.warmBorder,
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
                subtitle: '1 zero-scroll screen with 4 giant buttons + Jose.',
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
      label: 'Talk to Jose, open voice assistant and chat',
      child: Tooltip(
        message: 'Talk to Jose',
        child: Material(
          color: WeCareColors.deepSageAccessible,
          shape: const CircleBorder(
            side: BorderSide(color: WeCareColors.cardWhite, width: 3),
          ),
          elevation: 6,
          shadowColor: WeCareColors.charcoalInk.withValues(alpha: 0.25),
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
    );
  }
}
