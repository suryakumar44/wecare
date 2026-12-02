import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/external_launch_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/ui/core/wecare_theme.dart';

/// Live Ecosystem Split View showing Senior, Child, Zero-App Linked Neighbour,
/// and Ward 12 RWA + Youth Volunteer reacting simultaneously in real time.
class LiveSplitViewScreen extends StatelessWidget {
  const LiveSplitViewScreen({
    super.key,
    required this.repository,
    required this.launchService,
  });

  final EcosystemRepository repository;
  final ExternalLaunchService launchService;

  @override
  Widget build(BuildContext context) {
    final sosActive = repository.sosPhase != SosPhase.idle;
    final plumber = repository.partners.firstWhere(
      (p) => p.id == 'partner_plumber',
      orElse: () => repository.partners.first,
    );
    final unpaid = repository.unpaidChildBills;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Simulation Bar
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: WeCareColors.cardWhite,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: WeCareColors.warmBorder, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Live Ecosystem Split View (All Roles Synced Live)',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ElevatedButton.icon(
                      onPressed: sosActive
                          ? repository.resolveSos
                          : repository.dispatchSosNow,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: sosActive
                            ? WeCareColors.deepSageAccessible
                            : WeCareColors.sosCrimsonDark,
                      ),
                      icon: Icon(
                        sosActive
                            ? Icons.check_circle_rounded
                            : Icons.emergency_share_rounded,
                      ),
                      label: Text(
                        sosActive
                            ? 'Resolve Active SOS'
                            : 'Trigger SOS Cascade',
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () {
                        repository.requestService(
                          title: 'Kitchen Tap Repair',
                          partner: plumber,
                          paymentOption: PaymentOption.childPaysRemotely,
                          escortRequested: true,
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WeCareColors.terracottaDark,
                      ),
                      icon: const Icon(Icons.plumbing_rounded),
                      label: const Text('Book Plumber ₹150 + Child Pays'),
                    ),
                    OutlinedButton.icon(
                      onPressed: repository.simulateMissedCheckIn,
                      icon: const Icon(Icons.schedule_rounded),
                      label: const Text('Simulate Missed 10:30 AM Check-In'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        final next = repository.seniorViewMode ==
                                SeniorViewMode.simple
                            ? SeniorViewMode.intermediate
                            : SeniorViewMode.simple;
                        repository.setSeniorViewMode(next, bypassLock: true);
                      },
                      icon: const Icon(Icons.swap_horiz_rounded),
                      label: Text(
                        'Senior Mode: ${repository.seniorViewMode.name.toUpperCase()}',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Responsive 4-Column / Wrapped Grid
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 960;
              final cardWidth = isWide
                  ? (constraints.maxWidth - 36) / 4
                  : constraints.maxWidth >= 600
                      ? (constraints.maxWidth - 12) / 2
                      : constraints.maxWidth;

              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: cardWidth,
                    child: _SplitColumnCard(
                      headerColor: WeCareColors.deepSageAccessible,
                      title: '1. Senior Phone (Harry, 72)',
                      body: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'View: ${repository.seniorViewMode.name.toUpperCase()} ${repository.isModeLocked ? "(Locked)" : ""}\n'
                            'Check-in: ${repository.checkInTimeLabel}\n'
                            'Meds Taken: ${repository.takenMedicinesCount}/${repository.medicines.length}',
                            style: const TextStyle(fontSize: 16, height: 1.45),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: repository.markNextMedicineTaken,
                            child: const Text('I Took Morning Pill ✓'),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: repository.logWellnessGood,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: WeCareColors.terracottaDark,
                            ),
                            child: const Text("I'm Doing Good Today"),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: _SplitColumnCard(
                      headerColor: WeCareColors.calmIndigo,
                      title: '2. Remote Family (Surya)',
                      body: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            sosActive
                                ? 'ALERT: SOS Active from Appa!'
                                : repository.missedCheckInAlertActive
                                    ? 'ALERT: Appa missed 10:30 AM check-in!'
                                    : 'Pulse: All calm • Appa helped ${repository.gratitudeWall.length} neighbours.',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: sosActive
                                  ? WeCareColors.sosCrimsonDark
                                  : WeCareColors.charcoalInk,
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (unpaid.isNotEmpty)
                            ElevatedButton(
                              onPressed: () => repository.payServiceRemotely(
                                unpaid.first.id,
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: WeCareColors.calmIndigo,
                              ),
                              child: Text(
                                'Pay ₹${unpaid.first.feeInr} Remotely',
                              ),
                            )
                          else
                            const Text(
                              'No pending bills ✓',
                              style: TextStyle(fontSize: 16),
                            ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: _SplitColumnCard(
                      headerColor: WeCareColors.whatsAppGreen,
                      title: '3. Zero-App Neighbour (Justin)',
                      body: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'NO WECARE APP INSTALLED — Reached via SIM Call & WhatsApp only.',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: WeCareColors.whatsAppGreen,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            sosActive || repository.missedCheckInAlertActive
                                ? 'Incoming WhatsApp SOS:\n"Harry (House #14, 180m) needs help! Blood O+, Penicillin allergy."'
                                : 'Standby for SOS / check-in nudges (${repository.primaryNeighbour.phone}).',
                            style: const TextStyle(fontSize: 16, height: 1.4),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton.icon(
                            onPressed: () => launchService.openWhatsApp(
                              phoneNumber: repository.primaryNeighbour.phone,
                              message:
                                  'WeCare SOS: Harry (House #14) needs help!',
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: WeCareColors.whatsAppGreen,
                            ),
                            icon: const Icon(Icons.chat_rounded),
                            label: const Text('Preview WhatsApp Ping'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: _SplitColumnCard(
                      headerColor: WeCareColors.terracottaDark,
                      title: '4. Ward 12 RWA & Youth Volunteer',
                      body: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Ward Status: ${sosActive ? "1 SOS ACTIVE" : "0 Active SOS"}\n'
                            'Silver Wisdom: ${repository.weeklyWisdomExchanges} mutual exchanges\n'
                            'Scams Blocked: ${repository.cityScamsPrevented}',
                            style: const TextStyle(fontSize: 16, height: 1.45),
                          ),
                          const SizedBox(height: 10),
                          if (repository.serviceRequests.isNotEmpty &&
                              repository.serviceRequests.first.escortAcceptedBy ==
                                  null)
                            ElevatedButton(
                              onPressed: () => repository.acceptVolunteerEscort(
                                repository.serviceRequests.first.id,
                                'Aarav Sharma',
                              ),
                              child: const Text('Aarav: Accept Plumber Escort'),
                            )
                          else
                            const Text(
                              'Youth Volunteer Aarav ready ✓',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SplitColumnCard extends StatelessWidget {
  const _SplitColumnCard({
    required this.headerColor,
    required this.title,
    required this.body,
  });

  final Color headerColor;
  final String title;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: WeCareColors.cardWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: headerColor, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: headerColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(18),
              ),
            ),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: body,
          ),
        ],
      ),
    );
  }
}
