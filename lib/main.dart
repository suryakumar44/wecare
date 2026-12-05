import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/alarm_ringer_service.dart';
import 'package:wecare/data/services/external_launch_service.dart';
import 'package:wecare/data/services/jose_assistant_controller.dart';
import 'package:wecare/data/services/jose_audio_io_service.dart';
import 'package:wecare/data/services/jose_gemini_live_service.dart';
import 'package:wecare/data/services/jose_storage_service.dart';
import 'package:wecare/data/services/jose_tool_executor.dart';
import 'package:wecare/data/services/local_medicine_notification_service.dart';
import 'package:wecare/data/services/medical_report_ai_service.dart';
import 'package:wecare/data/services/supabase_sync_service.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/data/services/weather_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/l10n/app_localizations.dart';
import 'package:wecare/ui/core/wecare_theme.dart';
import 'package:wecare/ui/core/wecare_widgets.dart';
import 'package:wecare/ui/features/admin/rwa_admin_portal.dart';
import 'package:wecare/ui/features/auth/qr_handshake_sheet.dart';
import 'package:wecare/ui/features/auth/role_auth_screen.dart';
import 'package:wecare/ui/features/auth/senior_auth_screen.dart';
import 'package:wecare/ui/features/auth/welcome_screen.dart';
import 'package:wecare/ui/features/child/child_dashboard_screen.dart';
import 'package:wecare/ui/features/senior/jose_assistant_screen.dart';
import 'package:wecare/ui/features/senior/medicines_screen.dart';
import 'package:wecare/ui/features/senior/safe_digital_helper_screen.dart';
import 'package:wecare/ui/features/senior/senior_intermediate_screen.dart';
import 'package:wecare/ui/features/senior/senior_simple_screen.dart';
import 'package:wecare/ui/features/senior/services_screen.dart';
import 'package:wecare/ui/features/senior/silver_wisdom_screen.dart';
import 'package:wecare/ui/features/sos/sos_overlay_screen.dart';
import 'package:wecare/ui/features/split_demo/live_split_view_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final supabase = SupabaseSyncService();
  await supabase.initializeIfConfigured();
  final notifications = LocalMedicineNotificationService();
  final alarmRinger = AlarmRingerService();
  final weatherService = WeatherService();
  final medicalReportAiService = MedicalReportAiService();
  final repo = EcosystemRepository(
    prefs: prefs,
    supabaseService: supabase,
    medicineNotifications: notifications,
    alarmRinger: alarmRinger,
    weatherService: weatherService,
    medicalReportAiService: medicalReportAiService,
  );
  await repo.initializeServices();

  runApp(
    WeCareApp(repository: repo, prefs: prefs),
  );
}

class WeCareApp extends StatefulWidget {
  const WeCareApp({
    super.key,
    this.repository,
    this.prefs,
    this.speechService,
    this.launchService,
    this.joseController,
    this.enablePlatformPlugins = true,
  });

  final EcosystemRepository? repository;
  final SharedPreferences? prefs;
  final VoiceSpeechService? speechService;
  final ExternalLaunchService? launchService;
  final JoseAssistantController? joseController;
  final bool enablePlatformPlugins;

  @override
  State<WeCareApp> createState() => _WeCareAppState();
}

class _WeCareAppState extends State<WeCareApp> {
  late final EcosystemRepository _repository;
  late final VoiceSpeechService _speechService;
  late final ExternalLaunchService _launchService;
  late final JoseAssistantController _joseController;
  late final bool _ownsRepository;
  late final bool _ownsJoseController;

  @override
  void initState() {
    super.initState();
    _ownsRepository = widget.repository == null;
    _repository = widget.repository ?? EcosystemRepository();
    _speechService = widget.speechService ??
        VoiceSpeechService(
          enablePlatformPlugins: widget.enablePlatformPlugins,
        );
    _launchService = widget.launchService ?? const ExternalLaunchService();
    _ownsJoseController = widget.joseController == null;
    _joseController = widget.joseController ??
        JoseAssistantController(
          repository: _repository,
          storage: JoseStorageService(prefs: widget.prefs),
          audioIo: JoseAudioIoService(
            enablePlatformPlugins: widget.enablePlatformPlugins,
          ),
          geminiLive: JoseGeminiLiveService(),
          toolExecutor: JoseToolExecutor(
            repository: _repository,
            launchService: _launchService,
          ),
          enablePlatformPermissions: widget.enablePlatformPlugins,
          enableLiveConnection: widget.enablePlatformPlugins,
        );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _joseController.initialize();
      if (widget.enablePlatformPlugins && _repository.currentWeather == null) {
        _repository.refreshWeather();
      }
    });
  }

  @override
  void dispose() {
    if (_ownsJoseController) {
      _joseController.dispose();
    }
    if (_ownsRepository) {
      _repository.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _repository,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'WeCare — Age With Dignity',
          theme: WeCareTheme.buildTheme(
            extraLargeText: _repository.extraLargeText,
          ),
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                textScaler: _repository.extraLargeText
                    ? TextScaler.linear(media.textScaler.scale(1.0) * 1.18)
                    : media.textScaler,
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          locale: Locale(_repository.localeCode),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: WeCareShell(
            repository: _repository,
            speechService: _speechService,
            launchService: _launchService,
            joseController: _joseController,
          ),
        );
      },
    );
  }
}

class WeCareShell extends StatefulWidget {
  const WeCareShell({
    super.key,
    required this.repository,
    required this.speechService,
    required this.launchService,
    required this.joseController,
  });

  final EcosystemRepository repository;
  final VoiceSpeechService speechService;
  final ExternalLaunchService launchService;
  final JoseAssistantController joseController;

  @override
  State<WeCareShell> createState() => _WeCareShellState();
}

class _WeCareShellState extends State<WeCareShell> {
  EcosystemRepository get repository => widget.repository;
  VoiceSpeechService get speechService => widget.speechService;
  ExternalLaunchService get launchService => widget.launchService;
  JoseAssistantController get joseController => widget.joseController;

  bool _medAlarmDialogOpen = false;
  bool _medSyncScheduled = false;
  String? _lastShownAlarmKey;
  BuildContext? _medDialogCtx;

  @override
  void initState() {
    super.initState();
    repository.addListener(_scheduleMedicineAlarmCheck);
    _scheduleMedicineAlarmCheck();
  }

  @override
  void didUpdateWidget(covariant WeCareShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleMedicineAlarmCheck();
  }

  @override
  void dispose() {
    repository.removeListener(_scheduleMedicineAlarmCheck);
    super.dispose();
  }

  void _scheduleMedicineAlarmCheck() {
    if (_medSyncScheduled || !mounted) return;
    _medSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _medSyncScheduled = false;
      _syncMedicineAlarmDialog();
    });
  }

  void _syncMedicineAlarmDialog() {
    if (!mounted) return;
    final ringingMed = repository.ringingMedicineAlarm;
    final shouldShow =
        ringingMed != null && repository.activeRole == AppRole.senior;

    if (!shouldShow) {
      _lastShownAlarmKey = null;
      if (_medAlarmDialogOpen && _medDialogCtx != null && _medDialogCtx!.mounted) {
        Navigator.of(_medDialogCtx!).maybePop();
      }
      return;
    }

    final key =
        '${ringingMed.id}_${repository.alarmRinger.medicineAlarmStartCount}';
    if (_medAlarmDialogOpen || _lastShownAlarmKey == key) return;
    _lastShownAlarmKey = key;
    _medAlarmDialogOpen = true;

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        _medDialogCtx = dialogContext;
        return _MedicineAlarmAlertDialog(
          medicine: ringingMed,
          onMarkTaken: repository.markRingingMedicineTaken,
          onDismiss: repository.stopActiveAlarm,
        );
      },
    ).whenComplete(() {
      _medAlarmDialogOpen = false;
      _medDialogCtx = null;
    });
  }

  bool get _isWidescreenRole =>
      (repository.authStage == AuthEntryStage.authenticated &&
          (repository.activeRole == AppRole.admin ||
              repository.activeRole == AppRole.splitDemo)) ||
      repository.authStage == AuthEntryStage.adminAuth;

  @override
  Widget build(BuildContext context) {
    final screenContent = _buildCoreContent(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktopStudio = constraints.maxWidth >= 760;
        if (!isDesktopStudio) {
          return screenContent;
        }

        final verticalMargin = constraints.maxHeight < 680 ? 4.0 : 16.0;

        // Studio presentation wrapper on wide desktop Chrome:
        // External Presenter Bar + centered 440px phone bezel for mobile roles,
        // or full widescreen for RWA Admin & Live Split View.
        return Scaffold(
          backgroundColor: WeCareColors.studioLinen,
          body: Column(
            children: [
              _DesktopPresenterBar(repository: repository),
              Expanded(
                child: _isWidescreenRole
                    ? screenContent
                    : Center(
                        child: Container(
                          width: 440,
                          margin: EdgeInsets.symmetric(
                            vertical: verticalMargin,
                          ),
                          decoration: BoxDecoration(
                            color: WeCareColors.warmIvory,
                            borderRadius: BorderRadius.circular(32),
                            border: Border.all(
                              color: WeCareColors.strongBorder,
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: WeCareColors.charcoalInk.withValues(
                                  alpha: 0.14,
                                ),
                                blurRadius: 32,
                                offset: const Offset(0, 12),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: screenContent,
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCoreContent(BuildContext context) {
    if (repository.authStage != AuthEntryStage.authenticated) {
      switch (repository.authStage) {
        case AuthEntryStage.welcome:
          return WelcomeScreen(
            repository: repository,
            speechService: speechService,
            onOpenPresenterProfiles: () => showQrHandshakeAndProfileSheet(
              context: context,
              repository: repository,
            ),
          );
        case AuthEntryStage.seniorAuth:
          return SeniorAuthScreen(
            repository: repository,
            speechService: speechService,
            isSetupFlow: false,
          );
        case AuthEntryStage.seniorSetup:
          return SeniorAuthScreen(
            repository: repository,
            speechService: speechService,
            isSetupFlow: true,
          );
        case AuthEntryStage.familyAuth:
          return RoleAuthScreen(
            repository: repository,
            speechService: speechService,
            initialRole: AppRole.child,
          );
        case AuthEntryStage.adminAuth:
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: RoleAuthScreen(
                repository: repository,
                speechService: speechService,
                initialRole: AppRole.admin,
              ),
            ),
          );
        case AuthEntryStage.authenticated:
          break;
      }
    }

    if (repository.sosPhase != SosPhase.idle &&
        repository.activeRole == AppRole.senior) {
      return SosOverlayScreen(
        repository: repository,
        speechService: speechService,
        launchService: launchService,
      );
    }

    final l10n = AppLocalizations.of(context);
    final isSenior = repository.activeRole == AppRole.senior;

    return Scaffold(
      backgroundColor: WeCareColors.warmIvory,
      floatingActionButton: isSenior &&
              repository.seniorSubRoute != SeniorSubRoute.joseAssistant
          ? JoseCircularTriggerButton(
              onPressed: () =>
                  repository.setSeniorSubRoute(SeniorSubRoute.joseAssistant),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      body: SafeArea(
        child: Column(
          children: [
            _CleanConsumerHeader(
              repository: repository,
              l10n: l10n,
            ),
            Expanded(
              child: _buildRoleBody(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoleBody(BuildContext context) {
    switch (repository.activeRole) {
      case AppRole.senior:
        switch (repository.seniorSubRoute) {
          case SeniorSubRoute.home:
            return repository.seniorViewMode == SeniorViewMode.simple
                ? ListenableBuilder(
                    listenable: joseController,
                    builder: (context, _) => SeniorSimpleScreen(
                      repository: repository,
                      speechService: speechService,
                      launchService: launchService,
                      handsFreeWakeEnabled: joseController.handsFreeWakeEnabled,
                      onToggleHandsFreeWake: () =>
                          joseController.setHandsFreeWakeEnabled(
                            !joseController.handsFreeWakeEnabled,
                          ),
                      onOpenJose: () => repository.setSeniorSubRoute(
                        SeniorSubRoute.joseAssistant,
                      ),
                      onRunJosePhrase: (phrase) {
                        repository.setSeniorSubRoute(
                          SeniorSubRoute.joseAssistant,
                        );
                        joseController.sendTextMessage(phrase);
                      },
                      onReadRoutineWithJose: () async {
                        repository.setSeniorSubRoute(
                          SeniorSubRoute.joseAssistant,
                        );
                        final localText =
                            await joseController.readCareRoutineWithJose();
                        if (localText != null && localText.isNotEmpty) {
                          await speechService.speakAndWait(
                            localText,
                            localeCode: repository.localeCode,
                          );
                        }
                      },
                    ),
                  )
                : SeniorIntermediateScreen(
                    repository: repository,
                    speechService: speechService,
                    onAskJoseWeather: () {
                      repository.setSeniorSubRoute(
                        SeniorSubRoute.joseAssistant,
                      );
                      joseController.sendTextMessage(
                        'How is the weather right now? Should I take any precautions?',
                      );
                    },
                    onReadRoutineWithJose: () async {
                      repository.setSeniorSubRoute(
                        SeniorSubRoute.joseAssistant,
                      );
                      final localText =
                          await joseController.readCareRoutineWithJose();
                      if (localText != null && localText.isNotEmpty) {
                        await speechService.speakAndWait(
                          localText,
                          localeCode: repository.localeCode,
                        );
                      }
                    },
                  );
          case SeniorSubRoute.medicines:
            return MedicinesScreen(
              repository: repository,
              speechService: speechService,
            );
          case SeniorSubRoute.services:
            return ServicesScreen(
              repository: repository,
              speechService: speechService,
              launchService: launchService,
            );
          case SeniorSubRoute.silverWisdom:
            return SilverWisdomScreen(
              repository: repository,
              speechService: speechService,
            );
          case SeniorSubRoute.safeDigitalHelper:
            return SafeDigitalHelperScreen(
              repository: repository,
              speechService: speechService,
            );
          case SeniorSubRoute.joseAssistant:
            return JoseAssistantScreen(
              controller: joseController,
              onBackHome: () => repository.setSeniorSubRoute(
                SeniorSubRoute.home,
              ),
            );
        }
      case AppRole.child:
        return ChildDashboardScreen(
          repository: repository,
          launchService: launchService,
        );
      case AppRole.admin:
        return RwaAdminPortal(
          repository: repository,
          launchService: launchService,
        );
      case AppRole.splitDemo:
        return LiveSplitViewScreen(
          repository: repository,
          launchService: launchService,
        );
    }
  }
}

/// Clean consumer header inside the phone — zero developer tabs for seniors.
class _CleanConsumerHeader extends StatelessWidget {
  const _CleanConsumerHeader({
    required this.repository,
    required this.l10n,
  });

  final EcosystemRepository repository;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final isSenior = repository.activeRole == AppRole.senior;
    final viewLabel = repository.seniorViewMode == SeniorViewMode.simple
        ? l10n.viewSimple
        : l10n.viewIntermediate;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: const BoxDecoration(
        color: WeCareColors.cardWhite,
        border: Border(
          bottom: BorderSide(color: WeCareColors.warmBorder, width: 1.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        WeCareColors.deepSage,
                        WeCareColors.warmTerracotta,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: WeCareColors.deepSage.withValues(alpha: 0.22),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.volunteer_activism_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.appTitle,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: WeCareColors.charcoalInk,
                        ),
                      ),
                    ),
                    Text(
                      isSenior
                          ? '${repository.medicalCard.seniorName} • Mobile App'
                          : repository.activeRole == AppRole.admin
                              ? '${repository.activeAccount.fullName} • Desktop Admin App'
                              : repository.activeRole == AppRole.child
                                  ? '${repository.activeAccount.fullName} • Mobile Family App'
                                  : 'Live Split Demo • Desktop',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: WeCareColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              HighlightedControlWrapper(
                controlId: 'account_profile_button',
                activeHighlightId: repository.highlightedControlId,
                radius: 28,
                child: IconButton(
                  onPressed: () => showQrHandshakeAndProfileSheet(
                    context: context,
                    repository: repository,
                  ),
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  padding: const EdgeInsets.all(8),
                  tooltip: 'Account & Profiles',
                  icon: const Icon(Icons.account_circle_rounded, size: 28),
                ),
              ),
              IconButton(
                onPressed: repository.signOutToWelcome,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                padding: const EdgeInsets.all(8),
                tooltip: 'Sign Out to Welcome',
                icon: const Icon(Icons.logout_rounded, size: 24),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (isSenior)
                HighlightedControlWrapper(
                  controlId: 'view_mode_button',
                  activeHighlightId: repository.highlightedControlId,
                  radius: 18,
                  child: Semantics(
                    button: true,
                    excludeSemantics: true,
                    label:
                        'Screen view: $viewLabel. Double tap to change view mode.',
                    child: OutlinedButton.icon(
                      onPressed: () => showSafeModePickerSheet(
                        context: context,
                        repository: repository,
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      icon: Icon(
                        repository.isModeLocked
                            ? Icons.lock_rounded
                            : Icons.tune_rounded,
                        size: 18,
                      ),
                      label: Text('View: $viewLabel'),
                    ),
                  ),
                ),
              HighlightedControlWrapper(
                controlId: 'language_switch_pill',
                activeHighlightId: repository.highlightedControlId,
                radius: 18,
                child: LanguageSwitchPill(
                  currentLocale: repository.localeCode,
                  onSelected: repository.setLocaleCode,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// External presenter toolbar shown only on wide desktop browsers outside the phone frame.
class _DesktopPresenterBar extends StatelessWidget {
  const _DesktopPresenterBar({required this.repository});

  final EcosystemRepository repository;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAuth = repository.authStage == AuthEntryStage.authenticated;
    final sosActive = repository.sosPhase != SosPhase.idle;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: const BoxDecoration(
        color: WeCareColors.cardWhite,
        border: Border(
          bottom: BorderSide(color: WeCareColors.warmBorder, width: 1.5),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            const ExcludeSemantics(
              child: Icon(
                Icons.desktop_windows_rounded,
                color: WeCareColors.calmIndigo,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              repository.isSupabaseConnected
                  ? 'WeCare Studio • Supabase Live Connected'
                  : 'WeCare Studio Preview • Demo Mode',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: WeCareColors.charcoalInk,
              ),
            ),
            const SizedBox(width: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _PresenterChip(
                  label: 'Welcome',
                  selected: repository.authStage == AuthEntryStage.welcome,
                  onTap: repository.signOutToWelcome,
                ),
                _PresenterChip(
                  label: 'Senior (Mobile)',
                  selected: isAuth && repository.activeRole == AppRole.senior,
                  onTap: () =>
                      repository.enterPresenterDemo(role: AppRole.senior),
                ),
                _PresenterChip(
                  label: 'Family (Mobile)',
                  selected: isAuth && repository.activeRole == AppRole.child,
                  urgentAlert: sosActive,
                  onTap: () =>
                      repository.enterPresenterDemo(role: AppRole.child),
                ),
                _PresenterChip(
                  label: 'Admin (Desktop)',
                  selected: isAuth && repository.activeRole == AppRole.admin,
                  urgentAlert: sosActive,
                  onTap: () =>
                      repository.enterPresenterDemo(role: AppRole.admin),
                ),
                _PresenterChip(
                  label: l10n.roleSplitDemo,
                  selected:
                      isAuth && repository.activeRole == AppRole.splitDemo,
                  onTap: () =>
                      repository.enterPresenterDemo(role: AppRole.splitDemo),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PresenterChip extends StatelessWidget {
  const _PresenterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.urgentAlert = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool urgentAlert;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: ChoiceChip(
        selected: selected,
        onSelected: (_) => onTap(),
        materialTapTargetSize: MaterialTapTargetSize.padded,
        selectedColor: urgentAlert
            ? WeCareColors.sosCrimsonDark
            : WeCareColors.calmIndigo,
        backgroundColor: urgentAlert
            ? WeCareColors.sosSoftBg
            : WeCareColors.surfaceSubtle,
        side: urgentAlert
            ? const BorderSide(color: WeCareColors.sosCrimsonDark, width: 1.5)
            : null,
        avatar: urgentAlert
            ? Icon(
                Icons.notifications_active_rounded,
                size: 18,
                color: selected ? Colors.white : WeCareColors.sosCrimsonDark,
              )
            : null,
        label: Text(
          label,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: selected
                ? Colors.white
                : (urgentAlert
                      ? WeCareColors.sosCrimsonDark
                      : WeCareColors.charcoalInk),
          ),
        ),
      ),
    );
  }
}

class _MedicineAlarmAlertDialog extends StatelessWidget {
  const _MedicineAlarmAlertDialog({
    required this.medicine,
    required this.onMarkTaken,
    required this.onDismiss,
  });

  final MedicineItem medicine;
  final VoidCallback onMarkTaken;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: WeCareColors.cardWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: WeCareColors.amberBorder, width: 2.5),
      ),
      title: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: WeCareColors.amberSoftBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.alarm_on_rounded,
              color: WeCareColors.sosCrimsonDark,
              size: 28,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Time to Take Medicine',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: WeCareColors.charcoalInk,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                'MEDICINE ALARM: ${medicine.name}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: WeCareColors.deepSageAccessible,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${medicine.slotLabel} • ${medicine.frequency}',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: WeCareColors.charcoalInk,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              medicine.dosage,
              style: const TextStyle(
                fontSize: 15,
                color: WeCareColors.inkMuted,
              ),
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton.icon(
          onPressed: () {
            onDismiss();
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          },
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
          icon: const Icon(Icons.alarm_off_rounded),
          label: const Text('Stop Alarm'),
        ),
        ElevatedButton.icon(
          onPressed: () {
            onMarkTaken();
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
          label: const Text('Take Now & Stop Alarm'),
        ),
      ],
    );
  }
}
