import 'package:flutter/material.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/l10n/app_localizations.dart';
import 'package:wecare/ui/core/wecare_theme.dart';

/// Zero-Password QR Handshake, Phone+OTP preview & 1-Tap Demo Profile Launcher.
Future<void> showQrHandshakeAndProfileSheet({
  required BuildContext context,
  required EcosystemRepository repository,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: WeCareColors.warmIvory,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _QrHandshakeSheetBody(repository: repository),
  );
}

class _QrHandshakeSheetBody extends StatefulWidget {
  const _QrHandshakeSheetBody({required this.repository});

  final EcosystemRepository repository;

  @override
  State<_QrHandshakeSheetBody> createState() => _QrHandshakeSheetBodyState();
}

class _QrHandshakeSheetBodyState extends State<_QrHandshakeSheetBody> {
  bool _qrPaired = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.qr_code_2_rounded,
                  color: WeCareColors.deepSageAccessible,
                  size: 30,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.qrHandshakeTitle,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 28),
                  tooltip: 'Close',
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: WeCareColors.cardWhite,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: WeCareColors.warmBorder, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Seniors never type passwords. Surya or Ward 12 RWA scans once to pre-fill Medical Card, medicines, and Linked Neighbours.',
                    style: TextStyle(fontSize: 17, color: WeCareColors.inkMuted),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 148,
                        minHeight: 148,
                      ),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: WeCareColors.sageSoftBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: WeCareColors.deepSageAccessible,
                          width: 2.5,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _qrPaired
                                ? Icons.verified_rounded
                                : Icons.qr_code_scanner_rounded,
                            size: 72,
                            color: WeCareColors.deepSageAccessible,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _qrPaired ? 'Paired: Harry' : 'WECARE-W12-N14',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: WeCareColors.charcoalInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: () {
                      setState(() => _qrPaired = true);
                    },
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    label: Text(
                      _qrPaired
                          ? 'Phone Paired Safely (Zero Passwords) ✓'
                          : 'Simulate Family QR Handshake',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Semantics(
              header: true,
              child: const Text(
                'WeCare Accounts (Mobile & Desktop)',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: WeCareColors.charcoalInk,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _ProfileButton(
                  label: 'Senior: Harry (72)',
                  selected: widget.repository.activeRole == AppRole.senior,
                  onTap: () {
                    widget.repository.setActiveRole(AppRole.senior);
                    Navigator.of(context).pop();
                  },
                ),
                _ProfileButton(
                  label: 'Family: Surya (Bengaluru)',
                  selected: widget.repository.activeRole == AppRole.child,
                  onTap: () {
                    widget.repository.setActiveRole(AppRole.child);
                    Navigator.of(context).pop();
                  },
                ),
                _ProfileButton(
                  label: 'Admin: Volunteer & Ward 12 RWA (Desktop)',
                  selected: widget.repository.activeRole == AppRole.admin,
                  onTap: () {
                    widget.repository.setActiveRole(AppRole.admin);
                    Navigator.of(context).pop();
                  },
                ),
                _ProfileButton(
                  label: 'Live Split View Demo',
                  selected: widget.repository.activeRole == AppRole.splitDemo,
                  onTap: () {
                    widget.repository.setActiveRole(AppRole.splitDemo);
                    Navigator.of(context).pop();
                  },
                ),
                ...widget.repository.accounts
                    .where((a) =>
                        a.id != 'acc_senior_narayanan' &&
                        a.id != 'acc_family_meera' &&
                        a.id != 'acc_admin_ward12')
                    .map((acc) {
                  return _ProfileButton(
                    label:
                        '${acc.fullName} (${acc.isDesktopApp ? "Desktop" : "Mobile"})',
                    selected: widget.repository.activeAccount.id == acc.id,
                    onTap: () {
                      widget.repository.switchToAccount(acc);
                      Navigator.of(context).pop();
                    },
                  );
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor:
            selected ? WeCareColors.calmIndigo : WeCareColors.cardWhite,
        foregroundColor: selected ? Colors.white : WeCareColors.charcoalInk,
        side: BorderSide(
          color:
              selected ? WeCareColors.calmIndigo : WeCareColors.strongBorder,
          width: 1.5,
        ),
      ),
      child: Text(label),
    );
  }
}
