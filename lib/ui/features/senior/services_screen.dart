import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/external_launch_service.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/l10n/app_localizations.dart';
import 'package:wecare/ui/core/wecare_theme.dart';
import 'package:wecare/ui/core/wecare_widgets.dart';

/// Pillar 2: Zero-App Linked Neighbours + 3-Tier Trusted Service Delivery.
class ServicesScreen extends StatefulWidget {
  const ServicesScreen({
    super.key,
    required this.repository,
    required this.speechService,
    required this.launchService,
  });

  final EcosystemRepository repository;
  final VoiceSpeechService speechService;
  final ExternalLaunchService launchService;

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  PaymentOption _paymentOption = PaymentOption.childPaysRemotely;
  bool _escortRequested = true;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Column(
      children: [
        SeniorSubPageHeader(
          title: l10n.tileServices,
          onBackHome: () =>
              widget.repository.setSeniorSubRoute(SeniorSubRoute.home),
          speechService: widget.speechService,
          localeCode: widget.repository.localeCode,
          readSummary:
              '${l10n.errandRequestTitle}. Choose Cash on Delivery or Child Pays Remotely with RWA verified partners.',
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Zero-App Linked Neighbours
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: WeCareColors.terracottaSoftBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: WeCareColors.warmTerracotta,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.linkedNeighboursTitle,
                        style: const TextStyle(
                          fontSize: 20,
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
                      const SizedBox(height: 12),
                      ...widget.repository.linkedNeighbours.map((nbr) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: WeCareColors.cardWhite,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: WeCareColors.warmBorder,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${nbr.name} • ${nbr.distanceLabel} (${nbr.houseLabel})',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    ElevatedButton.icon(
                                      onPressed: () => widget.launchService
                                          .callPhone(nbr.phone),
                                      icon: const Icon(Icons.call_rounded),
                                      label: Text(l10n.callNow),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: () =>
                                          widget.launchService.openWhatsApp(
                                        phoneNumber: nbr.phone,
                                        message:
                                            'Namaste ${nbr.name}, this is Harry (House #14). Could you please help me for a moment?',
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                            WeCareColors.whatsAppGreen,
                                      ),
                                      icon: const Icon(Icons.chat_rounded),
                                      label: const Text('WhatsApp'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Tier 2 & 3 Safety + Payment Controls
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: WeCareColors.cardWhite,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: WeCareColors.warmBorder,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Before Booking a Service:',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        value: _escortRequested,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        onChanged: (v) =>
                            setState(() => _escortRequested = v ?? true),
                        title: const Text(
                          'Have a Neighbour or RWA Volunteer present during home visit',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Scam-Free Payment Option:',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            selected: _paymentOption ==
                                PaymentOption.childPaysRemotely,
                            onSelected: (_) => setState(
                              () => _paymentOption =
                                  PaymentOption.childPaysRemotely,
                            ),
                            label: const Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                'Child Pays Remotely (Surya)',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          ChoiceChip(
                            selected:
                                _paymentOption == PaymentOption.cashOnDelivery,
                            onSelected: (_) => setState(
                              () =>
                                  _paymentOption = PaymentOption.cashOnDelivery,
                            ),
                            label: const Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                'Cash on Delivery',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                Text(
                  l10n.verifiedDirectory,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                ...widget.repository.partners.map((partner) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: WeCareColors.cardWhite,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: WeCareColors.deepSageAccessible,
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Text(
                                partner.name,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Chip(
                                backgroundColor: WeCareColors.sageSoftBg,
                                label: Text(
                                  'RWA Verified • ${partner.fixedRateLabel}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: WeCareColors.deepSageAccessible,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            partner.category,
                            style: const TextStyle(
                              fontSize: 16,
                              color: WeCareColors.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              ElevatedButton.icon(
                                onPressed: () {
                                  widget.repository.requestService(
                                    title: partner.category,
                                    partner: partner,
                                    paymentOption: _paymentOption,
                                    escortRequested: _escortRequested,
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Request sent to ${partner.name}!',
                                        style: const TextStyle(fontSize: 17),
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.check_circle_rounded),
                                label: Text('Book (${partner.fixedRateLabel})'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    widget.launchService.callPhone(
                                  partner.phone,
                                ),
                                icon: const Icon(Icons.call_rounded),
                                label: Text(l10n.callNow),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                if (widget.repository.serviceRequests.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Active Service Requests',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  ...widget.repository.serviceRequests.map((req) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: WeCareColors.indigoSoftBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: WeCareColors.calmIndigo),
                        ),
                        child: Text(
                          '${req.title} • ${req.partnerName} (₹${req.feeInr})\n${req.statusLabel}',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
