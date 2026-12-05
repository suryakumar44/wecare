import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/l10n/app_localizations.dart';
import 'package:wecare/ui/core/wecare_theme.dart';
import 'package:wecare/ui/core/wecare_widgets.dart';

/// Pillar 1: Daily medicines timeline, neighbour refill request, and Medical Card.
class MedicinesScreen extends StatelessWidget {
  const MedicinesScreen({
    super.key,
    required this.repository,
    required this.speechService,
  });

  final EcosystemRepository repository;
  final VoiceSpeechService speechService;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final card = repository.medicalCard;

    return Column(
      children: [
        SeniorSubPageHeader(
          title: l10n.tileMedicines,
          onBackHome: () => repository.setSeniorSubRoute(SeniorSubRoute.home),
          speechService: speechService,
          localeCode: repository.localeCode,
          readSummary:
              '${l10n.medsDueCount(repository.dueMedicinesCount)}. Blood group ${card.bloodGroup}, allergy ${card.allergies}.',
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: WeCareDecorations.calmCard(
                    color: WeCareColors.sageSoftBg,
                    borderColor: WeCareColors.deepSageAccessible,
                  ),
                  child: Row(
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
                            Text(
                              l10n.medsDueCount(repository.dueMedicinesCount),
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: WeCareColors.charcoalInk,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Offline Device Alarms: ${repository.scheduledOfflineAlarmsCount} active even without Wi-Fi',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: WeCareColors.deepSageAccessible,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: repository.medicines.isEmpty
                                      ? null
                                      : () => repository.triggerMedicineAlarmNow(
                                            repository.nextDueMedicine,
                                          ),
                                  icon: const Icon(Icons.alarm_rounded),
                                  label: const Text('Test Medicine Alarm Ring'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: repository.medicines.isEmpty
                                      ? null
                                      : () async {
                                          await repository
                                              .resetDailyMedicinesNow();
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Daily medicine intake refreshed for today.',
                                              ),
                                            ),
                                          );
                                        },
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Refresh Today'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                ...repository.medicines.map((med) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: WeCareColors.cardWhite,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: med.taken
                              ? WeCareColors.deepSageAccessible
                              : WeCareColors.warmBorder,
                          width: med.taken ? 2 : 1.5,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Chip(
                                backgroundColor: WeCareColors.surfaceSubtle,
                                label: Text(
                                  '${med.slotLabel} • ${med.frequency}',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                med.name,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            med.dosage,
                            style: const TextStyle(
                              fontSize: 17,
                              color: WeCareColors.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              Semantics(
                                button: true,
                                excludeSemantics: true,
                                label:
                                    '${med.name}: ${med.taken ? l10n.medTakenLabel : l10n.medTakeButton}',
                                child: ElevatedButton.icon(
                                  onPressed: () =>
                                      repository.toggleMedicineTaken(med.id),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: med.taken
                                        ? WeCareColors.sageSoftBg
                                        : WeCareColors.deepSageAccessible,
                                    foregroundColor: med.taken
                                        ? WeCareColors.deepSageAccessible
                                        : Colors.white,
                                  ),
                                  icon: Icon(
                                    med.taken
                                        ? Icons.check_circle_rounded
                                        : Icons.circle_outlined,
                                  ),
                                  label: Text(
                                    med.taken
                                        ? l10n.medTakenLabel
                                        : l10n.medTakeButton,
                                  ),
                                ),
                              ),
                              Semantics(
                                button: true,
                                excludeSemantics: true,
                                label:
                                    '${med.name}: ${med.refillRequested ? l10n.medRefillSent : l10n.medRefillButton}',
                                child: OutlinedButton(
                                  onPressed: med.refillRequested
                                      ? null
                                      : () => repository.requestMedicineRefill(
                                            med.id,
                                          ),
                                  child: Text(
                                    med.refillRequested
                                        ? l10n.medRefillSent
                                        : l10n.medRefillButton,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: WeCareColors.indigoSoftBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: WeCareColors.calmIndigo,
                      width: 2,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.myMedicalCard,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: WeCareColors.calmIndigo,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${card.seniorName} (${card.age} yrs) • Blood: ${card.bloodGroup}\n'
                        'Conditions: ${card.conditions}\n'
                        'Critical Allergy: ${card.allergies}\n'
                        'Address: ${card.address}\n'
                        'Emergency Kin: ${card.emergencyContactName}',
                        style: const TextStyle(
                          fontSize: 17,
                          height: 1.5,
                          color: WeCareColors.charcoalInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
