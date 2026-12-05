import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wecare/data/services/alarm_ringer_service.dart';
import 'package:wecare/data/services/auth_security.dart';
import 'package:wecare/data/services/external_launch_service.dart';
import 'package:wecare/data/services/local_medicine_notification_service.dart';
import 'package:wecare/data/services/medical_report_ai_service.dart';
import 'package:wecare/data/services/report_pdf_converter.dart';
import 'package:wecare/data/services/scam_detector_service.dart';
import 'package:wecare/data/services/supabase_sync_service.dart';
import 'package:wecare/data/services/voice_intent_service.dart';
import 'package:wecare/data/services/weather_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';

/// Single reactive source of truth connecting Senior, Child, Volunteer,
/// Zero-App Linked Neighbours, Ward 12 RWA + City Impact Portal, Supabase sync,
/// and offline local mobile medicine notifications.
class EcosystemRepository extends ChangeNotifier {
  EcosystemRepository({
    SharedPreferences? prefs,
    ScamDetectorService scamDetector = const ScamDetectorService(),
    SupabaseSyncService? supabaseService,
    LocalMedicineNotificationService? medicineNotifications,
    AlarmRingerService? alarmRinger,
    WeatherService? weatherService,
    MedicalReportAiService? medicalReportAiService,
    DateTime Function()? clock,
    bool startAuthenticated = false,
  })  : _prefs = prefs,
        _scamDetector = scamDetector,
        _supabase = supabaseService ?? SupabaseSyncService(),
        _medicineNotifications = medicineNotifications ??
            LocalMedicineNotificationService(enablePlatformPlugin: false),
        _alarmRinger =
            alarmRinger ?? AlarmRingerService(enableNativeAudio: false),
        _weatherService =
            weatherService ?? WeatherService(enablePlatformLocation: false),
        _medicalReportAi =
            medicalReportAiService ??
            MedicalReportAiService(enableNetworkCalls: false),
        _clock = clock ?? DateTime.now {
    if (startAuthenticated) {
      _authStage = AuthEntryStage.authenticated;
    }
    _alarmRinger.addListener(_forwardAlarmChange);
    _hydrateFromPrefs();
  }

  final SharedPreferences? _prefs;
  final ScamDetectorService _scamDetector;
  final SupabaseSyncService _supabase;
  final LocalMedicineNotificationService _medicineNotifications;
  final AlarmRingerService _alarmRinger;
  final WeatherService _weatherService;
  final MedicalReportAiService _medicalReportAi;
  final DateTime Function() _clock;

  static const String _keyViewMode = 'wecare_view_mode';
  static const String _keyModeLocked = 'wecare_mode_locked';
  static const String _keyLocaleCode = 'wecare_locale';
  static const String _keyRestingToday = 'wecare_resting_today';
  static const String _keyCheckedInToday = 'wecare_checked_in_today';
  static const String _keyMood = 'wecare_mood';
  static const String _keyMedicinesJson = 'wecare_medicines_json';
  static const String _keyPendingOfflineMedSync = 'wecare_pending_med_sync';
  static const String _keyNeighboursJson = 'wecare_neighbours_json';
  static const String _keyGeminiApiKey = 'wecare_gemini_api_key';
  static const String _keyAiProvider = 'wecare_ai_provider';
  static const String _keyAccountsJson = 'wecare_accounts_json';
  static const String _keyAuthenticated = 'wecare_is_authenticated';
  static const String _keyActiveAccountId = 'wecare_active_account_id';
  static const String _keyWeatherJson = 'wecare_weather_json';
  static const String _keyLastDailyResetDate = 'wecare_last_daily_reset_date';
  static const String _keyElderRoutineJson = 'wecare_elder_routine_json';

  WeatherReport? _currentWeather;
  bool _isLoadingWeather = false;
  String? _weatherNote;
  String? _lastDailyResetDate;
  ElderCareRoutine? _elderRoutine;
  bool _isGeneratingRoutine = false;
  String? _routineStatusMessage;

  String _geminiApiKey = const String.fromEnvironment('GEMINI_API_KEY');
  VoiceAiProvider _aiProvider = VoiceAiProvider.gemini;
  AuthEntryStage _authStage = AuthEntryStage.welcome;
  String? _activeVolunteerKycId;
  String _activeAccountId = 'acc_senior_narayanan';
  String? _pendingSeniorOtpCode;
  String? _pendingSeniorOtpPhone;

  final List<WeCareAccount> _accounts = <WeCareAccount>[
    WeCareAccount(
      id: 'acc_senior_narayanan',
      fullName: 'Harry (72)',
      role: AppRole.senior,
      contact: '+91 8281363016',
      wardLabel: 'House #14, Green Park, Ward 12',
      subtitle: 'Senior Account • Mobile App (WECARE-W12-N14)',
      pinHash: AuthSecurity.hashSecret('1234', salt: 'seed_harry_pin'),
    ),
    WeCareAccount(
      id: 'acc_family_meera',
      fullName: 'Surya',
      role: AppRole.child,
      contact: '+91 6238025057',
      wardLabel: 'Bengaluru • Family Caregiver',
      subtitle: 'Family Member Account • Mobile App',
      passwordHash: AuthSecurity.hashSecret('wecare123', salt: 'seed_surya_pw'),
    ),
    WeCareAccount(
      id: 'acc_admin_ward12',
      fullName: 'Suresh Nair & Aarav Sharma',
      role: AppRole.admin,
      contact: 'admin@ward12rwa.org',
      wardLabel: 'Indiranagar Ward 12',
      subtitle: 'Admin Account (Volunteer + RWA) • Desktop App',
      passwordHash: AuthSecurity.hashSecret('wecare123', salt: 'seed_admin_pw'),
    ),
  ];

  AppRole _activeRole = AppRole.senior;
  SeniorViewMode _seniorViewMode = SeniorViewMode.simple;
  SeniorSubRoute _seniorSubRoute = SeniorSubRoute.home;
  bool _isModeLocked = false;
  bool _extraLargeText = false;
  String _localeCode = 'en';
  bool _showUpiSandboxTab = false;
  String? _highlightedControlId;
  String? _highlightedControlLabel;

  bool _checkedInToday = false;
  String _checkInTimeLabel = 'Pending morning check-in';
  bool _missedCheckInAlertActive = false;
  MoodOption _mood = MoodOption.happy;
  String _moodSyncStatus = 'Tap a mood below to update Family & DB';
  bool _restingToday = false;

  SosPhase _sosPhase = SosPhase.idle;
  int _sosSecondsRemaining = 3;
  bool _sirenMuted = false;
  bool _neighbourWhatsAppDispatched = false;
  int _sosAlertVersion = 0;
  int? _notifiedFamilySosVersion;
  String _sosTriggeredAtLabel = 'Just now';
  String? _sosRespondedByAdmin;
  Timer? _sosTimer;
  Timer? _medicineAlarmTimer;
  StreamSubscription<List<Map<String, dynamic>>>? _sosStreamSub;
  StreamSubscription<List<Map<String, dynamic>>>? _medicinesStreamSub;
  StreamSubscription<List<Map<String, dynamic>>>? _seniorStatusStreamSub;
  bool _hasSeenRemoteMedicines = false;
  final Set<String> _firedMedicineAlarmKeys = <String>{};

  String _activeScamRuleBanner =
      'Pattern #408: "Digital Arrest & Fake Electricity Cut" active across 24 wards.';
  ScamAnalysisResult? _lastScamAnalysis;
  final List<String> _scamAlertLog = <String>[
    'Yesterday, 4:20 PM — Blocked fake "Bank KYC Blocked" SMS (bit.ly/kyc-99).',
  ];

  int _upiPracticeCompletedCount = 0;
  int _cityScamsPrevented = 1294;
  int _weeklyWisdomExchanges = 14;
  final List<String> _pendingOfflineMedicineIds = <String>[];

  MedicalCardInfo _medicalCard = const MedicalCardInfo(
    seniorName: 'Harry',
    age: 72,
    bloodGroup: 'O+ Positive',
    conditions: 'Hypertension (BP) & Type 2 Diabetes',
    allergies: 'Penicillin (Severe)',
    address: 'House #14, 2nd Cross, Green Park, Indiranagar Ward 12',
    emergencyContactName: 'Surya (Family — Bengaluru)',
    emergencyContactPhone: '+91 6238025057',
  );

  final List<MedicineItem> _medicines = <MedicineItem>[
    const MedicineItem(
      id: 'med_bp',
      name: 'Morning BP Tablet (Amlodipine)',
      dosage: '5 mg • After Breakfast',
      slotLabel: '8:00 AM',
      hour24: 8,
      minute: 0,
      taken: false,
    ),
    const MedicineItem(
      id: 'med_vitd',
      name: 'Vitamin D3 Supplement',
      dosage: '1 Capsule • After Lunch',
      slotLabel: '1:00 PM',
      hour24: 13,
      minute: 0,
      taken: false,
    ),
    const MedicineItem(
      id: 'med_sugar',
      name: 'Evening Sugar Pill (Metformin)',
      dosage: '500 mg • After Dinner',
      slotLabel: '8:30 PM',
      hour24: 20,
      minute: 30,
      taken: false,
    ),
  ];

  final List<LinkedNeighbour> _linkedNeighbours = <LinkedNeighbour>[
    const LinkedNeighbour(
      id: 'nbr_rajesh',
      name: 'Justin (Next Door)',
      phone: '+91 9495973951',
      distanceLabel: '180m away',
      houseLabel: 'House #12',
      isPrimary: true,
    ),
    const LinkedNeighbour(
      id: 'nbr_anitha',
      name: 'Sayooj (Backup)',
      phone: '+91 7736282748',
      distanceLabel: '220m away',
      houseLabel: 'House #16',
      isPrimary: false,
    ),
  ];

  final List<ServicePartner> _partners = const <ServicePartner>[
    ServicePartner(
      id: 'partner_pharmacy',
      name: 'Sree Krishna Pharmacy',
      category: 'Medicines & Refills',
      fixedRateLabel: 'Free Delivery',
      fixedFeeInr: 0,
      phone: '+91 6238025057',
      verifiedByRwa: true,
    ),
    ServicePartner(
      id: 'partner_plumber',
      name: 'Fixed-Rate Plumber Justin',
      category: 'Home Repair (Plumber / Electrician)',
      fixedRateLabel: '₹150 Fixed Visit',
      fixedFeeInr: 150,
      phone: '+91 9495973951',
      verifiedByRwa: true,
    ),
    ServicePartner(
      id: 'partner_groceries',
      name: 'Green Park Kirana & Tiffin',
      category: 'Groceries & Home Meals',
      fixedRateLabel: '₹90 / Meal • Free Drop',
      fixedFeeInr: 90,
      phone: '+91 7736282748',
      verifiedByRwa: true,
    ),
    ServicePartner(
      id: 'partner_auto',
      name: 'Colony Auto Stand (Sayooj)',
      category: 'Senior Travel & Clinic Auto',
      fixedRateLabel: 'Meter + ₹0 Fee',
      fixedFeeInr: 0,
      phone: '+91 7736282748',
      verifiedByRwa: true,
    ),
  ];

  final List<ServiceRequest> _serviceRequests = <ServiceRequest>[
    const ServiceRequest(
      id: 'req_initial_plumber',
      title: 'Kitchen Tap Leak Repair',
      partnerName: 'Fixed-Rate Plumber Justin',
      feeInr: 150,
      paymentOption: PaymentOption.childPaysRemotely,
      escortRequested: true,
      escortAcceptedBy: null,
      paidByChild: false,
      statusLabel: 'Confirmed — Waiting for Child Payment / Visit',
      createdAtLabel: 'Today, 10:15 AM',
    ),
  ];

  final List<SilverWisdomOffer> _wisdomOffers = <SilverWisdomOffer>[
    const SilverWisdomOffer(
      id: 'wis_math',
      title: 'Math & Study Tutoring',
      description: 'Help a colony student with geometry or arithmetic (15 mins).',
      directionLabel: 'Senior → Community',
      isSeniorToCommunity: true,
      isActive: true,
    ),
    const SilverWisdomOffer(
      id: 'wis_cooking',
      title: 'Traditional Cooking & Recipes',
      description: 'Share family rasam & festival recipes via 2-min voice note.',
      directionLabel: 'Senior → Community',
      isSeniorToCommunity: true,
      isActive: true,
    ),
    const SilverWisdomOffer(
      id: 'wis_wood',
      title: 'Basic Woodworking Tips',
      description: 'Guide beginners on safe hand-tool care & small home fixes.',
      directionLabel: 'Senior → Community',
      isSeniorToCommunity: true,
      isActive: false,
    ),
    const SilverWisdomOffer(
      id: 'wis_stories',
      title: 'Bedtime Stories (Audio)',
      description: 'Record calm folklore stories for neighbourhood children.',
      directionLabel: 'Senior → Community',
      isSeniorToCommunity: true,
      isActive: true,
    ),
    const SilverWisdomOffer(
      id: 'wis_garden',
      title: 'Gardening Tips & 5-Min Peer Call',
      description: 'Balcony plant advice & friendly calls for older neighbours.',
      directionLabel: 'Senior → Community',
      isSeniorToCommunity: true,
      isActive: false,
    ),
    const SilverWisdomOffer(
      id: 'wis_upi_help',
      title: 'Practice ₹0 Digital Payments & UPI Safety',
      description:
          'RWA-Verified Youth Volunteer Aarav guides you safely with zero real money.',
      directionLabel: 'Youth Volunteer → Senior',
      isSeniorToCommunity: false,
      isActive: false,
    ),
    const SilverWisdomOffer(
      id: 'wis_tech_help',
      title: 'Phone & Video Call Setup',
      description: 'Clear loud volume setup & WhatsApp video call practice.',
      directionLabel: 'Youth Volunteer → Senior',
      isSeniorToCommunity: false,
      isActive: false,
    ),
  ];

  final List<WisdomExchangeSession> _volunteerSessions = <WisdomExchangeSession>[
    const WisdomExchangeSession(
      id: 'ses_upi',
      title: 'Guide Harry (72) on ₹0 UPI Practice & Safe Payments',
      partnerName: 'Harry (House #14)',
      scheduleLabel: 'Tomorrow, 4:00 PM • 15 mins',
      isSeniorTeaching: false,
      accepted: false,
    ),
    const WisdomExchangeSession(
      id: 'ses_wood',
      title: 'Learn Basic Woodworking & Traditional Cooking Tips',
      partnerName: 'Harry (House #14)',
      scheduleLabel: 'Saturday, 5:00 PM • 15 mins',
      isSeniorTeaching: true,
      accepted: false,
    ),
    const WisdomExchangeSession(
      id: 'ses_math',
      title: 'Class 10 Geometry Mentoring',
      partnerName: 'Retired Teacher Lakshmi (House #22)',
      scheduleLabel: 'Sunday, 11:00 AM • Voice Call',
      isSeniorTeaching: true,
      accepted: true,
    ),
  ];

  final List<GratitudeNote> _gratitudeWall = <GratitudeNote>[
    const GratitudeNote(
      id: 'grat_1',
      fromName: 'Riya (Class 9, Flat #8)',
      message: 'Thank you for the geometry trick, Uncle! Scored 24/25 today.',
      timeLabel: '2 days ago',
    ),
    const GratitudeNote(
      id: 'grat_2',
      fromName: 'Karthik (Flat #5)',
      message: 'Your voice recipe for pepper rasam saved our family dinner!',
      timeLabel: '4 days ago',
    ),
  ];

  final List<VolunteerKycCandidate> _kycCandidates = <VolunteerKycCandidate>[
    const VolunteerKycCandidate(
      id: 'kyc_aarav',
      name: 'Aarav Sharma',
      roleLabel: 'Youth Volunteer • ₹0 UPI & Escort Companion',
      addressLabel: 'Green Park Block C, Flat 402',
      verificationSummary: 'Aadhaar & Police Clearance Verified',
      approved: true,
    ),
    const VolunteerKycCandidate(
      id: 'kyc_vikram',
      name: 'Vikram Hegde',
      roleLabel: 'Colony Electrician • Fixed ₹120/visit Cap',
      addressLabel: '4th Cross Main, Ward 12',
      verificationSummary: 'Aadhaar Verified • Resident for 9 years',
      approved: false,
    ),
    const VolunteerKycCandidate(
      id: 'kyc_kavya',
      name: 'Kavya Nair',
      roleLabel: 'Youth Volunteer • Digital Payments & Banking Escort',
      addressLabel: 'House #21, Green Park',
      verificationSummary: 'College ID & 2 RWA References Verified',
      approved: false,
    ),
  ];

  final List<CommunityEvent> _communityEvents = <CommunityEvent>[
    const CommunityEvent(
      id: 'evt_tea',
      title: 'Morning Laughter & Tea Circle',
      whenWhere: 'Tomorrow, 8:00 AM • Green Park Gazebo',
      rsvpJoined: false,
    ),
    const CommunityEvent(
      id: 'evt_eye',
      title: 'Free Senior Eye Checkup Camp',
      whenWhere: 'Sunday, 9:30 AM • Ward 12 RWA Hall',
      rsvpJoined: false,
    ),
  ];

  final List<WardSummary> _wardSummaries = const <WardSummary>[
    WardSummary(
      wardName: 'Indiranagar Ward 12',
      seniorsCount: 312,
      verifiedVolunteers: 48,
      status: 'Live',
    ),
    WardSummary(
      wardName: 'Jayanagar Block 4',
      seniorsCount: 428,
      verifiedVolunteers: 61,
      status: 'Live',
    ),
    WardSummary(
      wardName: 'Malleshwaram East',
      seniorsCount: 190,
      verifiedVolunteers: 19,
      status: 'KYC Review',
    ),
  ];

  // Getters
  AuthEntryStage get authStage => _authStage;
  bool get isSupabaseConfigured => _supabase.isConfigured;
  bool get isSupabaseConnected => _supabase.isConnected;
  SupabaseSyncService get supabaseService => _supabase;
  LocalMedicineNotificationService get medicineNotifications =>
      _medicineNotifications;
  int get scheduledOfflineAlarmsCount => _medicineNotifications.scheduledCount;

  AppRole get activeRole => _activeRole;
  List<WeCareAccount> get accounts => List.unmodifiable(_accounts);
  WeCareAccount get activeAccount => _accounts.firstWhere(
        (a) => a.id == _activeAccountId,
        orElse: () => _accounts.firstWhere(
          (a) => a.role == _activeRole,
          orElse: () => _accounts.first,
        ),
      );
  List<WeCareAccount> accountsForRole(AppRole role) =>
      _accounts.where((a) => a.role == role).toList(growable: false);
  SeniorViewMode get seniorViewMode => _seniorViewMode;
  SeniorSubRoute get seniorSubRoute => _seniorSubRoute;
  bool get isModeLocked => _isModeLocked;
  bool get extraLargeText => _extraLargeText;
  String get localeCode => _localeCode;
  bool get showUpiSandboxTab => _showUpiSandboxTab;
  String? get highlightedControlId => _highlightedControlId;
  String? get highlightedControlLabel => _highlightedControlLabel;

  void setHighlightedControl(String? id, {String? label}) {
    _highlightedControlId = id;
    _highlightedControlLabel = label;
    notifyListeners();
  }

  void clearHighlightedControl() {
    if (_highlightedControlId == null && _highlightedControlLabel == null) return;
    _highlightedControlId = null;
    _highlightedControlLabel = null;
    notifyListeners();
  }

  bool get isVolunteerPendingApproval {
    if (_activeVolunteerKycId == null) return false;
    final found = _kycCandidates.where((c) => c.id == _activeVolunteerKycId);
    if (found.isEmpty) return false;
    return !found.first.approved;
  }

  VolunteerKycCandidate? get activeVolunteerCandidate {
    if (_activeVolunteerKycId == null) {
      return _kycCandidates.first;
    }
    return _kycCandidates.firstWhere(
      (c) => c.id == _activeVolunteerKycId,
      orElse: () => _kycCandidates.first,
    );
  }

  bool get checkedInToday => _checkedInToday;
  String get checkInTimeLabel => _checkInTimeLabel;
  bool get missedCheckInAlertActive => _missedCheckInAlertActive;
  MoodOption get mood => _mood;
  String get moodSyncStatus => _moodSyncStatus;
  bool get restingToday => _restingToday;

  AlarmRingerService get alarmRinger => _alarmRinger;
  bool get isSosAlarmRinging =>
      _alarmRinger.isRinging && _alarmRinger.activeKind == WeCareAlarmKind.sos;
  MedicineItem? get ringingMedicineAlarm =>
      (_alarmRinger.isRinging &&
              _alarmRinger.activeKind == WeCareAlarmKind.medicine)
          ? _alarmRinger.activeMedicine
          : null;

  SosPhase get sosPhase => _sosPhase;
  int get sosSecondsRemaining => _sosSecondsRemaining;
  bool get sirenMuted => _sirenMuted;
  bool get neighbourWhatsAppDispatched => _neighbourWhatsAppDispatched;
  int get sosAlertVersion => _sosAlertVersion;
  String get sosTriggeredAtLabel => _sosTriggeredAtLabel;
  String? get sosRespondedByAdmin => _sosRespondedByAdmin;

  String get activeScamRuleBanner => _activeScamRuleBanner;
  ScamAnalysisResult? get lastScamAnalysis => _lastScamAnalysis;
  List<String> get scamAlertLog => List.unmodifiable(_scamAlertLog);

  int get upiPracticeCompletedCount => _upiPracticeCompletedCount;
  int get cityScamsPrevented => _cityScamsPrevented;
  int get weeklyWisdomExchanges => _weeklyWisdomExchanges;
  List<String> get pendingOfflineMedicineIds =>
      List.unmodifiable(_pendingOfflineMedicineIds);

  MedicalCardInfo get medicalCard => _medicalCard;
  List<MedicineItem> get medicines => List.unmodifiable(_medicines);
  int get takenMedicinesCount => _medicines.where((m) => m.taken).length;
  int get dueMedicinesCount => _medicines.where((m) => !m.taken).length;
  MedicineItem get nextDueMedicine => _medicines.firstWhere(
        (m) => !m.taken,
        orElse: () => _medicines.first,
      );

  List<LinkedNeighbour> get linkedNeighbours =>
      List.unmodifiable(_linkedNeighbours);
  LinkedNeighbour get primaryNeighbour => _linkedNeighbours.first;

  List<ServicePartner> get partners => List.unmodifiable(_partners);
  List<ServiceRequest> get serviceRequests =>
      List.unmodifiable(_serviceRequests);
  List<ServiceRequest> get unpaidChildBills => _serviceRequests
      .where(
        (r) =>
            r.paymentOption == PaymentOption.childPaysRemotely && !r.paidByChild,
      )
      .toList();

  List<SilverWisdomOffer> get wisdomOffers => List.unmodifiable(_wisdomOffers);
  List<WisdomExchangeSession> get volunteerSessions =>
      List.unmodifiable(_volunteerSessions);
  List<GratitudeNote> get gratitudeWall => List.unmodifiable(_gratitudeWall);
  List<VolunteerKycCandidate> get kycCandidates =>
      List.unmodifiable(_kycCandidates);
  List<CommunityEvent> get communityEvents =>
      List.unmodifiable(_communityEvents);
  List<WardSummary> get wardSummaries => List.unmodifiable(_wardSummaries);

  WeatherReport? get currentWeather => _currentWeather;
  bool get isLoadingWeather => _isLoadingWeather;
  String? get weatherNote => _weatherNote;
  ElderCareRoutine? get elderCareRoutine => _elderRoutine;
  bool get isGeneratingRoutine => _isGeneratingRoutine;
  String? get routineStatusMessage => _routineStatusMessage;

  Future<ElderCareRoutine> analyzeMedicalReportAndPublishRoutine({
    String reportNotes = '',
    Uint8List? fileBytes,
    String? fileName,
  }) async {
    _isGeneratingRoutine = true;
    _routineStatusMessage = null;
    notifyListeners();

    var resolvedBytes = fileBytes;
    var resolvedName = fileName;
    if (resolvedBytes != null && resolvedBytes.isNotEmpty) {
      final converted = await ReportPdfConverter.ensurePdf(
        bytes: resolvedBytes,
        fileName: resolvedName ?? 'medical_report',
      );
      resolvedBytes = converted.pdfBytes;
      resolvedName = converted.pdfFileName;
    }

    final result = await _medicalReportAi.analyzeReport(
      patientProfile: _medicalCard,
      uploadedBy: activeAccount.fullName,
      reportNotes: reportNotes,
      fileBytes: resolvedBytes,
      fileName: resolvedName,
      overrideApiKey: _geminiApiKey,
    );

    _elderRoutine = result.routine;
    _routineStatusMessage = result.statusNote;
    _isGeneratingRoutine = false;
    notifyListeners();

    await _prefs?.setString(
      _keyElderRoutineJson,
      jsonEncode(result.routine.toJson()),
    );
    return result.routine;
  }

  Future<void> clearElderRoutine() async {
    _elderRoutine = null;
    _routineStatusMessage = null;
    notifyListeners();
    await _prefs?.remove(_keyElderRoutineJson);
  }

  Future<WeatherReport?> refreshWeather({
    bool requestPermission = true,
  }) async {
    if (_isLoadingWeather) return _currentWeather;
    _isLoadingWeather = true;
    notifyListeners();

    final result = await _weatherService.fetchCurrentWeather(
      requestPermissionIfNeeded: requestPermission,
    );
    _isLoadingWeather = false;
    _weatherNote = result.note;
    if (result.report != null) {
      _currentWeather = result.report;
      await _prefs?.setString(
        _keyWeatherJson,
        jsonEncode(result.report!.toJson()),
      );
    }
    notifyListeners();
    return _currentWeather;
  }

  String _dateKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  String get lastDailyResetDate => _lastDailyResetDate ?? _dateKey(_clock());

  Future<void> initializeServices() async {
    await _medicineNotifications.initialize(
      onMedicineTakenFromNotification: (medId) {
        markMedicineTakenFromNotification(medId);
      },
    );
    await ensureDailyRefresh();
    await _medicineNotifications.syncDailyReminders(_medicines);
    await flushOfflineMedicineQueue();
    _subscribeRemoteSeniorStatus();
    _subscribeRemoteMedicines();
    _subscribeRemoteSos();
    _startMedicineAlarmClock();
  }

  /// Checks whether the calendar date changed since the last intake reset and
  /// refreshes all daily medicine `taken` states + daily check-in when a new day starts.
  Future<bool> ensureDailyRefresh({bool forceReset = false}) async {
    final todayKey = _dateKey(_clock());
    if (!forceReset && _lastDailyResetDate == todayKey) {
      return false;
    }
    _resetDailyIntakeState(todayKey);
    notifyListeners();
    await _persistDailyReset(todayKey);
    return true;
  }

  void _resetDailyIntakeState(String todayKey) {
    _lastDailyResetDate = todayKey;
    for (var i = 0; i < _medicines.length; i++) {
      _medicines[i] = _medicines[i].copyWith(taken: false);
    }
    _checkedInToday = false;
    _restingToday = false;
    _checkInTimeLabel = 'Waiting for morning check-in';
    _missedCheckInAlertActive = false;
    _firedMedicineAlarmKeys.clear();
    _pendingOfflineMedicineIds.clear();
  }

  Future<void> _persistDailyReset(String todayKey) async {
    await _prefs?.setString(_keyLastDailyResetDate, todayKey);
    await _prefs?.setBool(_keyCheckedInToday, false);
    await _prefs?.setBool(_keyRestingToday, false);
    await _prefs?.setStringList(_keyPendingOfflineMedSync, const <String>[]);
    await _persistMedicines();
    for (final med in _medicines) {
      unawaited(
        _supabase.upsertMedicine(
          seniorId: 'senior_narayanan',
          fields: {
            'id': med.id,
            'name': med.name,
            'dosage': med.dosage,
            'slot_label': med.slotLabel,
            'hour_24': med.hour24,
            'minute_60': med.minute,
            'frequency': med.frequency,
            'taken': false,
            'refill_requested': med.refillRequested,
          },
        ),
      );
    }
    unawaited(
      _supabase.upsertSeniorStatus(
        seniorId: 'senior_narayanan',
        fields: {
          'checked_in_today': false,
          'check_in_label': _checkInTimeLabel,
          'missed_checkin_alert': false,
          'resting_today': false,
        },
      ),
    );
  }

  Future<void> resetDailyMedicinesNow() async {
    await ensureDailyRefresh(forceReset: true);
  }

  void _forwardAlarmChange() {
    notifyListeners();
  }

  void _startMedicineAlarmClock() {
    _medicineAlarmTimer?.cancel();
    _medicineAlarmTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _checkDueMedicineAlarms(),
    );
  }

  void _checkDueMedicineAlarms() {
    final todayKey = _dateKey(_clock());
    if (_lastDailyResetDate != null && _lastDailyResetDate != todayKey) {
      unawaited(ensureDailyRefresh());
    }
    if (_authStage != AuthEntryStage.authenticated ||
        (_activeRole != AppRole.senior && _activeRole != AppRole.splitDemo)) {
      return;
    }
    final now = _clock();
    for (final med in _medicines) {
      if (med.taken) continue;
      final lower = med.frequency.toLowerCase();
      final hours = <int>[med.hour24];
      if (lower.contains('twice') || lower.contains('2')) {
        hours.add((med.hour24 + 12) % 24);
      } else if (lower.contains('three') || lower.contains('3')) {
        hours.add((med.hour24 + 6) % 24);
        hours.add((med.hour24 + 12) % 24);
      }
      for (final h in hours) {
        if (now.hour == h && now.minute == med.minute) {
          final fireKey =
              '${med.id}_${now.year}-${now.month}-${now.day}_$h:${med.minute}';
          if (_firedMedicineAlarmKeys.add(fireKey)) {
            triggerMedicineAlarmNow(med);
            return;
          }
        }
      }
    }
  }

  Future<void> triggerMedicineAlarmNow(MedicineItem med) async {
    await _medicineNotifications.showInstantPreviewNotification(med);
    await _alarmRinger.startMedicineAlarm(med);
    notifyListeners();
  }

  Future<void> markRingingMedicineTaken() async {
    final activeMed = ringingMedicineAlarm;
    await _alarmRinger.stopAlarm();
    if (activeMed != null && !activeMed.taken) {
      toggleMedicineTaken(activeMed.id);
    } else {
      notifyListeners();
    }
  }

  Future<void> stopActiveAlarm() async {
    await _alarmRinger.stopAlarm();
    notifyListeners();
  }

  void _subscribeRemoteSeniorStatus() {
    _seniorStatusStreamSub?.cancel();
    final stream = _supabase.streamSeniorStatus('senior_narayanan');
    if (stream == null) return;
    _seniorStatusStreamSub = stream.listen(
      (rows) {
        if (rows.isEmpty) return;
        final row = rows.first;
        var changed = false;
        final moodStr = row['mood'] as String?;
        if (moodStr != null) {
          final parsedMood = MoodOption.values.firstWhere(
            (m) => m.name == moodStr,
            orElse: () => _mood,
          );
          if (parsedMood != _mood) {
            _mood = parsedMood;
            _moodSyncStatus =
                'Synced from DB (${parsedMood.name.toUpperCase()})';
            changed = true;
          }
        }
        final checkedIn = row['checked_in_today'] as bool?;
        if (checkedIn != null && checkedIn != _checkedInToday) {
          _checkedInToday = checkedIn;
          changed = true;
        }
        final label = row['check_in_label'] as String?;
        if (label != null && label != _checkInTimeLabel) {
          _checkInTimeLabel = label;
          changed = true;
        }
        if (changed) {
          notifyListeners();
        }
      },
      onError: (_) {},
    );
  }

  void _subscribeRemoteMedicines() {
    _medicinesStreamSub?.cancel();
    final stream = _supabase.streamSeniorMedicines('senior_narayanan');
    if (stream == null) return;
    _medicinesStreamSub = stream.listen(
      (rows) {
        if (rows.isEmpty && !_hasSeenRemoteMedicines) {
          return;
        }
        _hasSeenRemoteMedicines = true;
        final mapped = rows
            .map((r) {
              final slot = r['slot_label'] as String? ?? '8:00 AM';
              final parsed = parseSlotTime(slot);
              return MedicineItem(
                id: r['id'] as String,
                name: r['name'] as String? ?? 'Medicine',
                dosage: r['dosage'] as String? ?? '',
                slotLabel: slot,
                hour24: (r['hour_24'] as num?)?.toInt() ?? parsed.hour24,
                minute: (r['minute_60'] as num?)?.toInt() ?? parsed.minute,
                frequency: r['frequency'] as String? ?? 'Once daily',
                taken: r['taken'] as bool? ?? false,
                refillRequested: r['refill_requested'] as bool? ?? false,
              );
            })
            .toList()
          ..sort((a, b) =>
              (a.hour24 * 60 + a.minute).compareTo(b.hour24 * 60 + b.minute));

        final existingJson = jsonEncode(_medicines.map((m) => m.toJson()).toList());
        final incomingJson = jsonEncode(mapped.map((m) => m.toJson()).toList());
        if (existingJson != incomingJson) {
          _medicines
            ..clear()
            ..addAll(mapped);
          notifyListeners();
          _persistMedicines();
        }
      },
      onError: (_) {},
    );
  }

  void _subscribeRemoteSos() {
    _sosStreamSub?.cancel();
    final stream = _supabase.streamSeniorSos('senior_narayanan');
    if (stream == null) return;
    _sosStreamSub = stream.listen(
      (rows) {
        if (rows.isEmpty) return;
        final row = rows.first;
        final phase = row['phase'] as String? ?? '';
        if (phase == 'countdown' && _sosPhase == SosPhase.idle) {
          _sosAlertVersion += 1;
          _sosPhase = SosPhase.countdown;
          _sosSecondsRemaining = 3;
          _sosTriggeredAtLabel = _formatClock(DateTime.now());
          _sirenMuted = row['siren_muted'] as bool? ?? false;
          _neighbourWhatsAppDispatched =
              row['whatsapp_dispatched'] as bool? ?? false;
          notifyListeners();
          _maybeNotifyAndRingFamilyOnSos(isCountdown: true);
        } else if (phase == 'active' && _sosPhase != SosPhase.active) {
          if (_sosPhase == SosPhase.idle) {
            _sosAlertVersion += 1;
            _sosTriggeredAtLabel = _formatClock(DateTime.now());
          }
          _sosPhase = SosPhase.active;
          _sosSecondsRemaining = 0;
          _sirenMuted = row['siren_muted'] as bool? ?? false;
          _neighbourWhatsAppDispatched =
              row['whatsapp_dispatched'] as bool? ?? false;
          notifyListeners();
          _maybeNotifyAndRingFamilyOnSos(isCountdown: false);
        } else if (phase == 'resolved' && _sosPhase != SosPhase.idle) {
          _sosTimer?.cancel();
          _sosPhase = SosPhase.idle;
          _sosSecondsRemaining = 3;
          _sosRespondedByAdmin = null;
          _alarmRinger.stopAlarm();
          notifyListeners();
        }
      },
      onError: (_) {},
    );
  }

  String _formatClock(DateTime dt) {
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour12:$min $period';
  }

  void _hydrateFromPrefs() {
    final prefs = _prefs;
    if (prefs == null) return;
    final modeStr = prefs.getString(_keyViewMode);
    if (modeStr == 'intermediate') {
      _seniorViewMode = SeniorViewMode.intermediate;
    } else if (modeStr == 'simple') {
      _seniorViewMode = SeniorViewMode.simple;
    }
    _isModeLocked = prefs.getBool(_keyModeLocked) ?? false;
    _localeCode = prefs.getString(_keyLocaleCode) ?? 'en';
    _restingToday = prefs.getBool(_keyRestingToday) ?? false;
    _checkedInToday = prefs.getBool(_keyCheckedInToday) ?? false;
    if (_checkedInToday) {
      _checkInTimeLabel = 'Checked in today at 8:15 AM';
    }
    final moodStr = prefs.getString(_keyMood);
    if (moodStr != null) {
      _mood = MoodOption.values.firstWhere(
        (m) => m.name == moodStr,
        orElse: () => MoodOption.happy,
      );
      _moodSyncStatus = 'Saved (${_mood.name.toUpperCase()})';
    }

    final medsRaw = prefs.getString(_keyMedicinesJson);
    if (medsRaw != null && medsRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(medsRaw) as List<dynamic>;
        _medicines
          ..clear()
          ..addAll(
            decoded.map(
              (e) => MedicineItem.fromJson(e as Map<String, dynamic>),
            ),
          );
      } catch (_) {}
    }

    final nbrRaw = prefs.getString(_keyNeighboursJson);
    if (nbrRaw != null && nbrRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(nbrRaw) as List<dynamic>;
        _linkedNeighbours
          ..clear()
          ..addAll(
            decoded.map(
              (e) => LinkedNeighbour.fromJson(e as Map<String, dynamic>),
            ),
          );
      } catch (_) {}
    }

    final pendingList = prefs.getStringList(_keyPendingOfflineMedSync);
    if (pendingList != null) {
      _pendingOfflineMedicineIds
        ..clear()
        ..addAll(pendingList);
    }

    final todayKey = _dateKey(_clock());
    _lastDailyResetDate = prefs.getString(_keyLastDailyResetDate);
    if (_lastDailyResetDate != null && _lastDailyResetDate != todayKey) {
      // Calendar date rolled over -> reset daily medicine intake & check-in.
      _resetDailyIntakeState(todayKey);
      unawaited(_persistDailyReset(todayKey));
    } else if (_lastDailyResetDate == null) {
      if (medsRaw != null && _medicines.any((m) => m.taken)) {
        // Migrating from older build without reset date tracking: start fresh today.
        _resetDailyIntakeState(todayKey);
        unawaited(_persistDailyReset(todayKey));
      } else {
        _lastDailyResetDate = todayKey;
        unawaited(prefs.setString(_keyLastDailyResetDate, todayKey));
      }
    }

    final savedGeminiKey = prefs.getString(_keyGeminiApiKey);
    if (savedGeminiKey != null && savedGeminiKey.trim().isNotEmpty) {
      _geminiApiKey = savedGeminiKey.trim();
    }
    final savedProvider = prefs.getString(_keyAiProvider);
    if (savedProvider != null) {
      _aiProvider = VoiceAiProvider.values.firstWhere(
        (p) => p.name == savedProvider,
        orElse: () => VoiceAiProvider.gemini,
      );
    }

    final accountsRaw = prefs.getString(_keyAccountsJson);
    if (accountsRaw != null && accountsRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(accountsRaw) as List<dynamic>;
        if (decoded.isNotEmpty) {
          _accounts
            ..clear()
            ..addAll(
              decoded.map((e) {
                var acc = WeCareAccount.fromJson(e as Map<String, dynamic>);
                // Backfill demo credential hashes if migrating from an older build.
                if (acc.id == 'acc_senior_narayanan' && acc.pinHash == null) {
                  acc = acc.copyWith(
                    pinHash:
                        AuthSecurity.hashSecret('1234', salt: 'seed_harry_pin'),
                  );
                } else if (acc.id == 'acc_family_meera' &&
                    acc.passwordHash == null) {
                  acc = acc.copyWith(
                    passwordHash: AuthSecurity.hashSecret(
                      'wecare123',
                      salt: 'seed_surya_pw',
                    ),
                  );
                } else if (acc.id == 'acc_admin_ward12' &&
                    acc.passwordHash == null) {
                  acc = acc.copyWith(
                    passwordHash: AuthSecurity.hashSecret(
                      'wecare123',
                      salt: 'seed_admin_pw',
                    ),
                  );
                }
                return acc;
              }),
            );
        }
      } catch (_) {}
    }

    if (prefs.getBool(_keyAuthenticated) == true) {
      final savedAccountId = prefs.getString(_keyActiveAccountId);
      final matched = _accounts.where((a) => a.id == savedAccountId);
      if (matched.isNotEmpty) {
        _activeAccountId = matched.first.id;
        _activeRole = matched.first.role;
      }
      _authStage = AuthEntryStage.authenticated;
    }

    final weatherRaw = prefs.getString(_keyWeatherJson);
    if (weatherRaw != null && weatherRaw.isNotEmpty) {
      try {
        _currentWeather = WeatherReport.fromJson(
          jsonDecode(weatherRaw) as Map<String, dynamic>,
        );
      } catch (_) {}
    }

    final routineRaw = prefs.getString(_keyElderRoutineJson);
    if (routineRaw != null && routineRaw.isNotEmpty) {
      try {
        _elderRoutine = ElderCareRoutine.fromJson(
          jsonDecode(routineRaw) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
  }

  Future<void> _persistAccounts() async {
    await _prefs?.setString(
      _keyAccountsJson,
      jsonEncode(_accounts.map((a) => a.toJson()).toList()),
    );
  }

  Future<void> _persistSession() async {
    await _prefs?.setBool(
      _keyAuthenticated,
      _authStage == AuthEntryStage.authenticated,
    );
    await _prefs?.setString(_keyActiveAccountId, _activeAccountId);
  }

  Future<void> _clearSession() async {
    await _prefs?.setBool(_keyAuthenticated, false);
  }

  String get geminiApiKey => _geminiApiKey;
  VoiceAiProvider get aiProvider => _aiProvider;

  Future<void> setGeminiApiKey(String key) async {
    _geminiApiKey = key.trim();
    notifyListeners();
    await _prefs?.setString(_keyGeminiApiKey, _geminiApiKey);
  }

  Future<void> setAiProvider(VoiceAiProvider provider) async {
    _aiProvider = provider;
    notifyListeners();
    await _prefs?.setString(_keyAiProvider, provider.name);
  }

  VoiceElderContext buildVoiceContext({
    bool hasPendingConfirmation = false,
    String? pendingConfirmationSummary,
  }) {
    final medsSummary = _medicines
        .map((m) => '${m.name} at ${m.slotLabel} (${m.taken ? "taken" : "due"})')
        .join('; ');
    final nbrsSummary = _linkedNeighbours.map((n) => n.name).join(', ');
    final partnersSummary =
        _partners.map((p) => '${p.name} (${p.fixedRateLabel})').join(', ');

    return VoiceElderContext(
      seniorName: _medicalCard.seniorName,
      dueMedicinesCount: dueMedicinesCount,
      nextMedicineName: nextDueMedicine.name,
      medicinesSummary: medsSummary,
      neighboursSummary: nbrsSummary,
      partnersSummary: partnersSummary,
      checkedInToday: _checkedInToday,
      restingToday: _restingToday,
      sosActive: _sosPhase != SosPhase.idle,
      localeCode: _localeCode,
      viewMode: _seniorViewMode,
      hasPendingConfirmation: hasPendingConfirmation,
      pendingConfirmationSummary: pendingConfirmationSummary,
    );
  }

  Future<void> _persistMedicines() async {
    final todayKey = _dateKey(_clock());
    _lastDailyResetDate ??= todayKey;
    await _prefs?.setString(_keyLastDailyResetDate, _lastDailyResetDate!);
    await _prefs?.setString(
      _keyMedicinesJson,
      jsonEncode(_medicines.map((m) => m.toJson()).toList()),
    );
    await _medicineNotifications.syncDailyReminders(_medicines);
  }

  Future<void> _persistNeighbours() async {
    await _prefs?.setString(
      _keyNeighboursJson,
      jsonEncode(_linkedNeighbours.map((n) => n.toJson()).toList()),
    );
  }

  // Onboarding & Auth Navigation
  String? get pendingSeniorOtpCode => _pendingSeniorOtpCode;

  void setAuthStage(AuthEntryStage stage) {
    _authStage = stage;
    notifyListeners();
  }

  Future<void> _activateAuthenticatedAccount(WeCareAccount account) async {
    _activeAccountId = account.id;
    _activeRole = account.role;
    _authStage = AuthEntryStage.authenticated;
    if (account.role == AppRole.senior) {
      _seniorSubRoute = SeniorSubRoute.home;
    }
    notifyListeners();
    await _persistSession();
    _handleRoleTransition(account.role);
  }

  void enterPresenterDemo({AppRole role = AppRole.senior}) {
    _activeRole = role;
    _seniorSubRoute = SeniorSubRoute.home;
    _authStage = AuthEntryStage.authenticated;
    notifyListeners();
    unawaited(_persistSession());
    _handleRoleTransition(role);
  }

  Future<void> signOutToWelcome() async {
    await _supabase.signOut();
    _pendingSeniorOtpCode = null;
    _pendingSeniorOtpPhone = null;
    _authStage = AuthEntryStage.welcome;
    _seniorSubRoute = SeniorSubRoute.home;
    notifyListeners();
    await _clearSession();
  }

  /// Generates and stores a verification OTP for the given 10-digit mobile number.
  /// Returns a validation error message, or `null` when the OTP is ready.
  String? requestSeniorOtp(String rawPhone) {
    if (!AuthSecurity.isValidPhone(rawPhone)) {
      return 'Please enter a valid 10-digit mobile number.';
    }
    _pendingSeniorOtpPhone = AuthSecurity.formatIndianPhone(rawPhone);
    _pendingSeniorOtpCode = AuthSecurity.generateOtpCode();
    notifyListeners();
    return null;
  }

  /// Verifies the OTP against the issued challenge and signs the senior in.
  Future<String?> verifySeniorOtpAndSignIn({
    required String rawPhone,
    required String otp,
    SeniorViewMode? preferredMode,
  }) async {
    if (!AuthSecurity.isValidPhone(rawPhone)) {
      return 'Please enter a valid 10-digit mobile number.';
    }
    final normalizedPhone = AuthSecurity.formatIndianPhone(rawPhone);
    if (_pendingSeniorOtpCode == null ||
        _pendingSeniorOtpPhone != normalizedPhone) {
      return 'Tap "Send OTP" first to get a 4-digit verification code for this number.';
    }
    if (otp.trim() != _pendingSeniorOtpCode) {
      return 'Incorrect OTP code. Please check the 4-digit code shown above and try again.';
    }

    _pendingSeniorOtpCode = null;
    _pendingSeniorOtpPhone = null;
    if (preferredMode != null) {
      _seniorViewMode = preferredMode;
    }

    final existing = accountsForRole(AppRole.senior).where(
      (a) => AuthSecurity.identifiersMatch(a.contact, normalizedPhone),
    );
    late final WeCareAccount account;
    if (existing.isNotEmpty) {
      account = existing.first;
    } else {
      account = WeCareAccount(
        id: 'acc_senior_${DateTime.now().millisecondsSinceEpoch}',
        fullName: _medicalCard.seniorName,
        role: AppRole.senior,
        contact: normalizedPhone,
        wardLabel: _medicalCard.address,
        subtitle: 'Senior Account • Mobile App',
      );
      _accounts.add(account);
      await _persistAccounts();
    }

    await _supabase.signInWithQrOrOtpDemo();
    await _activateAuthenticatedAccount(account);
    return null;
  }

  /// Signs a senior in using their registered mobile number + 4-digit Quick PIN.
  Future<String?> verifySeniorPinAndSignIn({
    required String rawPhone,
    required String pin,
    SeniorViewMode? preferredMode,
  }) async {
    if (!AuthSecurity.isValidPhone(rawPhone)) {
      return 'Please enter a valid 10-digit mobile number.';
    }
    final pinError = AuthSecurity.validatePin(pin);
    if (pinError != null) {
      return pinError;
    }
    final normalizedPhone = AuthSecurity.formatIndianPhone(rawPhone);
    final matches = accountsForRole(AppRole.senior).where(
      (a) => AuthSecurity.identifiersMatch(a.contact, normalizedPhone),
    );
    if (matches.isEmpty) {
      return 'No Senior account found for $normalizedPhone. Use "Send OTP" or create a new Senior account.';
    }
    final account = matches.first;
    if (!AuthSecurity.verifySecret(pin.trim(), account.pinHash)) {
      return 'Incorrect 4-digit PIN. Please try again or sign in with OTP.';
    }
    if (preferredMode != null) {
      _seniorViewMode = preferredMode;
    }
    await _activateAuthenticatedAccount(account);
    return null;
  }

  /// Instant Family QR pairing sign-in for Seniors who cannot type passwords.
  Future<void> completeSeniorSignIn({SeniorViewMode? preferredMode}) async {
    await _supabase.signInWithQrOrOtpDemo();
    if (preferredMode != null) {
      _seniorViewMode = preferredMode;
    }
    final seniors = accountsForRole(AppRole.senior);
    if (seniors.isNotEmpty) {
      await _activateAuthenticatedAccount(seniors.first);
    } else {
      _activeRole = AppRole.senior;
      _seniorSubRoute = SeniorSubRoute.home;
      _authStage = AuthEntryStage.authenticated;
      notifyListeners();
      await _persistSession();
    }
  }

  /// Registers a new Senior account through the 3-step assisted onboarding wizard.
  Future<String?> completeSeniorOnboarding({
    required String name,
    required int age,
    required String localeCode,
    required SeniorViewMode viewMode,
    required String bloodGroup,
    required String conditions,
    required String allergies,
    required String address,
    required String neighbourName,
    required String neighbourPhone,
    required String emergencyContactName,
    required String emergencyContactPhone,
    String? seniorPhone,
    String? quickPin,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.length < 2) {
      return 'Please enter the senior\'s full name.';
    }
    if (age < 40 || age > 120) {
      return 'Please enter a valid age between 40 and 120.';
    }

    final rawPhone =
        (seniorPhone != null && seniorPhone.trim().isNotEmpty)
            ? seniorPhone.trim()
            : emergencyContactPhone.trim();
    if (!AuthSecurity.isValidPhone(rawPhone)) {
      return 'Please enter a valid 10-digit mobile number for the Senior account.';
    }
    final normalizedSeniorPhone = AuthSecurity.formatIndianPhone(rawPhone);

    String? pinHash;
    if (quickPin != null && quickPin.trim().isNotEmpty) {
      final pinError = AuthSecurity.validatePin(quickPin);
      if (pinError != null) {
        return pinError;
      }
      pinHash = AuthSecurity.hashSecret(quickPin.trim());
    }

    final existingSenior = accountsForRole(AppRole.senior).where(
      (a) => AuthSecurity.identifiersMatch(a.contact, normalizedSeniorPhone),
    );
    if (existingSenior.isNotEmpty) {
      return 'A Senior account with mobile number $normalizedSeniorPhone already exists. Please Sign In instead.';
    }

    final normalizedEmergencyPhone = AuthSecurity.isValidPhone(emergencyContactPhone)
        ? AuthSecurity.formatIndianPhone(emergencyContactPhone)
        : normalizedSeniorPhone;

    _medicalCard = _medicalCard.copyWith(
      seniorName: trimmedName,
      age: age,
      bloodGroup: bloodGroup,
      conditions: conditions,
      allergies: allergies,
      address: address,
      emergencyContactName: emergencyContactName,
      emergencyContactPhone: normalizedEmergencyPhone,
    );
    _localeCode = localeCode;
    _seniorViewMode = viewMode;
    if (neighbourName.trim().isNotEmpty && neighbourPhone.trim().isNotEmpty) {
      _linkedNeighbours.insert(
        0,
        LinkedNeighbour(
          id: 'nbr_${DateTime.now().millisecondsSinceEpoch}',
          name: neighbourName.trim(),
          phone: AuthSecurity.isValidPhone(neighbourPhone)
              ? AuthSecurity.formatIndianPhone(neighbourPhone)
              : neighbourPhone.trim(),
          distanceLabel: 'Next Door',
          houseLabel: 'Linked in Setup',
          isPrimary: true,
        ),
      );
      await _persistNeighbours();
    }
    final accountId = 'acc_senior_${DateTime.now().millisecondsSinceEpoch}';
    final account = WeCareAccount(
      id: accountId,
      fullName: '$trimmedName ($age)',
      role: AppRole.senior,
      contact: normalizedSeniorPhone,
      wardLabel: address,
      subtitle: 'Senior Account • Mobile App',
      pinHash: pinHash,
    );
    _accounts.add(account);
    await _persistAccounts();
    await _activateAuthenticatedAccount(account);
    await _supabase.upsertSeniorStatus(
      seniorId: accountId,
      fields: {
        'name': _medicalCard.seniorName,
        'age': _medicalCard.age,
        'blood_group': _medicalCard.bloodGroup,
        'conditions': _medicalCard.conditions,
        'allergies': _medicalCard.allergies,
        'address': _medicalCard.address,
        'view_mode': viewMode.name,
        'locale_code': localeCode,
      },
    );
    return null;
  }

  Future<void> switchToAccount(WeCareAccount account) async {
    await _activateAuthenticatedAccount(account);
  }

  /// Registers a validated Family Member or Admin/Volunteer account.
  /// Returns a user-facing validation/backend error message, or `null` on success.
  Future<String?> registerAccount({
    required String fullName,
    required AppRole role,
    required String contact,
    required String wardLabel,
    required String password,
    required String confirmPassword,
    bool volunteerPendingKyc = false,
    String? kycSummary,
  }) async {
    final trimmedName = fullName.trim();
    if (trimmedName.length < 2) {
      return 'Please enter your full name (at least 2 characters).';
    }
    if (!AuthSecurity.isValidEmailOrPhone(contact)) {
      return 'Please enter a valid email address or 10-digit mobile number.';
    }
    final passwordError = AuthSecurity.validatePassword(password);
    if (passwordError != null) {
      return passwordError;
    }
    if (password != confirmPassword) {
      return 'Password and Confirm Password do not match.';
    }

    final normalizedContact = AuthSecurity.normalizeIdentifier(contact);
    final formattedContact = AuthSecurity.isValidPhone(contact)
        ? AuthSecurity.formatIndianPhone(contact)
        : normalizedContact;

    final duplicate = accountsForRole(role).where(
      (a) => AuthSecurity.identifiersMatch(a.contact, normalizedContact),
    );
    if (duplicate.isNotEmpty) {
      return 'An account for "$formattedContact" already exists. Please switch to Sign In.';
    }

    if (_supabase.isConnected && formattedContact.contains('@')) {
      final supabaseError = await _supabase.signUpWithEmail(
        email: formattedContact,
        password: password,
        fullName: trimmedName,
        role: role == AppRole.admin ? 'rwa_admin' : role.name,
      );
      if (supabaseError != null) {
        return supabaseError;
      }
    }

    final trimmedWard =
        wardLabel.trim().isEmpty ? 'Indiranagar Ward 12' : wardLabel.trim();
    final id = 'acc_${role.name}_${DateTime.now().millisecondsSinceEpoch}';
    final account = WeCareAccount(
      id: id,
      fullName: trimmedName,
      role: role,
      contact: formattedContact,
      wardLabel: trimmedWard,
      subtitle: role == AppRole.child
          ? 'Family Member Account • Mobile App'
          : volunteerPendingKyc
              ? 'Admin Account (Pending RWA KYC) • Desktop App'
              : 'Admin Account (Volunteer + RWA) • Desktop App',
      approved: !volunteerPendingKyc,
      passwordHash: AuthSecurity.hashSecret(password),
    );
    _accounts.add(account);
    await _persistAccounts();

    if (volunteerPendingKyc) {
      final kycId = 'kyc_${DateTime.now().millisecondsSinceEpoch}';
      final summaryText = (kycSummary == null || kycSummary.trim().isEmpty)
          ? 'Submitted via Admin Account Registration'
          : kycSummary.trim();
      final candidate = VolunteerKycCandidate(
        id: kycId,
        name: trimmedName,
        roleLabel: 'Volunteer & Community Admin • Silver Wisdom & Escort Hub',
        addressLabel: trimmedWard,
        verificationSummary: summaryText,
        approved: false,
      );
      _kycCandidates.insert(0, candidate);
      _activeVolunteerKycId = kycId;
      await _supabase.insertVolunteerKyc({
        'id': kycId,
        'name': candidate.name,
        'role_label': candidate.roleLabel,
        'address_label': candidate.addressLabel,
        'verification_summary': candidate.verificationSummary,
        'approved': false,
      });
    }

    await _activateAuthenticatedAccount(account);
    return null;
  }

  /// Signs in a Family Member or Admin using verified credentials.
  /// Returns a user-facing error message, or `null` on success.
  Future<String?> signInWithCredentials({
    required AppRole role,
    required String identifier,
    required String password,
  }) async {
    final trimmedId = identifier.trim();
    if (trimmedId.isEmpty) {
      return 'Please enter your registered email address or 10-digit mobile number.';
    }
    if (!AuthSecurity.isValidEmailOrPhone(trimmedId)) {
      return 'Please enter a valid email address or 10-digit mobile number.';
    }
    if (password.isEmpty) {
      return 'Please enter your password.';
    }

    final normalizedId = AuthSecurity.normalizeIdentifier(trimmedId);
    final roleAccounts = accountsForRole(role);
    final matching = roleAccounts.where(
      (a) => AuthSecurity.identifiersMatch(a.contact, normalizedId),
    );

    if (_supabase.isConnected && normalizedId.contains('@')) {
      final supabaseError = await _supabase.signInWithEmail(
        email: normalizedId,
        password: password,
      );
      if (supabaseError != null) {
        return supabaseError;
      }
      // If Supabase authenticated a valid cloud user without a local cache yet:
      if (matching.isEmpty) {
        final cloudMirror = WeCareAccount(
          id: 'acc_${role.name}_${DateTime.now().millisecondsSinceEpoch}',
          fullName: normalizedId.split('@').first,
          role: role,
          contact: normalizedId,
          wardLabel: 'Indiranagar Ward 12',
          subtitle: role == AppRole.child
              ? 'Family Member Account • Mobile App'
              : 'Admin Account (Volunteer + RWA) • Desktop App',
          passwordHash: AuthSecurity.hashSecret(password),
        );
        _accounts.add(cloudMirror);
        await _persistAccounts();
        await _activateAuthenticatedAccount(cloudMirror);
        return null;
      }
    }

    if (matching.isEmpty) {
      final roleLabel =
          role == AppRole.child ? 'Family Member' : 'Admin / Volunteer';
      return 'No $roleLabel account found for "$trimmedId". Check your details or Create Account.';
    }

    final account = matching.first;
    if (!AuthSecurity.verifySecret(password, account.passwordHash)) {
      return 'Incorrect password. Please try again.';
    }

    await _activateAuthenticatedAccount(account);
    return null;
  }

  Future<WeCareAccount> createAccount({
    required String fullName,
    required AppRole role,
    required String contact,
    required String wardLabel,
    String? password,
    bool volunteerPendingKyc = false,
  }) async {
    final trimmedName = fullName.trim().isEmpty
        ? (role == AppRole.child ? 'Family Caregiver' : 'Ward Admin')
        : fullName.trim();
    final trimmedContact = contact.trim();
    final trimmedWard =
        wardLabel.trim().isEmpty ? 'Indiranagar Ward 12' : wardLabel.trim();

    if (_supabase.isConnected &&
        trimmedContact.contains('@') &&
        password != null &&
        password.trim().isNotEmpty) {
      await _supabase.signUpWithEmail(
        email: trimmedContact,
        password: password,
        fullName: trimmedName,
        role: role == AppRole.admin ? 'rwa_admin' : role.name,
      );
    }

    final id = 'acc_${role.name}_${DateTime.now().millisecondsSinceEpoch}';
    final account = WeCareAccount(
      id: id,
      fullName: trimmedName,
      role: role,
      contact: trimmedContact,
      wardLabel: trimmedWard,
      subtitle: role == AppRole.child
          ? 'Family Member Account • Mobile App'
          : role == AppRole.admin
              ? 'Admin Account (Volunteer + RWA) • Desktop App'
              : 'Senior Account • Mobile App',
      approved: !volunteerPendingKyc,
      passwordHash: (password != null && password.isNotEmpty)
          ? AuthSecurity.hashSecret(password)
          : null,
    );
    _accounts.add(account);
    await _persistAccounts();

    if (volunteerPendingKyc) {
      final kycId = 'kyc_${DateTime.now().millisecondsSinceEpoch}';
      final candidate = VolunteerKycCandidate(
        id: kycId,
        name: trimmedName,
        roleLabel: 'Volunteer & Community Admin • Silver Wisdom & Escort Hub',
        addressLabel: trimmedWard,
        verificationSummary: 'Submitted via Admin Account Registration',
        approved: false,
      );
      _kycCandidates.insert(0, candidate);
      _activeVolunteerKycId = kycId;
    }

    await _activateAuthenticatedAccount(account);
    return account;
  }

  Future<String?> signInRole({
    required AppRole role,
    String? email,
    String? password,
  }) async {
    if (email != null && password != null) {
      return signInWithCredentials(
        role: role,
        identifier: email,
        password: password,
      );
    }
    final matching = accountsForRole(role);
    if (matching.isEmpty) {
      return 'No account available for this role.';
    }
    await _activateAuthenticatedAccount(matching.first);
    return null;
  }

  Future<void> registerVolunteerWithKyc({
    required String name,
    required String addressLabel,
    required String verificationSummary,
    String contact = 'volunteer@ward12rwa.org',
    String? password,
  }) async {
    final id = 'kyc_${DateTime.now().millisecondsSinceEpoch}';
    final candidate = VolunteerKycCandidate(
      id: id,
      name: name.trim(),
      roleLabel: 'Volunteer & Community Admin • Silver Wisdom & Escort Hub',
      addressLabel: addressLabel.trim(),
      verificationSummary: verificationSummary.trim(),
      approved: false,
    );
    _kycCandidates.insert(0, candidate);
    _activeVolunteerKycId = id;
    final accId = 'acc_admin_${DateTime.now().millisecondsSinceEpoch}';
    final account = WeCareAccount(
      id: accId,
      fullName: candidate.name,
      role: AppRole.admin,
      contact: contact.trim(),
      wardLabel: candidate.addressLabel,
      subtitle: 'Admin Account (Pending RWA KYC) • Desktop App',
      approved: false,
      passwordHash: (password != null && password.isNotEmpty)
          ? AuthSecurity.hashSecret(password)
          : null,
    );
    _accounts.add(account);
    await _persistAccounts();
    await _activateAuthenticatedAccount(account);
    await _supabase.insertVolunteerKyc({
      'id': id,
      'name': candidate.name,
      'role_label': candidate.roleLabel,
      'address_label': candidate.addressLabel,
      'verification_summary': candidate.verificationSummary,
      'approved': false,
    });
  }

  void setActiveRole(AppRole role) {
    if (_activeRole == role && _authStage == AuthEntryStage.authenticated) {
      return;
    }
    _activeRole = role;
    _authStage = AuthEntryStage.authenticated;
    final matching = accountsForRole(role);
    if (matching.isNotEmpty) {
      _activeAccountId = matching.first.id;
    }
    if (role == AppRole.senior) {
      _seniorSubRoute = SeniorSubRoute.home;
    }
    notifyListeners();
    _handleRoleTransition(role);
  }

  void _handleRoleTransition(AppRole role) {
    if (role == AppRole.senior) {
      if (_alarmRinger.activeKind == WeCareAlarmKind.sos) {
        _alarmRinger.stopAlarm();
      }
      return;
    }
    if (_sosPhase != SosPhase.idle) {
      _maybeNotifyAndRingFamilyOnSos(
        isCountdown: _sosPhase == SosPhase.countdown,
      );
    }
  }

  void setSeniorSubRoute(SeniorSubRoute route) {
    if (_seniorSubRoute == route) return;
    _seniorSubRoute = route;
    notifyListeners();
  }

  void setShowUpiSandboxTab(bool showUpi) {
    if (_showUpiSandboxTab == showUpi) return;
    _showUpiSandboxTab = showUpi;
    notifyListeners();
  }

  /// Sets senior mode directly (e.g. by Child/Admin or confirmed Senior switch).
  Future<void> setSeniorViewMode(
    SeniorViewMode mode, {
    bool bypassLock = false,
  }) async {
    if (_isModeLocked && !bypassLock) return;
    _seniorViewMode = mode;
    _seniorSubRoute = SeniorSubRoute.home;
    notifyListeners();
    await _prefs?.setString(_keyViewMode, mode.name);
    await _supabase.upsertSeniorStatus(
      seniorId: 'senior_narayanan',
      fields: {'view_mode': mode.name},
    );
  }

  Future<void> setModeLocked(bool locked) async {
    _isModeLocked = locked;
    notifyListeners();
    await _prefs?.setBool(_keyModeLocked, locked);
    await _supabase.upsertSeniorStatus(
      seniorId: 'senior_narayanan',
      fields: {'is_mode_locked': locked},
    );
  }

  void setExtraLargeText(bool enabled) {
    _extraLargeText = enabled;
    notifyListeners();
  }

  Future<void> setLocaleCode(String code) async {
    if (!const ['en', 'hi', 'ml', 'ta'].contains(code)) return;
    _localeCode = code;
    notifyListeners();
    await _prefs?.setString(_keyLocaleCode, code);
  }

  Future<void> logWellnessGood() async {
    _checkedInToday = true;
    _missedCheckInAlertActive = false;
    _checkInTimeLabel = 'Checked in today — Family notified';
    notifyListeners();
    await _prefs?.setBool(_keyCheckedInToday, true);
    await _supabase.upsertSeniorStatus(
      seniorId: 'senior_narayanan',
      fields: {
        'name': _medicalCard.seniorName,
        'checked_in_today': true,
        'check_in_label': _checkInTimeLabel,
        'missed_checkin_alert': false,
        'mood': _mood.name,
      },
    );
  }

  Future<void> setMood(MoodOption option) async {
    _mood = option;
    _moodSyncStatus = 'Saving ${option.name.toUpperCase()}...';
    notifyListeners();
    await _prefs?.setString(_keyMood, option.name);
    final err = await _supabase.upsertSeniorStatus(
      seniorId: 'senior_narayanan',
      fields: {
        'name': _medicalCard.seniorName,
        'mood': option.name,
        'checked_in_today': _checkedInToday,
        'check_in_label': _checkInTimeLabel,
      },
    );
    if (!_supabase.isConnected) {
      _moodSyncStatus =
          'Saved (${option.name.toUpperCase()}) • Shared locally';
    } else if (err == null) {
      _moodSyncStatus =
          'Saved & Synced to DB (${option.name.toUpperCase()})';
    } else {
      _moodSyncStatus =
          'Saved locally (${option.name.toUpperCase()}) • Run schema.sql for DB sync';
    }
    notifyListeners();
  }

  void simulateMissedCheckIn() {
    _checkedInToday = false;
    _missedCheckInAlertActive = true;
    _checkInTimeLabel = 'Missed 10:30 AM cutoff — Neighbour & Child alerted';
    notifyListeners();
    _supabase.upsertSeniorStatus(
      seniorId: 'senior_narayanan',
      fields: {
        'checked_in_today': false,
        'check_in_label': _checkInTimeLabel,
        'missed_checkin_alert': true,
      },
    );
  }

  void toggleMedicineTaken(String medicineId) {
    final index = _medicines.indexWhere((m) => m.id == medicineId);
    if (index == -1) return;
    final current = _medicines[index];
    final updated = current.copyWith(taken: !current.taken);
    _medicines[index] = updated;
    if (updated.taken && !_pendingOfflineMedicineIds.contains(updated.id)) {
      _pendingOfflineMedicineIds.add(updated.id);
    }
    notifyListeners();
    _persistMedicines();
    flushOfflineMedicineQueue();
  }

  void markMedicineTakenFromNotification(String medicineId) {
    final index = _medicines.indexWhere((m) => m.id == medicineId);
    if (index == -1) return;
    if (!_medicines[index].taken) {
      toggleMedicineTaken(medicineId);
    }
  }

  void markNextMedicineTaken() {
    final next = nextDueMedicine;
    if (!next.taken) {
      toggleMedicineTaken(next.id);
    }
  }

  /// Parses human clock text like "2:05 PM", "2.05pm", or "14:05".
  static ({int hour24, int minute}) parseSlotTime(String raw) {
    final normalized = raw.replaceAll('\u202F', ' ').replaceAll('\u00A0', ' ');
    final match = RegExp(
      r'^\s*(\d{1,2})(?:[:.](\d{1,2}))?\s*(AM|PM)?\s*$',
      caseSensitive: false,
    ).firstMatch(normalized);
    if (match == null) return (hour24: 8, minute: 0);
    var hour = int.tryParse(match.group(1) ?? '') ?? 8;
    final minute = int.tryParse(match.group(2) ?? '0') ?? 0;
    final ampm = match.group(3)?.toUpperCase();
    if (ampm == 'PM' && hour < 12) hour += 12;
    if (ampm == 'AM' && hour == 12) hour = 0;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      return (hour24: 8, minute: 0);
    }
    return (hour24: hour, minute: minute);
  }

  /// Remote Medicine Editor used by Daughter Meera in Child Dashboard.
  /// Saves locally + schedules phone alarms immediately, then syncs to DB.
  Future<String> addOrUpdateMedicine({
    String? existingId,
    required String name,
    required String dosage,
    required String slotLabel,
    required int hour24,
    required int minute,
    String frequency = 'Once daily',
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      return 'Medicine name is required.';
    }
    final cleanDosage = dosage.trim().isEmpty ? '1 Tablet' : dosage.trim();
    final cleanSlot = slotLabel.trim().isEmpty ? '8:00 AM' : slotLabel.trim();
    final cleanFreq =
        frequency.trim().isEmpty ? 'Once daily' : frequency.trim();

    late final MedicineItem savedItem;
    if (existingId != null) {
      final index = _medicines.indexWhere((m) => m.id == existingId);
      if (index != -1) {
        savedItem = _medicines[index].copyWith(
          name: cleanName,
          dosage: cleanDosage,
          slotLabel: cleanSlot,
          hour24: hour24,
          minute: minute,
          frequency: cleanFreq,
          taken: false,
        );
        _medicines[index] = savedItem;
        _firedMedicineAlarmKeys.removeWhere((k) => k.startsWith('${existingId}_'));
      } else {
        savedItem = MedicineItem(
          id: existingId,
          name: cleanName,
          dosage: cleanDosage,
          slotLabel: cleanSlot,
          hour24: hour24,
          minute: minute,
          frequency: cleanFreq,
          taken: false,
        );
        _medicines.add(savedItem);
      }
    } else {
      savedItem = MedicineItem(
        id: 'med_${DateTime.now().millisecondsSinceEpoch}',
        name: cleanName,
        dosage: cleanDosage,
        slotLabel: cleanSlot,
        hour24: hour24,
        minute: minute,
        frequency: cleanFreq,
        taken: false,
      );
      _medicines.add(savedItem);
    }

    notifyListeners();
    await _persistMedicines();
    _checkDueMedicineAlarms();

    if (!_supabase.isConnected) {
      return 'Alarm scheduled locally ($cleanSlot).';
    }

    try {
      final err = await _supabase
          .upsertMedicine(
            seniorId: 'senior_narayanan',
            fields: {
              'id': savedItem.id,
              'name': savedItem.name,
              'dosage': savedItem.dosage,
              'slot_label': savedItem.slotLabel,
              'hour_24': savedItem.hour24,
              'minute_60': savedItem.minute,
              'frequency': savedItem.frequency,
              'taken': savedItem.taken,
              'refill_requested': savedItem.refillRequested,
            },
          )
          .timeout(const Duration(seconds: 4));
      if (err == null) {
        return 'Alarm synced ($cleanSlot) to Senior device!';
      }
      return 'Alarm scheduled locally ($cleanSlot) — cloud sync pending.';
    } catch (_) {
      return 'Alarm scheduled locally ($cleanSlot) — cloud sync timed out.';
    }
  }

  Future<void> removeMedicine(String medicineId) async {
    final before = _medicines.length;
    _medicines.removeWhere((m) => m.id == medicineId);
    if (_medicines.length == before) return;
    if (_alarmRinger.activeMedicine?.id == medicineId) {
      await _alarmRinger.stopAlarm();
    }
    notifyListeners();
    await _persistMedicines();
    await _supabase.deleteMedicine(medicineId);
  }

  Future<void> flushOfflineMedicineQueue() async {
    await _prefs?.setStringList(
      _keyPendingOfflineMedSync,
      _pendingOfflineMedicineIds,
    );
    if (!_supabase.isConnected || _pendingOfflineMedicineIds.isEmpty) {
      return;
    }
    final synced = <String>[];
    for (final medId in List<String>.from(_pendingOfflineMedicineIds)) {
      final med = _medicines.where((m) => m.id == medId);
      if (med.isEmpty) {
        synced.add(medId);
        continue;
      }
      await _supabase.upsertMedicine(
        seniorId: 'senior_narayanan',
        fields: {
          'id': med.first.id,
          'name': med.first.name,
          'dosage': med.first.dosage,
          'slot_label': med.first.slotLabel,
          'taken': med.first.taken,
        },
      );
      synced.add(medId);
    }
    _pendingOfflineMedicineIds.removeWhere(synced.contains);
    await _prefs?.setStringList(
      _keyPendingOfflineMedSync,
      _pendingOfflineMedicineIds,
    );
  }

  void requestMedicineRefill(String medicineId) {
    final index = _medicines.indexWhere((m) => m.id == medicineId);
    if (index == -1) return;
    _medicines[index] = _medicines[index].copyWith(refillRequested: true);
    _serviceRequests.insert(
      0,
      ServiceRequest(
        id: 'req_refill_${DateTime.now().millisecondsSinceEpoch}',
        title: 'Medicine Refill: ${_medicines[index].name}',
        partnerName: 'Sree Krishna Pharmacy',
        feeInr: 220,
        paymentOption: PaymentOption.childPaysRemotely,
        escortRequested: false,
        escortAcceptedBy: null,
        paidByChild: false,
        statusLabel: 'Refill sent to Sree Krishna Pharmacy',
        createdAtLabel: 'Just now',
      ),
    );
    notifyListeners();
    _persistMedicines();
  }

  void _maybeNotifyAndRingFamilyOnSos({required bool isCountdown}) {
    // Never deliver the "Senior needs help" push notification/family alarm onto
    // the Senior's own phone — only Family (or Admin) devices receive it.
    if (_activeRole != AppRole.child && _activeRole != AppRole.admin) {
      return;
    }
    if (_notifiedFamilySosVersion == _sosAlertVersion) {
      return;
    }
    _notifiedFamilySosVersion = _sosAlertVersion;
    final recipient = _activeRole == AppRole.admin
        ? 'Ward 12 Admin'
        : _medicalCard.emergencyContactName.split('(').first.trim();
    _medicineNotifications.showSosAlertNotification(
      seniorName: _medicalCard.seniorName,
      address: _medicalCard.address,
      isCountdown: isCountdown,
      recipientLabel: recipient.isEmpty ? 'Family' : recipient,
    );
    _alarmRinger.startSosAlarm();
  }

  // SOS 3-second Safe-Cancel Cascade
  void triggerSosCountdown() {
    _sosTimer?.cancel();
    _sosAlertVersion += 1;
    _sosPhase = SosPhase.countdown;
    _sosSecondsRemaining = 3;
    _sosTriggeredAtLabel = _formatClock(DateTime.now());
    _sosRespondedByAdmin = null;
    _sirenMuted = false;
    _neighbourWhatsAppDispatched = false;
    notifyListeners();
    _maybeNotifyAndRingFamilyOnSos(isCountdown: true);
    _supabase.upsertSosEvent(
      seniorId: 'senior_narayanan',
      phase: 'countdown',
      sirenMuted: _sirenMuted,
      whatsappDispatched: _neighbourWhatsAppDispatched,
    );

    _sosTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_sosPhase != SosPhase.countdown) {
        timer.cancel();
        return;
      }
      if (_sosSecondsRemaining <= 1) {
        timer.cancel();
        dispatchSosNow();
      } else {
        _sosSecondsRemaining -= 1;
        notifyListeners();
      }
    });
  }

  void dispatchSosNow() {
    _sosTimer?.cancel();
    if (_sosPhase == SosPhase.idle) {
      _sosAlertVersion += 1;
      _sosTriggeredAtLabel = _formatClock(DateTime.now());
      _sosRespondedByAdmin = null;
    }
    _sosPhase = SosPhase.active;
    _sosSecondsRemaining = 0;
    notifyListeners();
    _maybeNotifyAndRingFamilyOnSos(isCountdown: false);
    _supabase.upsertSosEvent(
      seniorId: 'senior_narayanan',
      phase: 'active',
      sirenMuted: _sirenMuted,
      whatsappDispatched: _neighbourWhatsAppDispatched,
    );
  }

  void respondToSosAsAdmin([String? responderName]) {
    final trimmed = responderName?.trim();
    _sosRespondedByAdmin = (trimmed != null && trimmed.isNotEmpty)
        ? trimmed
        : 'Ward 12 Volunteer & RWA Desk';
    notifyListeners();
  }

  Future<void> silenceSosAlarm() async {
    _sirenMuted = true;
    await _alarmRinger.stopAlarm();
    notifyListeners();
  }

  void cancelSos() {
    _sosTimer?.cancel();
    _sosPhase = SosPhase.idle;
    _sosSecondsRemaining = 3;
    _sosRespondedByAdmin = null;
    _alarmRinger.stopAlarm();
    notifyListeners();
    _supabase.upsertSosEvent(
      seniorId: 'senior_narayanan',
      phase: 'resolved',
      sirenMuted: true,
      whatsappDispatched: _neighbourWhatsAppDispatched,
    );
  }

  void resolveSos() {
    _sosTimer?.cancel();
    _sosPhase = SosPhase.idle;
    _sosSecondsRemaining = 3;
    _missedCheckInAlertActive = false;
    _sosRespondedByAdmin = null;
    _alarmRinger.stopAlarm();
    notifyListeners();
    _supabase.upsertSosEvent(
      seniorId: 'senior_narayanan',
      phase: 'resolved',
      sirenMuted: true,
      whatsappDispatched: _neighbourWhatsAppDispatched,
    );
  }

  void toggleSirenMuted() {
    _sirenMuted = !_sirenMuted;
    notifyListeners();
  }

  void markNeighbourWhatsAppDispatched() {
    _neighbourWhatsAppDispatched = true;
    notifyListeners();
  }

  // Services & Child Pays Remotely
  void requestService({
    required String title,
    required ServicePartner partner,
    required PaymentOption paymentOption,
    required bool escortRequested,
  }) {
    _serviceRequests.insert(
      0,
      ServiceRequest(
        id: 'req_${DateTime.now().millisecondsSinceEpoch}',
        title: title,
        partnerName: partner.name,
        feeInr: partner.fixedFeeInr,
        paymentOption: paymentOption,
        escortRequested: escortRequested,
        escortAcceptedBy: null,
        paidByChild: paymentOption == PaymentOption.cashOnDelivery,
        statusLabel: paymentOption == PaymentOption.childPaysRemotely
            ? 'Sent to Ward 12 RWA • Waiting for Child payment'
            : 'Sent to ${partner.name} (Cash on Delivery)',
        createdAtLabel: 'Just now',
      ),
    );
    notifyListeners();
  }

  void payServiceRemotely(String requestId) {
    final index = _serviceRequests.indexWhere((r) => r.id == requestId);
    if (index == -1) return;
    _serviceRequests[index] = _serviceRequests[index].copyWith(
      paidByChild: true,
      statusLabel: 'Paid Remotely by Surya ✓ • Partner Dispatched',
    );
    notifyListeners();
  }

  void acceptVolunteerEscort(String requestId, String volunteerName) {
    final index = _serviceRequests.indexWhere((r) => r.id == requestId);
    if (index == -1) return;
    _serviceRequests[index] = _serviceRequests[index].copyWith(
      escortAcceptedBy: volunteerName,
      statusLabel: 'Escort Confirmed: $volunteerName will be present',
    );
    notifyListeners();
  }

  void addLinkedNeighbour({
    required String name,
    required String phone,
    required String houseLabel,
  }) {
    _linkedNeighbours.add(
      LinkedNeighbour(
        id: 'nbr_${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        phone: phone,
        distanceLabel: 'Nearby',
        houseLabel: houseLabel,
        isPrimary: false,
      ),
    );
    notifyListeners();
    _persistNeighbours();
  }

  // Silver Wisdom & Events
  Future<void> toggleRestingToday() async {
    _restingToday = !_restingToday;
    notifyListeners();
    await _prefs?.setBool(_keyRestingToday, _restingToday);
  }

  void toggleWisdomOffer(String offerId) {
    final index = _wisdomOffers.indexWhere((w) => w.id == offerId);
    if (index == -1) return;
    final nextActive = !_wisdomOffers[index].isActive;
    _wisdomOffers[index] = _wisdomOffers[index].copyWith(isActive: nextActive);
    if (nextActive) {
      _weeklyWisdomExchanges += 1;
    }
    notifyListeners();
  }

  void acceptVolunteerSession(String sessionId) {
    final index = _volunteerSessions.indexWhere((s) => s.id == sessionId);
    if (index == -1) return;
    _volunteerSessions[index] =
        _volunteerSessions[index].copyWith(accepted: true);
    _weeklyWisdomExchanges += 1;
    _gratitudeWall.insert(
      0,
      GratitudeNote(
        id: 'grat_${DateTime.now().millisecondsSinceEpoch}',
        fromName: 'Aarav (Youth Volunteer)',
        message: 'Confirmed session: ${_volunteerSessions[index].title}',
        timeLabel: 'Just now',
      ),
    );
    notifyListeners();
  }

  void toggleEventRsvp(String eventId) {
    final index = _communityEvents.indexWhere((e) => e.id == eventId);
    if (index == -1) return;
    _communityEvents[index] = _communityEvents[index].copyWith(
      rsvpJoined: !_communityEvents[index].rsvpJoined,
    );
    notifyListeners();
  }

  // Scam Shield & UPI Sandbox
  ScamAnalysisResult runScamAnalysis(String input) {
    final result = _scamDetector.analyze(input);
    _lastScamAnalysis = result;
    if (result.verdict == ScamVerdict.danger) {
      _cityScamsPrevented += 1;
      _scamAlertLog.insert(
        0,
        'Just now — Flagged danger: "${result.inputText.length > 48 ? '${result.inputText.substring(0, 48)}...' : result.inputText}"',
      );
    }
    notifyListeners();
    return result;
  }

  void recordUpiPracticeSuccess() {
    _upiPracticeCompletedCount += 1;
    notifyListeners();
  }

  // Admin KYC & City Rule Push
  void approveKycCandidate(String candidateId) {
    final index = _kycCandidates.indexWhere((c) => c.id == candidateId);
    if (index == -1) return;
    final cand = _kycCandidates[index].copyWith(approved: true);
    _kycCandidates[index] = cand;
    for (var i = 0; i < _accounts.length; i++) {
      if (_accounts[i].role == AppRole.admin &&
          _accounts[i].fullName == cand.name &&
          !_accounts[i].approved) {
        _accounts[i] = _accounts[i].copyWith(
          approved: true,
          subtitle: 'Admin Account (Volunteer + RWA) • Desktop App',
        );
      }
    }
    notifyListeners();
    _persistAccounts();
    _supabase.insertVolunteerKyc({
      'id': candidateId,
      'name': cand.name,
      'role_label': cand.roleLabel,
      'address_label': cand.addressLabel,
      'verification_summary': cand.verificationSummary,
      'approved': true,
    });
  }

  void pushCityScamRule(String ruleText) {
    _activeScamRuleBanner = ruleText;
    notifyListeners();
  }

  /// Executes Jozz voice actions across every feature of WeCare and device contacts.
  /// Returns an optional dynamic spoken status override (for contact lookup or
  /// live Scam Shield analysis results).
  Future<String?> executeConfirmedVoicePlan(
    VoiceIntentPlan plan, {
    ExternalLaunchService? launchService,
  }) async {
    switch (plan.actionType) {
      case VoiceActionType.none:
      case VoiceActionType.confirmPending:
      case VoiceActionType.cancelPending:
      case VoiceActionType.sleepAssistant:
        return null;
      case VoiceActionType.goHome:
        setActiveRole(AppRole.senior);
        setSeniorSubRoute(SeniorSubRoute.home);
        return null;
      case VoiceActionType.findButton:
        final controlId = (plan.targetName ?? 'sos_button').trim();
        setActiveRole(AppRole.senior);
        setSeniorSubRoute(SeniorSubRoute.home);
        if (controlId == 'sos_button' ||
            controlId == 'take_medicine_button' ||
            controlId == 'call_meera_button' ||
            controlId == 'check_in_button' ||
            controlId == 'extra_large_text_chip' ||
            controlId == 'read_aloud_button') {
          _seniorViewMode = SeniorViewMode.simple;
        }
        setHighlightedControl(
          controlId,
          label: _friendlyControlName(controlId),
        );
        return null;
      case VoiceActionType.openMedicalCard:
      case VoiceActionType.readMedicineSchedule:
        setActiveRole(AppRole.senior);
        setSeniorSubRoute(SeniorSubRoute.medicines);
        return null;
      case VoiceActionType.openScamShield:
        setShowUpiSandboxTab(false);
        setActiveRole(AppRole.senior);
        setSeniorSubRoute(SeniorSubRoute.safeDigitalHelper);
        return null;
      case VoiceActionType.openUpiPractice:
        setShowUpiSandboxTab(true);
        setActiveRole(AppRole.senior);
        setSeniorSubRoute(SeniorSubRoute.safeDigitalHelper);
        return null;
      case VoiceActionType.openSilverWisdom:
        setActiveRole(AppRole.senior);
        setSeniorSubRoute(SeniorSubRoute.silverWisdom);
        return null;
      case VoiceActionType.openServices:
        setActiveRole(AppRole.senior);
        setSeniorSubRoute(SeniorSubRoute.services);
        return null;
      case VoiceActionType.markMorningMedicineTaken:
        markNextMedicineTaken();
        return null;
      case VoiceActionType.markSpecificMedicineTaken:
        final med = _findMatchingMedicine(plan.targetName);
        if (med.taken) {
          return VoiceIntentService.tr(
            _localeCode,
            en: '${med.name} at ${med.slotLabel} is already marked as taken today, ${_medicalCard.seniorName}.',
            hi: '${med.name} (${med.slotLabel}) पहले से ही ली हुई चिह्नित है, ${_medicalCard.seniorName}।',
            ml: '${med.name} (${med.slotLabel}) ഇന്ന് ഇതിനകം എടുത്തതായി രേഖപ്പെടുത്തിയിട്ടുണ്ട്, ${_medicalCard.seniorName}.',
            ta: '${med.name} (${med.slotLabel}) ஏற்கனவே எடுத்ததாக குறிக்கப்பட்டுள்ளது, ${_medicalCard.seniorName}.',
          );
        }
        toggleMedicineTaken(med.id);
        return VoiceIntentService.tr(
          _localeCode,
          en: 'Done, ${_medicalCard.seniorName}! I marked ${med.name} (${med.slotLabel}) as taken and notified Meera.',
          hi: 'हो गया, ${_medicalCard.seniorName}! मैंने ${med.name} (${med.slotLabel}) को ली हुई दर्ज कर मीरा को बता दिया है।',
          ml: 'ശരി, ${_medicalCard.seniorName}! ${med.name} (${med.slotLabel}) എടുത്തതായി രേഖപ്പെടുത്തി മീരയെ അറിയിച്ചു.',
          ta: 'சரி, ${_medicalCard.seniorName}! ${med.name} (${med.slotLabel}) எடுத்ததாகப் பதிவு செய்து மீராவுக்குத் தெரிவித்தேன்.',
        );
      case VoiceActionType.requestMedicineRefill:
        final med = _findMatchingMedicine(plan.targetName);
        requestMedicineRefill(med.id);
        return VoiceIntentService.tr(
          _localeCode,
          en: 'Refill request for ${med.name} sent to Sree Krishna Pharmacy.',
          hi: '${med.name} के रिफिल का अनुरोध श्री कृष्ण फार्मेसी को भेज दिया गया है।',
          ml: '${med.name} വീണ്ടും ഓർഡർ ചെയ്യാനുള്ള അഭ്യർത്ഥന ശ്രീകൃഷ്ണ ഫാർമസിയിലേക്ക് അയച്ചു.',
          ta: '${med.name} மறு நிரப்பல் கோரிக்கை ஸ்ரீ கிருஷ்ணா மருந்தகத்திற்கு அனுப்பப்பட்டது.',
        );
      case VoiceActionType.logWellnessGood:
        await logWellnessGood();
        return null;
      case VoiceActionType.setMood:
        final rawMood = (plan.targetName ?? '').toLowerCase();
        if (rawMood.contains('lonely')) {
          setMood(MoodOption.lonely);
        } else if (rawMood.contains('okay')) {
          setMood(MoodOption.okay);
        } else {
          setMood(MoodOption.happy);
        }
        return null;
      case VoiceActionType.switchLanguage:
        if (plan.targetLocaleCode != null) {
          await setLocaleCode(plan.targetLocaleCode!);
        }
        return null;
      case VoiceActionType.switchMode:
        if (plan.targetViewMode != null) {
          await setSeniorViewMode(plan.targetViewMode!, bypassLock: true);
        }
        return null;
      case VoiceActionType.switchRole:
        final rawRole = (plan.targetName ?? '').toLowerCase();
        if (rawRole.contains('child') || rawRole.contains('family')) {
          setActiveRole(AppRole.child);
        } else if (rawRole.contains('admin') || rawRole.contains('rwa')) {
          setActiveRole(AppRole.admin);
        } else {
          setActiveRole(AppRole.senior);
        }
        return null;
      case VoiceActionType.requestPlumberConfirm:
        final plumber = _partners.firstWhere(
          (p) => p.id == 'partner_plumber',
          orElse: () => _partners.first,
        );
        requestService(
          title: 'Kitchen Tap Leak Repair (Jozz Voice)',
          partner: plumber,
          paymentOption: PaymentOption.childPaysRemotely,
          escortRequested: true,
        );
        return null;
      case VoiceActionType.requestServiceConfirm:
        final partner = _findMatchingPartner(plan.targetName);
        requestService(
          title: '${partner.category} (Jozz Voice)',
          partner: partner,
          paymentOption: PaymentOption.childPaysRemotely,
          escortRequested: true,
        );
        return 'Booked ${partner.name} (${partner.fixedRateLabel}) with Meera notified.';
      case VoiceActionType.toggleRestingToday:
        if (plan.targetBool != null) {
          _restingToday = plan.targetBool!;
          notifyListeners();
          await _prefs?.setBool(_keyRestingToday, _restingToday);
        } else {
          await toggleRestingToday();
        }
        return null;
      case VoiceActionType.toggleWisdomOffer:
        final offer = _findMatchingWisdomOffer(plan.targetName);
        if (offer != null) {
          toggleWisdomOffer(offer.id);
          setActiveRole(AppRole.senior);
          setSeniorSubRoute(SeniorSubRoute.silverWisdom);
        }
        return null;
      case VoiceActionType.rsvpCommunityEvent:
        final evt = _findMatchingEvent(plan.targetName);
        if (evt != null) {
          if (!evt.rsvpJoined) {
            toggleEventRsvp(evt.id);
          }
          setActiveRole(AppRole.senior);
          setSeniorSubRoute(SeniorSubRoute.silverWisdom);
          return 'You are joined for ${evt.title} (${evt.whenWhere})!';
        }
        return null;
      case VoiceActionType.analyzeScamText:
        final textToCheck = (plan.payloadText ?? plan.spokenReply).trim();
        final result = runScamAnalysis(textToCheck);
        setShowUpiSandboxTab(false);
        setActiveRole(AppRole.senior);
        setSeniorSubRoute(SeniorSubRoute.safeDigitalHelper);
        return '${result.headline}. ${result.advice}';
      case VoiceActionType.triggerSos:
        triggerSosCountdown();
        return null;
      case VoiceActionType.cancelSos:
        if (_sosPhase == SosPhase.countdown) {
          cancelSos();
        } else if (_sosPhase == SosPhase.active) {
          resolveSos();
        }
        return null;
      case VoiceActionType.toggleSiren:
        if (plan.targetBool != null) {
          _sirenMuted = plan.targetBool!;
          notifyListeners();
        } else {
          toggleSirenMuted();
        }
        return null;
      case VoiceActionType.callDaughter:
        await launchService?.callPhone(_medicalCard.emergencyContactPhone);
        return null;
      case VoiceActionType.callPrimaryNeighbour:
        await launchService?.callPhone(primaryNeighbour.phone);
        return null;
      case VoiceActionType.callContact:
        return _callNamedContact(plan.targetName, launchService);
      case VoiceActionType.whatsAppContact:
        return _whatsAppNamedContact(
          plan.targetName,
          plan.payloadText,
          launchService,
        );
    }
  }

  MedicineItem _findMatchingMedicine(String? query) {
    final lower = (query ?? '').toLowerCase();
    if (lower.isNotEmpty) {
      for (final med in _medicines) {
        final nameLower = med.name.toLowerCase();
        final slotLower = med.slotLabel.toLowerCase();
        if (lower.contains('vitamin') && nameLower.contains('vitamin')) {
          return med;
        }
        if ((lower.contains('sugar') ||
                lower.contains('metformin') ||
                lower.contains('evening') ||
                lower.contains('night')) &&
            (nameLower.contains('sugar') ||
                nameLower.contains('metformin') ||
                nameLower.contains('evening'))) {
          return med;
        }
        if ((lower.contains('bp') ||
                lower.contains('amlodipine') ||
                lower.contains('morning')) &&
            (nameLower.contains('bp') ||
                nameLower.contains('amlodipine') ||
                nameLower.contains('morning'))) {
          return med;
        }
        for (final token in lower.split(RegExp(r'\s+'))) {
          if (token.length >= 4 &&
              (nameLower.contains(token) || slotLower.contains(token))) {
            return med;
          }
        }
      }
    }
    return nextDueMedicine;
  }

  ServicePartner _findMatchingPartner(String? query) {
    final lower = (query ?? '').toLowerCase();
    if (lower.contains('grocer') ||
        lower.contains('tiffin') ||
        lower.contains('meal') ||
        lower.contains('food') ||
        lower.contains('kirana')) {
      return _partners.firstWhere(
        (p) => p.id == 'partner_groceries',
        orElse: () => _partners.first,
      );
    }
    if (lower.contains('auto') ||
        lower.contains('cab') ||
        lower.contains('ride') ||
        lower.contains('ramesh')) {
      return _partners.firstWhere(
        (p) => p.id == 'partner_auto',
        orElse: () => _partners.first,
      );
    }
    if (lower.contains('pharmac') || lower.contains('medicine')) {
      return _partners.firstWhere(
        (p) => p.id == 'partner_pharmacy',
        orElse: () => _partners.first,
      );
    }
    return _partners.firstWhere(
      (p) => p.id == 'partner_plumber',
      orElse: () => _partners.first,
    );
  }

  SilverWisdomOffer? _findMatchingWisdomOffer(String? query) {
    if (_wisdomOffers.isEmpty) return null;
    final lower = (query ?? '').toLowerCase();
    for (final offer in _wisdomOffers) {
      for (final token in lower.split(RegExp(r'\s+'))) {
        if (token.length >= 4 && offer.title.toLowerCase().contains(token)) {
          return offer;
        }
      }
    }
    return _wisdomOffers.first;
  }

  CommunityEvent? _findMatchingEvent(String? query) {
    if (_communityEvents.isEmpty) return null;
    final lower = (query ?? '').toLowerCase();
    for (final evt in _communityEvents) {
      if (lower.contains('eye') && evt.title.toLowerCase().contains('eye')) {
        return evt;
      }
      if ((lower.contains('tea') || lower.contains('laughter')) &&
          evt.title.toLowerCase().contains('tea')) {
        return evt;
      }
    }
    return _communityEvents.first;
  }

  String _friendlyControlName(String id) {
    switch (id) {
      case 'sos_button':
        return 'NEED HELP NOW (SOS)';
      case 'take_medicine_button':
        return 'Take Medicine';
      case 'call_meera_button':
        return 'Call Family Surya';
      case 'check_in_button':
        return "I'm Doing Good Today";
      case 'extra_large_text_chip':
        return 'Extra-Large Text';
      case 'view_mode_button':
        return 'View Mode';
      case 'language_switch_pill':
        return 'Language Switch';
      case 'account_profile_button':
        return 'Account & Profiles';
      case 'read_aloud_button':
        return 'Read Aloud';
      default:
        return 'Highlighted Button';
    }
  }

  Future<String?> _callNamedContact(
    String? rawQuery,
    ExternalLaunchService? launchService,
  ) async {
    final query = (rawQuery ?? '').trim();
    final lower = query.toLowerCase();

    if (lower.contains('108') ||
        lower.contains('ambulance') ||
        lower.contains('ആംബുലൻസ്') ||
        lower.contains('एम्बुलेंस') ||
        lower.contains('ஆம்புலன்ஸ்')) {
      await launchService?.callPhone('108');
      return VoiceIntentService.tr(
        _localeCode,
        en: 'Calling ambulance 108 right now.',
        hi: 'अभी एम्बुलेंस 108 पर कॉल कर रहा हूँ।',
        ml: 'ആംബുലൻസ് 108-ലേക്ക് ഇപ്പോൾ വിളിക്കുന്നു.',
        ta: 'ஆம்புலன்ஸ் 108-ஐ இப்போது அழைக்கிறேன்.',
      );
    }
    if (lower.contains('112') ||
        lower.contains('police') ||
        lower.contains('പോലീസ്') ||
        lower.contains('पुलिस') ||
        lower.contains('போலீஸ்')) {
      await launchService?.callPhone('112');
      return VoiceIntentService.tr(
        _localeCode,
        en: 'Calling emergency helpline 112 right now.',
        hi: 'अभी आपातकालीन हेल्पलाइन 112 पर कॉल कर रहा हूँ।',
        ml: 'അടിയന്തര ഹെൽപ്പ്‌ലൈൻ 112-ലേക്ക് ഇപ്പോൾ വിളിക്കുന്നു.',
        ta: 'அவசர உதவி எண் 112-ஐ இப்போது அழைக்கிறேன்.',
      );
    }
    if (lower.contains('surya') ||
        lower.contains('meera') ||
        lower.contains('daughter') ||
        lower.contains('family') ||
        lower.contains('മീര') ||
        lower.contains('मीरा') ||
        lower.contains('மீரா')) {
      await launchService?.callPhone(_medicalCard.emergencyContactPhone);
      return VoiceIntentService.tr(
        _localeCode,
        en: 'Calling Surya right now.',
        hi: 'अभी सूर्या को कॉल कर रहा हूँ।',
        ml: 'സൂര്യയെ ഇപ്പോൾ വിളിക്കുന്നു.',
        ta: 'சூர்யாவை இப்போது அழைக்கிறேன்.',
      );
    }
    for (final nbr in _linkedNeighbours) {
      final words = nbr.name.toLowerCase().split(RegExp(r'[\s()]+'));
      if (words.any((w) => w.length >= 3 && lower.contains(w)) ||
          (lower.contains('രാജേഷ') &&
              nbr.name.toLowerCase().contains('rajesh')) ||
          (lower.contains('राजेश') &&
              nbr.name.toLowerCase().contains('rajesh')) ||
          (lower.contains('ராஜேஷ') &&
              nbr.name.toLowerCase().contains('rajesh'))) {
        await launchService?.callPhone(nbr.phone);
        return VoiceIntentService.tr(
          _localeCode,
          en: 'Calling your neighbour ${nbr.name} right now.',
          hi: 'अभी आपके पड़ोसी ${nbr.name} को कॉल कर रहा हूँ।',
          ml: 'നിങ്ങളുടെ അയൽക്കാരൻ ${nbr.name}-നെ ഇപ്പോൾ വിളിക്കുന്നു.',
          ta: 'உங்கள் அண்டை வீட்டுக்காரர் ${nbr.name}-ஐ இப்போது அழைக்கிறேன்.',
        );
      }
    }
    for (final acc in _accounts) {
      final phoneLike = RegExp(r'[0-9]{6,}').hasMatch(acc.contact);
      if (phoneLike &&
          acc.fullName
              .toLowerCase()
              .split(RegExp(r'[\s()]+'))
              .any((w) => w.length >= 3 && lower.contains(w))) {
        await launchService?.callPhone(acc.contact);
        return VoiceIntentService.tr(
          _localeCode,
          en: 'Calling ${acc.fullName} right now.',
          hi: 'अभी ${acc.fullName} को कॉल कर रहा हूँ।',
          ml: '${acc.fullName}-നെ ഇപ്പോൾ വിളിക്കുന്നു.',
          ta: '${acc.fullName}-ஐ இப்போது அழைக்கிறேன்.',
        );
      }
    }
    for (final partner in _partners) {
      final pLower = partner.name.toLowerCase();
      if (pLower.contains(lower) ||
          (lower.contains('plumber') && partner.id == 'partner_plumber') ||
          (lower.contains('pharmac') && partner.id == 'partner_pharmacy') ||
          (lower.contains('auto') && partner.id == 'partner_auto') ||
          (lower.contains('kirana') && partner.id == 'partner_groceries')) {
        await launchService?.callPhone(partner.phone);
        return VoiceIntentService.tr(
          _localeCode,
          en: 'Calling ${partner.name} right now.',
          hi: 'अभी ${partner.name} को कॉल कर रहा हूँ।',
          ml: '${partner.name}-ലേക്ക് ഇപ്പോൾ വിളിക്കുന്നു.',
          ta: '${partner.name}-ஐ இப்போது அழைக்கிறேன்.',
        );
      }
    }

    if (RegExp(r'^[+0-9\s-]{6,}$').hasMatch(query)) {
      await launchService?.callPhone(query);
      return VoiceIntentService.tr(
        _localeCode,
        en: 'Calling $query right now.',
        hi: 'अभी $query पर कॉल कर रहा हूँ।',
        ml: '$query നമ്പറിലേക്ക് ഇപ്പോൾ വിളിക്കുന്നു.',
        ta: '$query எண்ணை இப்போது அழைக்கிறேன்.',
      );
    }

    final deviceMatches = await launchService?.searchContacts(query) ?? const [];
    if (deviceMatches.isNotEmpty) {
      final match = deviceMatches.first;
      await launchService?.callPhone(match.phone);
      return VoiceIntentService.tr(
        _localeCode,
        en: 'Calling ${match.name} from your contacts right now.',
        hi: 'आपके संपर्कों से ${match.name} को अभी कॉल कर रहा हूँ।',
        ml: 'നിങ്ങളുടെ കോൺടാക്റ്റുകളിൽ നിന്ന് ${match.name}-നെ ഇപ്പോൾ വിളിക്കുന്നു.',
        ta: 'உங்கள் தொடர்புகளிலிருந்து ${match.name}-ஐ இப்போது அழைக்கிறேன்.',
      );
    }

    return VoiceIntentService.tr(
      _localeCode,
      en: 'I could not find "$query" in your contacts yet. You can say Call Meera, Call Rajesh, Call Anitha, Call 108, or grant Contacts permission on Android.',
      hi: 'मुझे आपके संपर्कों में "$query" अभी नहीं मिला। आप मीरा, राजेश, अनिता या 108 को कॉल करने के लिए कह सकते हैं।',
      ml: '"$query" എന്ന കോൺടാക്റ്റ് ഇതുവരെ കണ്ടെത്താനായില്ല. മീരയെ വിളിക്കൂ, രാജേഷിനെ വിളിക്കൂ, അല്ലെങ്കിൽ 108 വിളിക്കൂ എന്ന് പറയാം.',
      ta: '"$query" உங்கள் தொடர்புகளில் கிடைக்கவில்லை. மீரா, ராஜேஷ் அல்லது 108-ஐ அழைக்கச் சொல்லலாம்.',
    );
  }

  Future<String?> _whatsAppNamedContact(
    String? rawQuery,
    String? body,
    ExternalLaunchService? launchService,
  ) async {
    final query = (rawQuery ?? 'meera').trim();
    final lower = query.toLowerCase();
    String targetName = 'Meera';
    String targetPhone = _medicalCard.emergencyContactPhone;

    if (!lower.contains('meera') && !lower.contains('daughter')) {
      var matched = false;
      for (final nbr in _linkedNeighbours) {
        if (lower.contains(nbr.name.split(' ').first.toLowerCase())) {
          targetName = nbr.name;
          targetPhone = nbr.phone;
          matched = true;
          break;
        }
      }
      if (!matched) {
        final deviceMatches =
            await launchService?.searchContacts(query) ?? const [];
        if (deviceMatches.isNotEmpty) {
          targetName = deviceMatches.first.name;
          targetPhone = deviceMatches.first.phone;
        }
      }
    }

    final message = (body != null && body.trim().isNotEmpty)
        ? body.trim()
        : 'Hi $targetName, this is ${_medicalCard.seniorName}. I am doing well!';
    await launchService?.openWhatsApp(
      phoneNumber: targetPhone,
      message: message,
    );
    return 'Opening WhatsApp message to $targetName.';
  }

  @override
  void dispose() {
    _sosTimer?.cancel();
    _medicineAlarmTimer?.cancel();
    _sosStreamSub?.cancel();
    _medicinesStreamSub?.cancel();
    _seniorStatusStreamSub?.cancel();
    _alarmRinger.removeListener(_forwardAlarmChange);
    _alarmRinger.stopAlarm();
    super.dispose();
  }
}
