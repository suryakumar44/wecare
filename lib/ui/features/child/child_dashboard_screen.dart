import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/external_launch_service.dart';
import 'package:wecare/data/services/report_pdf_converter.dart';
import 'package:wecare/data/services/voice_intent_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/l10n/app_localizations.dart';
import 'package:wecare/ui/core/wecare_theme.dart';
import 'package:wecare/ui/features/auth/qr_handshake_sheet.dart';
import 'package:wecare/ui/widgets/emergency_sos_alert_dialog.dart';

/// Tier 2: Remote Child / Caregiver (Meera in Bengaluru) dashboard.
class ChildDashboardScreen extends StatefulWidget {
  const ChildDashboardScreen({
    super.key,
    required this.repository,
    required this.launchService,
  });

  final EcosystemRepository repository;
  final ExternalLaunchService launchService;

  @override
  State<ChildDashboardScreen> createState() => _ChildDashboardScreenState();
}

class _ChildDashboardScreenState extends State<ChildDashboardScreen>
    with SosPopupWatcherMixin<ChildDashboardScreen> {
  EcosystemRepository get repository => widget.repository;
  ExternalLaunchService get launchService => widget.launchService;

  Future<void> _showMedicalReportUploadDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _MedicalReportUploadDialog(repository: repository),
    );
  }

  @override
  EcosystemRepository get sosRepository => widget.repository;

  @override
  ExternalLaunchService get sosLaunchService => widget.launchService;

  @override
  bool get isAdminSosView => false;

  void _openSosPopupManually() {
    showDialog<void>(
      context: context,
      builder: (_) => EmergencySosAlertDialog(
        repository: repository,
        launchService: launchService,
        isAdminPortal: false,
      ),
    );
  }

  Future<void> _showGeminiKeyDialog(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => _GeminiKeyDialog(repository: repository),
    );
  }

  Future<void> _showAddNeighbourDialog(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => _AddNeighbourDialog(repository: repository),
    );
  }

  Future<void> _showAddMedicineDialog(
    BuildContext context, {
    MedicineItem? existing,
  }) async {
    await showDialog<String>(
      context: context,
      builder: (_) => _RemoteMedicineDialog(
        repository: repository,
        existingMedicine: existing,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sosActive = repository.sosPhase != SosPhase.idle;
    final unpaidBills = repository.unpaidChildBills;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: WeCareColors.cardWhite,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: WeCareColors.warmBorder, width: 1.5),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Remote Family Care — Surya (Bengaluru)',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Senior: ${repository.medicalCard.seniorName} (${repository.medicalCard.age}) • Green Park #14',
                      style: const TextStyle(
                        fontSize: 16,
                        color: WeCareColors.inkMuted,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () =>
                          launchService.callPhone('+91 8281363016'),
                      icon: const Icon(Icons.call_rounded),
                      label: const Text('Call Harry'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => showQrHandshakeAndProfileSheet(
                        context: context,
                        repository: repository,
                      ),
                      icon: const Icon(Icons.qr_code_2_rounded),
                      label: Text(l10n.qrHandshakeTitle),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (sosActive || repository.missedCheckInAlertActive) ...[
            Semantics(
              container: true,
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: sosActive
                      ? WeCareColors.sosSoftBg
                      : WeCareColors.amberSoftBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: sosActive
                        ? WeCareColors.sosCrimson
                        : WeCareColors.amberBorder,
                    width: 2.5,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        sosActive
                            ? (repository.sosPhase == SosPhase.countdown
                                  ? 'URGENT: Appa triggered SOS! (3s Countdown: ${repository.sosSecondsRemaining}s)'
                                  : 'URGENT: Appa triggered SOS!')
                            : 'Missed 10:30 AM Morning Check-In',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: sosActive
                              ? WeCareColors.sosCrimsonDark
                              : WeCareColors.charcoalInk,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      sosActive
                          ? 'Linked Neighbour ${repository.primaryNeighbour.name} alerted • Blood: ${repository.medicalCard.bloodGroup} • ${repository.medicalCard.address}'
                          : 'Linked Neighbour ${repository.primaryNeighbour.name} notified. Call or message directly if needed:',
                      style: const TextStyle(fontSize: 17),
                    ),
                    if (repository.sosRespondedByAdmin != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Ward 12 Volunteer / RWA Dispatched: ${repository.sosRespondedByAdmin}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: WeCareColors.deepSageAccessible,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => launchService.callPhone(
                            repository.primaryNeighbour.phone,
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WeCareColors.sosCrimsonDark,
                          ),
                          icon: const Icon(Icons.call_rounded),
                          label:
                              Text('Call ${repository.primaryNeighbour.name}'),
                        ),
                        ElevatedButton.icon(
                          onPressed: () {
                            repository.markNeighbourWhatsAppDispatched();
                            launchService.openWhatsApp(
                              phoneNumber: repository.primaryNeighbour.phone,
                              message:
                                  'Hi ${repository.primaryNeighbour.name}, this is Surya. Could you please check on ${repository.medicalCard.seniorName} at ${repository.medicalCard.address}?',
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WeCareColors.whatsAppGreen,
                          ),
                          icon: const Icon(Icons.chat_rounded),
                          label: const Text('WhatsApp Neighbour'),
                        ),
                        if (sosActive) ...[
                          if (repository.isSosAlarmRinging)
                            ElevatedButton.icon(
                              onPressed: repository.silenceSosAlarm,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: WeCareColors.amberBorder,
                              ),
                              icon: const Icon(Icons.volume_off_rounded),
                              label: const Text('Silence Alarm'),
                            ),
                          OutlinedButton.icon(
                            onPressed: _openSosPopupManually,
                            icon: const Icon(Icons.medical_information_rounded),
                            label: const Text('Open SOS Card'),
                          ),
                          ElevatedButton.icon(
                            onPressed: repository.resolveSos,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: WeCareColors.deepSageAccessible,
                            ),
                            icon: const Icon(Icons.check_circle_rounded),
                            label: const Text('Mark Resolved'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Appa's Care Pulse
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: WeCareColors.sageSoftBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: WeCareColors.deepSageAccessible,
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: const Text(
                    "Appa's Care Pulse Today",
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: WeCareColors.deepSageAccessible,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '• Status: ${repository.checkInTimeLabel}\n'
                  '• Mood: ${repository.mood.name.toUpperCase()}\n'
                  '• Medicines: ${repository.takenMedicinesCount} / ${repository.medicines.length} Taken\n'
                  '• Offline Pill Alarms: ${repository.scheduledOfflineAlarmsCount} scheduled on Appa\'s phone\n'
                  '• Silver Wisdom: Appa helped ${repository.gratitudeWall.length} neighbours this week!',
                  style: const TextStyle(
                    fontSize: 17,
                    height: 1.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _showAddMedicineDialog(context),
                      icon: const Icon(Icons.medication_liquid_rounded),
                      label: const Text('+ Add / Update Medicine Remotely'),
                    ),
                    OutlinedButton.icon(
                      onPressed: repository.medicines.isEmpty
                          ? null
                          : () async {
                              await repository.resetDailyMedicinesNow();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Refreshed daily medicine intake status for today.',
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Reset Today\'s Doses'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  "Appa's Medicines & Alarms (Synced to Senior)",
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: WeCareColors.charcoalInk,
                  ),
                ),
                const SizedBox(height: 8),
                if (repository.medicines.isEmpty)
                  const Text(
                    'No medicines scheduled yet. Tap above to add one for Appa.',
                    style: TextStyle(
                      fontSize: 15,
                      color: WeCareColors.inkMuted,
                    ),
                  )
                else
                  ...repository.medicines.map((med) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: WeCareColors.cardWhite,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: med.taken
                              ? WeCareColors.deepSageAccessible
                              : WeCareColors.warmBorder,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  med.name,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${med.slotLabel} • ${med.frequency}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: WeCareColors.deepSageAccessible,
                                  ),
                                ),
                                Text(
                                  '${med.dosage} • ${med.taken ? "Taken today ✓" : "Alarm active"}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: WeCareColors.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => _showAddMedicineDialog(
                                  context,
                                  existing: med,
                                ),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(88, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                icon: const Icon(Icons.edit_rounded, size: 18),
                                label: const Text('Edit'),
                              ),
                              const SizedBox(height: 6),
                              TextButton.icon(
                                onPressed: () async {
                                  await repository.removeMedicine(med.id);
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Removed ${med.name} from Appa\'s list & alarms.',
                                      ),
                                    ),
                                  );
                                },
                                style: TextButton.styleFrom(
                                  foregroundColor: WeCareColors.sosCrimsonDark,
                                  minimumSize: const Size(88, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                ),
                                label: const Text('Remove'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // AI Medical Report Upload & Personalized Routine Generator
          Container(
            padding: const EdgeInsets.all(18),
            decoration: WeCareDecorations.coralCard(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: const Text(
                    'AI Medical Report → Elder Daily Routine',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: WeCareColors.terracottaDark,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Upload Appa\'s medical report (PDF, JPG, PNG, TXT) or enter test highlights. AI builds personalized workout, food & water suggestions on the Elder home screen.',
                  style: TextStyle(
                    fontSize: 15.5,
                    color: WeCareColors.charcoalInk,
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 54),
                  child: ElevatedButton.icon(
                    onPressed: repository.isGeneratingRoutine
                        ? null
                        : () => _showMedicalReportUploadDialog(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WeCareColors.terracottaDark,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.auto_awesome_rounded),
                    label: const Text('Upload Medical Report (AI)'),
                  ),
                ),
                if (repository.routineStatusMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    repository.routineStatusMessage!,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: WeCareColors.deepSageAccessible,
                    ),
                  ),
                ],
                if (repository.elderCareRoutine != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: WeCareColors.cardWhite,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: WeCareColors.warmBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Published on Elder Screen: ${repository.elderCareRoutine!.reportTitle}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: WeCareColors.deepSageAccessible,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: repository.clearElderRoutine,
                              child: const Text('Clear'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${repository.elderCareRoutine!.clinicalSummary}\n'
                          '• Workout: ${repository.elderCareRoutine!.workouts.first}\n'
                          '• Food: ${repository.elderCareRoutine!.foodGuidance.first}\n'
                          '• Water: ${repository.elderCareRoutine!.hydrationGoal}',
                          style: const TextStyle(fontSize: 15, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Parent Screen Comfort & Mode Lock
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: WeCareColors.cardWhite,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: WeCareColors.warmBorder, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: const Text(
                    'Parent Screen Comfort (Remote Control)',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: ChoiceChip(
                        selected:
                            repository.seniorViewMode == SeniorViewMode.simple,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (_) => repository.setSeniorViewMode(
                          SeniorViewMode.simple,
                          bypassLock: true,
                        ),
                        label: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            'Simple Mode (4 Giant Buttons)',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: ChoiceChip(
                        selected: repository.seniorViewMode ==
                            SeniorViewMode.intermediate,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (_) => repository.setSeniorViewMode(
                          SeniorViewMode.intermediate,
                          bypassLock: true,
                        ),
                        label: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            'Intermediate Mode (All Cards)',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  value: repository.isModeLocked,
                  onChanged: repository.setModeLocked,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Lock Screen Mode (Prevent Accidental Switch)',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Family Pays Remotely
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: WeCareColors.indigoSoftBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: WeCareColors.calmIndigo, width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: const Text(
                    'Family Pays Remotely (Zero Cash at Door)',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: WeCareColors.calmIndigo,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (unpaidBills.isEmpty)
                  const Text(
                    'All verified RWA bills are settled! ✓',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  )
                else
                  ...unpaidBills.map((bill) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: WeCareColors.cardWhite,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${bill.partnerName} — ${bill.title}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Fixed Fee: ₹${bill.feeInr} • ${bill.statusLabel}',
                              style: const TextStyle(fontSize: 16),
                            ),
                            const SizedBox(height: 10),
                            Semantics(
                              button: true,
                              excludeSemantics: true,
                              label:
                                  'Pay ₹${bill.feeInr} for ${bill.partnerName} ${bill.title} safely via UPI',
                              child: ElevatedButton.icon(
                                onPressed: () =>
                                    repository.payServiceRemotely(bill.id),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: WeCareColors.calmIndigo,
                                ),
                                icon: const Icon(Icons.verified_user_rounded),
                                label:
                                    Text('Pay ₹${bill.feeInr} Safely via UPI'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Linked Nearest Neighbours (Zero App Needed)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: WeCareColors.cardWhite,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: WeCareColors.warmBorder, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.linkedNeighboursTitle,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.zeroAppNote,
                  style: const TextStyle(
                    fontSize: 16,
                    color: WeCareColors.inkMuted,
                  ),
                ),
                const SizedBox(height: 10),
                ...repository.linkedNeighbours.map((nbr) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundColor: WeCareColors.terracottaSoftBg,
                      child: Icon(
                        Icons.person_pin_circle_rounded,
                        color: WeCareColors.terracottaDark,
                      ),
                    ),
                    title: Text(
                      '${nbr.name} (${nbr.distanceLabel})',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '${nbr.phone} • ${nbr.houseLabel}',
                      style: const TextStyle(fontSize: 16),
                    ),
                  );
                }),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _showAddNeighbourDialog(context),
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('+ Add Neighbour Phone Number'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Recent Scam Alerts
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: WeCareColors.cardWhite,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: WeCareColors.warmBorder, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Recent Scam Shield Alerts',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                ...repository.scamAlertLog.take(3).map(
                      (entry) => Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '• $entry',
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Voice Mitr AI Setup (Hidden cleanly in Family view)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: WeCareColors.cardWhite,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: WeCareColors.warmBorder, width: 1.5),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ExcludeSemantics(
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        color: WeCareColors.terracottaDark,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: const Text(
                              'Voice Mitr AI Companion',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            repository.geminiApiKey.isEmpty
                                ? 'Mode: Warm Offline Friend (No key needed)'
                                : 'Mode: ${repository.aiProvider.displayName} Active',
                            style: const TextStyle(
                              fontSize: 15,
                              color: WeCareColors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                OutlinedButton(
                  onPressed: () => _showGeminiKeyDialog(context),
                  child: Text(
                    repository.geminiApiKey.isEmpty ? 'Add Free Key' : 'Edit Key',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GeminiKeyDialog extends StatefulWidget {
  const _GeminiKeyDialog({required this.repository});

  final EcosystemRepository repository;

  @override
  State<_GeminiKeyDialog> createState() => _GeminiKeyDialogState();
}

class _GeminiKeyDialogState extends State<_GeminiKeyDialog> {
  late final TextEditingController _keyCtrl;
  late VoiceAiProvider _selectedProvider;
  String? _testStatus;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    _keyCtrl = TextEditingController(text: widget.repository.geminiApiKey);
    _selectedProvider = widget.repository.aiProvider;
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _testStatus = 'Testing ${_selectedProvider.shortLabel}...';
    });
    final probe = VoiceIntentService(
      apiKey: _keyCtrl.text.trim(),
      provider: _selectedProvider,
    );
    final result = await probe.testConnection();
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testStatus = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Hands-Free Voice AI Provider'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Choose your free AI brain (Gemini 2.5 Flash recommended for Indian languages, Groq for ultra-fast replies, or Hugging Face open-source Qwen 2.5):',
              style: TextStyle(fontSize: 15),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: VoiceAiProvider.values.map((p) {
                return ChoiceChip(
                  selected: _selectedProvider == p,
                  onSelected: (_) => setState(() => _selectedProvider = p),
                  label: Text(p.shortLabel),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _keyCtrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: switch (_selectedProvider) {
                  VoiceAiProvider.gemini => 'Gemini API Key (AIza...)',
                  VoiceAiProvider.groq => 'Groq API Key (gsk_...)',
                  VoiceAiProvider.huggingFace => 'Hugging Face Token (hf_...)',
                },
                hintText: 'Optional — stored locally on device',
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _testing ? null : _testConnection,
              icon: const Icon(Icons.bolt_rounded),
              label: Text(_testing ? 'Testing...' : 'Test AI Connection'),
            ),
            if (_testStatus != null) ...[
              const SizedBox(height: 8),
              Text(
                _testStatus!,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: WeCareColors.deepSageAccessible,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await widget.repository.setGeminiApiKey('');
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Use Offline Mode'),
        ),
        ElevatedButton(
          onPressed: () async {
            await widget.repository.setAiProvider(_selectedProvider);
            await widget.repository.setGeminiApiKey(_keyCtrl.text);
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Save & Activate'),
        ),
      ],
    );
  }
}

class _AddNeighbourDialog extends StatefulWidget {
  const _AddNeighbourDialog({required this.repository});

  final EcosystemRepository repository;

  @override
  State<_AddNeighbourDialog> createState() => _AddNeighbourDialogState();
}

class _AddNeighbourDialogState extends State<_AddNeighbourDialog> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _houseCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _houseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Link Nearest Neighbour (No App Needed)'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Neighbour Name'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Mobile Number'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _houseCtrl,
            decoration: const InputDecoration(labelText: 'House / Flat #'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            if (_nameCtrl.text.trim().isNotEmpty &&
                _phoneCtrl.text.trim().isNotEmpty) {
              widget.repository.addLinkedNeighbour(
                name: _nameCtrl.text.trim(),
                phone: _phoneCtrl.text.trim(),
                houseLabel: _houseCtrl.text.trim().isEmpty
                    ? 'Nearby'
                    : _houseCtrl.text.trim(),
              );
            }
            Navigator.of(context).pop();
          },
          child: const Text('Save Number'),
        ),
      ],
    );
  }
}

class _RemoteMedicineDialog extends StatefulWidget {
  const _RemoteMedicineDialog({
    required this.repository,
    this.existingMedicine,
  });

  final EcosystemRepository repository;
  final MedicineItem? existingMedicine;

  @override
  State<_RemoteMedicineDialog> createState() => _RemoteMedicineDialogState();
}

class _RemoteMedicineDialogState extends State<_RemoteMedicineDialog> {
  static const List<String> _frequencyOptions = <String>[
    'Once daily',
    'Twice daily',
    'Three times daily',
    'Before sleep',
    'Weekly',
  ];

  late final TextEditingController _nameCtrl;
  late final TextEditingController _dosageCtrl;
  late final TextEditingController _slotCtrl;
  late int _hour24;
  late int _minute;
  late String _frequency;
  String? _validationError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingMedicine;
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _dosageCtrl = TextEditingController(
      text: existing?.dosage ?? '1 Tablet • After Food',
    );
    _slotCtrl = TextEditingController(text: existing?.slotLabel ?? '2:00 PM');
    _hour24 = existing?.hour24 ?? 14;
    _minute = existing?.minute ?? 0;
    _frequency = existing?.frequency ?? 'Once daily';
    if (!_frequencyOptions.contains(_frequency)) {
      _frequency = _frequencyOptions.first;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _dosageCtrl.dispose();
    _slotCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _hour24, minute: _minute),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _hour24 = picked.hour;
      _minute = picked.minute;
      _slotCtrl.text = picked.format(context).replaceAll('\u202F', ' ');
    });
  }

  void _syncClockFromText(String raw) {
    final parsed = EcosystemRepository.parseSlotTime(raw);
    _hour24 = parsed.hour24;
    _minute = parsed.minute;
  }

  Future<void> _saveAndSync() async {
    if (_saving) return;
    final cleanName = _nameCtrl.text.trim();
    if (cleanName.isEmpty) {
      setState(() {
        _validationError = 'Please enter a medicine name first.';
      });
      return;
    }
    setState(() {
      _validationError = null;
      _saving = true;
    });
    _syncClockFromText(_slotCtrl.text);
    final statusMsg = await widget.repository.addOrUpdateMedicine(
      existingId: widget.existingMedicine?.id,
      name: cleanName,
      dosage: _dosageCtrl.text,
      slotLabel: _slotCtrl.text.replaceAll('\u202F', ' ').trim(),
      hour24: _hour24,
      minute: _minute,
      frequency: _frequency,
    );
    if (!mounted) return;
    Navigator.of(context).pop(statusMsg);
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingMedicine != null;
    return AlertDialog(
      title: Text(
        isEditing
            ? 'Edit Medicine & Alarm Schedule'
            : 'Add / Update Parent Medicine',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameCtrl,
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
              decoration: InputDecoration(
                labelText: 'Medicine Name',
                errorText: _validationError,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _dosageCtrl,
              decoration: const InputDecoration(labelText: 'Dosage & Note'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _slotCtrl,
                    onChanged: _syncClockFromText,
                    decoration: const InputDecoration(
                      labelText: 'Alarm Time (e.g. 2:00 PM)',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _pickTime,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  icon: const Icon(Icons.access_time_rounded),
                  label: const Text('Pick Time'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Frequency',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _frequencyOptions.map((freq) {
                return ChoiceChip(
                  selected: _frequency == freq,
                  onSelected: _saving
                      ? null
                      : (_) => setState(() => _frequency = freq),
                  label: Text(freq),
                );
              }).toList(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _saveAndSync,
          child: Text(_saving ? 'Saving...' : 'Save & Sync Alarm'),
        ),
      ],
    );
  }
}

class _MedicalReportUploadDialog extends StatefulWidget {
  const _MedicalReportUploadDialog({required this.repository});

  final EcosystemRepository repository;

  @override
  State<_MedicalReportUploadDialog> createState() =>
      _MedicalReportUploadDialogState();
}

class _MedicalReportUploadDialogState
    extends State<_MedicalReportUploadDialog> {
  final TextEditingController _notesCtrl = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();
  Uint8List? _fileBytes;
  String? _fileName;
  bool _wasConvertedToPdf = false;
  bool _converting = false;
  String? _error;
  bool _analyzing = false;

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _setAndConvertToPdf({
    required Uint8List rawBytes,
    required String rawName,
  }) async {
    setState(() {
      _converting = true;
      _error = null;
    });
    try {
      final converted = await ReportPdfConverter.ensurePdf(
        bytes: rawBytes,
        fileName: rawName,
      );
      if (!mounted) return;
      setState(() {
        _fileBytes = converted.pdfBytes;
        _fileName = converted.pdfFileName;
        _wasConvertedToPdf = converted.wasConverted;
        _converting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _converting = false;
        _error = 'Could not convert file to PDF: $e';
      });
    }
  }

  Future<void> _pickFromCameraOrGallery(ImageSource source) async {
    try {
      final XFile? photo = await _imagePicker.pickImage(
        source: source,
        imageQuality: 88,
      );
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      await _setAndConvertToPdf(
        rawBytes: bytes,
        rawName: photo.name.isNotEmpty ? photo.name : 'camera_report.jpg',
      );
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error =
            source == ImageSource.camera
                ? 'Camera unavailable or permission denied: $e'
                : 'Could not load photo from gallery: $e',
      );
    }
  }

  Future<void> _pickAnyFile() async {
    try {
      final picked = await FilePicker.pickFiles(
        dialogTitle: 'Select Medical Report (Any Format)',
        type: FileType.any,
      );
      if (picked.isEmpty) return;
      final file = picked.first;
      final bytes = await file.xFile.readAsBytes();
      await _setAndConvertToPdf(rawBytes: bytes, rawName: file.name);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not read selected file: $e');
    }
  }

  Future<void> _analyzeAndSave() async {
    final notes = _notesCtrl.text.trim();
    if (_fileBytes == null && notes.isEmpty) {
      setState(
        () => _error =
            'Please capture/upload a medical report or type the lab notes.',
      );
      return;
    }
    setState(() {
      _analyzing = true;
      _error = null;
    });

    await widget.repository.analyzeMedicalReportAndPublishRoutine(
      reportNotes: notes,
      fileBytes: _fileBytes,
      fileName: _fileName,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final busy = _analyzing || _converting;
    return AlertDialog(
      title: const Text('Upload Medical Report for AI'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Take a camera photo, pick from Photos, or choose any file format. WeCare converts it to a PDF inside the app and generates elder routines.',
              style: TextStyle(fontSize: 15),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => _pickFromCameraOrGallery(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_rounded),
                  label: const Text('Camera'),
                ),
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => _pickFromCameraOrGallery(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_rounded),
                  label: const Text('Photos'),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : _pickAnyFile,
                  icon: const Icon(Icons.upload_file_rounded),
                  label: const Text('Any File'),
                ),
              ],
            ),
            if (_converting) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
              const SizedBox(height: 4),
              const Text(
                'Converting uploaded report to PDF...',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ] else if (_fileName != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: WeCareColors.sageSoftBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: WeCareColors.deepSageAccessible),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.picture_as_pdf_rounded,
                      color: WeCareColors.deepSageAccessible,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _wasConvertedToPdf
                            ? 'Converted to PDF: $_fileName (${(_fileBytes!.length / 1024).ceil()} KB)'
                            : 'Ready PDF: $_fileName',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: WeCareColors.deepSageAccessible,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _notesCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Report Findings / Doctor Notes',
                hintText:
                    'e.g. Fasting blood sugar 155 mg/dL, BP 140/90, mild knee stiffness',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  color: WeCareColors.sosCrimsonDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          onPressed: busy ? null : _analyzeAndSave,
          icon: const Icon(Icons.auto_awesome_rounded),
          label: Text(
            _analyzing
                ? 'Analyzing...'
                : 'Analyze Report & Publish to Elder',
          ),
        ),
      ],
    );
  }
}
