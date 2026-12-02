import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/external_launch_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/ui/core/wecare_theme.dart';

/// Watches [sosRepository] and pops a high-contrast emergency SOS dialog on
/// Family or Admin views whenever Senior triggers SOS (countdown or active).
mixin SosPopupWatcherMixin<T extends StatefulWidget> on State<T> {
  EcosystemRepository get sosRepository;
  ExternalLaunchService get sosLaunchService;
  bool get isAdminSosView;

  int? _shownSosVersion;
  bool _isDialogOpen = false;
  bool _syncScheduled = false;
  BuildContext? _dialogCtx;

  @override
  void initState() {
    super.initState();
    sosRepository.addListener(_onRepositorySosUpdate);
    _schedulePopupSync();
  }

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    _schedulePopupSync();
  }

  @override
  void dispose() {
    sosRepository.removeListener(_onRepositorySosUpdate);
    super.dispose();
  }

  void _onRepositorySosUpdate() {
    _schedulePopupSync();
  }

  void _schedulePopupSync() {
    if (_syncScheduled || !mounted) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      _syncSosDialog();
    });
  }

  void _syncSosDialog() {
    if (!mounted) return;
    final phase = sosRepository.sosPhase;

    if (phase == SosPhase.idle) {
      if (_isDialogOpen && _dialogCtx != null && _dialogCtx!.mounted) {
        Navigator.of(_dialogCtx!).maybePop();
      }
      return;
    }

    if (_isDialogOpen || _shownSosVersion == sosRepository.sosAlertVersion) {
      return;
    }

    _shownSosVersion = sosRepository.sosAlertVersion;
    _isDialogOpen = true;

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        _dialogCtx = dialogContext;
        return EmergencySosAlertDialog(
          repository: sosRepository,
          launchService: sosLaunchService,
          isAdminPortal: isAdminSosView,
        );
      },
    ).whenComplete(() {
      _isDialogOpen = false;
      _dialogCtx = null;
    });
  }
}

/// Modal popup alert displayed to Family Member and Volunteer+RWA Admin views
/// the moment a Senior triggers SOS.
class EmergencySosAlertDialog extends StatelessWidget {
  const EmergencySosAlertDialog({
    super.key,
    required this.repository,
    required this.launchService,
    required this.isAdminPortal,
  });

  final EcosystemRepository repository;
  final ExternalLaunchService launchService;
  final bool isAdminPortal;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        final phase = repository.sosPhase;
        final isCountdown = phase == SosPhase.countdown;
        final card = repository.medicalCard;
        final primaryNbr = repository.primaryNeighbour;

        return Dialog(
          backgroundColor: WeCareColors.cardWhite,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(
              color: WeCareColors.sosCrimsonDark,
              width: 2.5,
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: WeCareColors.sosCrimsonDark,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.sos_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: WeCareColors.sosCrimsonDark,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    isCountdown
                                        ? '3s COUNTDOWN (${repository.sosSecondsRemaining}s)'
                                        : 'ACTIVE EMERGENCY SOS',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: WeCareColors.sosSoftBg,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: WeCareColors.sosCrimsonDark,
                                    ),
                                  ),
                                  child: Text(
                                    isAdminPortal
                                        ? 'Volunteer & RWA Desk'
                                        : 'Family Emergency Alert',
                                    style: const TextStyle(
                                      color: WeCareColors.sosCrimsonDark,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Semantics(
                              header: true,
                              child: Text(
                                isAdminPortal
                                    ? 'Ward 12 SOS Escalation: ${card.seniorName}'
                                    : 'URGENT SOS: ${card.seniorName} Needs Help!',
                                style: const TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  color: WeCareColors.sosCrimsonDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: WeCareColors.sosSoftBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: WeCareColors.sosCrimsonDark,
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isCountdown
                                ? '${card.seniorName} (${card.age} yrs) tapped NEED HELP NOW at ${repository.sosTriggeredAtLabel}. Full siren & WhatsApp cascade in ${repository.sosSecondsRemaining}s.'
                                : '${card.seniorName} (${card.age} yrs) has an ACTIVE SOS alert (triggered ${repository.sosTriggeredAtLabel}). Siren & Zero-App Neighbour dispatch engaged.',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: WeCareColors.charcoalInk,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Address: ${card.address}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: WeCareColors.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Linked Neighbour: ${primaryNbr.name} (${primaryNbr.distanceLabel}, ${primaryNbr.houseLabel})',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: WeCareColors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: WeCareColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: WeCareColors.calmIndigo,
                        width: 1.3,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Just-In-Time Medical Card (Unlocked During SOS)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: WeCareColors.calmIndigo,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Blood Group: ${card.bloodGroup}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Conditions: ${card.conditions}',
                          style: const TextStyle(fontSize: 14),
                        ),
                        Text(
                          'Allergies: ${card.allergies}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: WeCareColors.sosCrimsonDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (repository.sosRespondedByAdmin != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: WeCareColors.sageSoftBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: WeCareColors.deepSageAccessible,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.verified_user_rounded,
                            color: WeCareColors.deepSageAccessible,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Volunteer / RWA Dispatched: ${repository.sosRespondedByAdmin}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: WeCareColors.deepSageAccessible,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (isAdminPortal) ...[
                    ElevatedButton.icon(
                      onPressed: repository.sosRespondedByAdmin != null
                          ? null
                          : () {
                              repository.respondToSosAsAdmin(
                                repository.activeAccount.fullName,
                              );
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WeCareColors.calmIndigo,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 50),
                      ),
                      icon: const Icon(Icons.directions_run_rounded),
                      label: Text(
                        repository.sosRespondedByAdmin != null
                            ? 'Escort Assigned (${repository.sosRespondedByAdmin})'
                            : 'Dispatch Volunteer Escort Now',
                      ),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      onPressed: () {
                        launchService.callPhone(primaryNbr.phone);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WeCareColors.deepSageAccessible,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 50),
                      ),
                      icon: const Icon(Icons.call_rounded),
                      label: Text(
                        'Call Neighbour ${primaryNbr.name} (${primaryNbr.distanceLabel})',
                      ),
                    ),
                  ] else ...[
                    ElevatedButton.icon(
                      onPressed: () {
                        launchService.callPhone('+91 8281363016');
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WeCareColors.sosCrimsonDark,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 50),
                      ),
                      icon: const Icon(Icons.phone_in_talk_rounded),
                      label: Text('Call ${card.seniorName} Directly'),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      onPressed: () {
                        launchService.callPhone(primaryNbr.phone);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WeCareColors.deepSageAccessible,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 50),
                      ),
                      icon: const Icon(Icons.call_rounded),
                      label: Text(
                        'Call ${primaryNbr.name} (${primaryNbr.distanceLabel})',
                      ),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      onPressed: () {
                        repository.markNeighbourWhatsAppDispatched();
                        launchService.openWhatsApp(
                          phoneNumber: primaryNbr.phone,
                          message:
                              'URGENT SOS from ${card.seniorName} at ${card.address}. Please check immediately! — Family (${repository.activeAccount.fullName})',
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WeCareColors.whatsAppGreen,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 50),
                      ),
                      icon: const Icon(Icons.chat_rounded),
                      label: Text('WhatsApp ${primaryNbr.name} Immediately'),
                    ),
                  ],
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      launchService.callPhone('108');
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: WeCareColors.sosCrimsonDark,
                      side: const BorderSide(
                        color: WeCareColors.sosCrimsonDark,
                        width: 1.5,
                      ),
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    icon: const Icon(Icons.local_hospital_rounded),
                    label: const Text('Call 108 Ambulance / 112'),
                  ),
                  const SizedBox(height: 10),
                  if (repository.isSosAlarmRinging) ...[
                    ElevatedButton.icon(
                      onPressed: repository.silenceSosAlarm,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WeCareColors.amberBorder,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 48),
                      ),
                      icon: const Icon(Icons.volume_off_rounded),
                      label: const Text('Silence Family Alarm Ring'),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          child: const Text('Acknowledge'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            repository.resolveSos();
                            if (Navigator.of(context).canPop()) {
                              Navigator.of(context).pop();
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WeCareColors.deepSageAccessible,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 48),
                          ),
                          icon: const Icon(Icons.check_circle_rounded),
                          label: const Text('Mark Resolved'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
