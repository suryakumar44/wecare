import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/auth_security.dart';
import 'package:wecare/data/services/external_launch_service.dart';
import 'package:wecare/data/services/jose_assistant_controller.dart';
import 'package:wecare/data/services/jose_audio_io_service.dart';
import 'package:wecare/data/services/jose_gemini_live_service.dart';
import 'package:wecare/data/services/jose_storage_service.dart';
import 'package:wecare/data/services/jose_tool_executor.dart';
import 'package:wecare/data/services/jose_wake_word_service.dart';
import 'package:wecare/data/services/local_medicine_notification_service.dart';
import 'package:wecare/data/services/medical_report_ai_service.dart';
import 'package:wecare/data/services/report_pdf_converter.dart';
import 'package:wecare/data/services/scam_detector_service.dart';
import 'package:wecare/data/services/voice_intent_service.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/data/services/weather_service.dart';
import 'package:wecare/domain/models/jose_models.dart';
import 'package:wecare/domain/models/wecare_models.dart';

class _FakeExternalLaunchService extends ExternalLaunchService {
  _FakeExternalLaunchService({
    this.deviceContacts = const <DeviceContactMatch>[],
  }) : super(enableLaunch: false);

  final List<DeviceContactMatch> deviceContacts;
  final List<String> calledNumbers = <String>[];
  final List<String> whatsAppNumbers = <String>[];

  @override
  Future<bool> callPhone(String phoneNumber) async {
    calledNumbers.add(phoneNumber);
    return true;
  }

  @override
  Future<List<DeviceContactMatch>> searchContacts(String query) async {
    final lower = query.toLowerCase();
    return deviceContacts
        .where((c) => c.name.toLowerCase().contains(lower))
        .toList(growable: false);
  }

  @override
  Future<bool> openWhatsApp({
    required String phoneNumber,
    required String message,
  }) async {
    whatsAppNumbers.add(phoneNumber);
    return true;
  }
}

void main() {
  group('ScamDetectorService', () {
    const detector = ScamDetectorService();

    test('flags Bank KYC Blocked SMS with bit.ly and OTP as danger', () {
      final result = detector.analyze(
        'Dear Customer, your Bank KYC is blocked! Click bit.ly/kyc-99 and share OTP.',
      );
      expect(result.verdict, ScamVerdict.danger);
      expect(result.headline, contains('DANGER'));
      expect(result.matchedPhrases, contains('kyc is blocked'));
      expect(result.matchedPhrases, contains('bit.ly'));
    });

    test('flags Digital Arrest live video call extortion as danger', () {
      final result = detector.analyze(
        'Someone on video call says CBI police case and digital arrest.',
      );
      expect(result.verdict, ScamVerdict.danger);
      expect(result.advice, contains('Digital Arrest'));
    });

    test('flags UPI cashback PIN trap as danger', () {
      final result = detector.analyze(
        'Enter UPI PIN to receive cashback of ₹2,000 now.',
      );
      expect(result.verdict, ScamVerdict.danger);
      expect(result.advice, contains('NEVER enter your UPI PIN'));
    });

    test('never claims 100% safe for clean messages', () {
      final result = detector.analyze('Good morning Appa, reaching home at 7.');
      expect(result.verdict, ScamVerdict.noRedFlags);
      expect(result.headline.toLowerCase(), isNot(contains('100% safe')));
      expect(result.headline, contains('NEVER share OTP or UPI PIN'));
    });
  });

  group('VoiceIntentService offline action routing', () {
    final service = VoiceIntentService(apiKey: '');

    test('routes leaking tap to 1-step confirmed plumber request', () {
      final plan = service.resolveOffline(
        'My kitchen tap is leaking, send a plumber',
      );
      expect(plan.actionType, VoiceActionType.requestPlumberConfirm);
      expect(plan.requiresConfirmation, isTrue);
    });

    test('routes morning medicine taken to direct action', () {
      final plan = service.resolveOffline('I took my morning medicine');
      expect(plan.actionType, VoiceActionType.markMorningMedicineTaken);
      expect(plan.requiresConfirmation, isFalse);
    });

    test('routes language switch to Malayalam', () {
      final plan = service.resolveOffline('Switch to Malayalam');
      expect(plan.actionType, VoiceActionType.switchLanguage);
      expect(plan.targetLocaleCode, 'ml');
    });

    test('routes fall emergency to immediate SOS trigger', () {
      final plan = service.resolveOffline('Help, I fell!');
      expect(plan.actionType, VoiceActionType.triggerSos);
      expect(plan.requiresConfirmation, isFalse);
    });

    test('handles verbal Yes/No confirmation when pending action exists',
        () async {
      final yesPlan = await service.resolveIntent(
        'Yes, go ahead',
        context: const VoiceElderContext(
          hasPendingConfirmation: true,
          pendingConfirmationSummary: 'Yes, Send Plumber',
        ),
      );
      expect(yesPlan.actionType, VoiceActionType.confirmPending);

      final noPlan = await service.resolveIntent(
        'No, cancel it',
        context: const VoiceElderContext(
          hasPendingConfirmation: true,
          pendingConfirmationSummary: 'Yes, Send Plumber',
        ),
      );
      expect(noPlan.actionType, VoiceActionType.cancelPending);
    });

    test('uses live medicine context and warm call/loneliness routing',
        () async {
      final medPlan = await service.resolveIntent(
        'Did I take my medicine?',
        context: const VoiceElderContext(
          dueMedicinesCount: 2,
          nextMedicineName: 'Morning BP Tablet',
        ),
      );
      expect(medPlan.actionType, VoiceActionType.openMedicalCard);
      expect(medPlan.spokenReply, contains('2 medicine'));

      final callPlan = await service.resolveIntent('Call my daughter Meera');
      expect(callPlan.actionType, VoiceActionType.callDaughter);

      final lonelyPlan = await service.resolveIntent('I feel lonely today');
      expect(lonelyPlan.actionType, VoiceActionType.openSilverWisdom);
    });
  });

  group('EcosystemRepository state & locks', () {
    late EcosystemRepository repo;

    setUp(() {
      repo = EcosystemRepository();
    });

    tearDown(() {
      repo.dispose();
    });

    test('respects Child Lock Screen Mode unless bypassed by Child/Admin',
        () async {
      expect(repo.seniorViewMode, SeniorViewMode.simple);
      await repo.setModeLocked(true);

      await repo.setSeniorViewMode(SeniorViewMode.intermediate);
      expect(repo.seniorViewMode, SeniorViewMode.simple);

      await repo.setSeniorViewMode(
        SeniorViewMode.intermediate,
        bypassLock: true,
      );
      expect(repo.seniorViewMode, SeniorViewMode.intermediate);
    });

    test('supports Plumber booking and Child Pays Remotely flow', () {
      final initialUnpaid = repo.unpaidChildBills.length;
      final plumber = repo.partners.firstWhere((p) => p.id == 'partner_plumber');

      repo.requestService(
        title: 'Bathroom Tap Repair',
        partner: plumber,
        paymentOption: PaymentOption.childPaysRemotely,
        escortRequested: true,
      );
      expect(repo.unpaidChildBills.length, initialUnpaid + 1);

      final newestId = repo.unpaidChildBills.first.id;
      repo.payServiceRemotely(newestId);
      expect(repo.unpaidChildBills.length, initialUnpaid);
    });

    test('supports SOS safe cancel and active dispatch', () {
      repo.triggerSosCountdown();
      expect(repo.sosPhase, SosPhase.countdown);

      repo.cancelSos();
      expect(repo.sosPhase, SosPhase.idle);

      repo.dispatchSosNow();
      expect(repo.sosPhase, SosPhase.active);

      repo.resolveSos();
      expect(repo.sosPhase, SosPhase.idle);
    });
  });

  group('VoiceSpeechService text normalization', () {
    test('normalizes currency, symbols, and acronyms for natural speech', () {
      final cleaned = VoiceSpeechService.cleanTextForSpeech(
        'Plumber ₹150 ✓ • Check SMS & UPI & BP now',
      );
      expect(cleaned, contains('150 rupees'));
      expect(cleaned, contains('done'));
      expect(cleaned, contains('S M S'));
      expect(cleaned, contains('U P I'));
      expect(cleaned, contains('blood pressure'));
      expect(cleaned, isNot(contains('₹')));
      expect(cleaned, isNot(contains('✓')));
    });
  });

  group('Offline medicine alarms & onboarding state', () {
    test('nextOccurrence schedules same day when upcoming, next day when past', () {
      final morning = DateTime(2026, 12, 2, 7, 30);
      final sameDay = LocalMedicineNotificationService.nextOccurrence(
        morning,
        hour24: 8,
        minute: 0,
      );
      expect(sameDay, DateTime(2026, 12, 2, 8, 0));

      final afternoon = DateTime(2026, 12, 2, 10, 0);
      final nextDay = LocalMedicineNotificationService.nextOccurrence(
        afternoon,
        hour24: 8,
        minute: 0,
      );
      expect(nextDay, DateTime(2026, 12, 3, 8, 0));
    });

    test('remote medicine editor updates count and offline queue records taken', () async {
      final repo = EcosystemRepository();
      addTearDown(repo.dispose);
      final before = repo.medicines.length;

      await repo.addOrUpdateMedicine(
        name: 'Evening Calcium',
        dosage: '1 Tablet',
        slotLabel: '6:00 PM',
        hour24: 18,
        minute: 0,
      );
      expect(repo.medicines.length, before + 1);

      final addedId = repo.medicines.last.id;
      repo.markMedicineTakenFromNotification(addedId);
      expect(repo.medicines.last.taken, isTrue);
      expect(repo.pendingOfflineMedicineIds, contains(addedId));
    });

    test('volunteer KYC starts pending until RWA Admin approves badge', () async {
      final repo = EcosystemRepository();
      addTearDown(repo.dispose);

      await repo.registerVolunteerWithKyc(
        name: 'Riya Menon',
        addressLabel: 'Flat 12B',
        verificationSummary: 'College ID Verified',
      );
      expect(repo.isVolunteerPendingApproval, isTrue);

      final candId = repo.activeVolunteerCandidate!.id;
      repo.approveKycCandidate(candId);
      expect(repo.isVolunteerPendingApproval, isFalse);
    });

    test('pre-seeds Senior, Family, and Combined Desktop Admin accounts and creates new accounts',
        () async {
      final repo = EcosystemRepository();
      addTearDown(repo.dispose);

      expect(repo.accountsForRole(AppRole.senior), hasLength(1));
      expect(repo.accountsForRole(AppRole.child), hasLength(1));
      expect(repo.accountsForRole(AppRole.admin), hasLength(1));
      expect(repo.accountsForRole(AppRole.admin).first.isDesktopApp, isTrue);

      final createdFamily = await repo.createAccount(
        fullName: 'Karthik Nair',
        role: AppRole.child,
        contact: 'karthik@example.com',
        wardLabel: 'Chennai',
      );
      expect(createdFamily.isDesktopApp, isFalse);
      expect(repo.activeRole, AppRole.child);
      expect(repo.activeAccount.fullName, 'Karthik Nair');
    });
  });

  group('Jose AI Companion integrated actions', () {
    test('executes medicine, call, WhatsApp, service, SOS, and UI tools on WeCare repository',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final repo = EcosystemRepository(startAuthenticated: true);
      addTearDown(repo.dispose);
      final fakeLauncher = _FakeExternalLaunchService(
        deviceContacts: const [
          DeviceContactMatch(name: 'Harish Kumar', phone: '+91 99001 12233'),
        ],
      );
      final executor = JoseToolExecutor(
        repository: repo,
        launchService: fakeLauncher,
      );

      var reminders = <JoseReminderItem>[];
      JoseLanguage switchedLang = JoseLanguage.auto;
      var endedSummary = '';

      Future<Map<String, dynamic>> runTool(
        String name, [
        Map<String, dynamic> args = const {},
      ]) {
        return executor.execute(
          call: GeminiToolCall(id: 'id_$name', name: name, args: args),
          reminders: reminders,
          onSaveReminders: (items) async => reminders = items,
          onSwitchLanguage: (lang) async => switchedLang = lang,
          onEndConversation: (summary) async => endedSummary = summary,
        );
      }

      // 1. Mark specific medicine taken
      final medRes = await runTool(
        'mark_medicine_taken',
        {'medicineName': 'Vitamin D'},
      );
      expect(medRes['status'], 'marked_taken');
      expect(
        repo.medicines.firstWhere((m) => m.id == 'med_vitd').taken,
        isTrue,
      );

      // 2. Schedule new medicine
      final schedRes = await runTool('schedule_medicine', {
        'name': 'Zincovit',
        'dosage': '1 Tablet',
        'times': ['14:05'],
        'frequency': 'Twice daily',
      });
      expect(schedRes['status'], 'scheduled');
      expect(
        repo.medicines.any(
          (m) => m.name == 'Zincovit' && m.hour24 == 14 && m.minute == 5,
        ),
        isTrue,
      );

      // 3. Call family Surya & device contact Harish
      final callSurya = await runTool('call_contact', {'query': 'Surya'});
      expect(callSurya['status'], 'call_initiated');
      expect(fakeLauncher.calledNumbers, contains('+91 6238025057'));

      final callHarish = await runTool('call_contact', {'query': 'Harish'});
      expect(callHarish['status'], 'call_initiated');
      expect(fakeLauncher.calledNumbers, contains('+91 99001 12233'));

      // 4. WhatsApp message to neighbour Justin
      final waRes = await runTool('send_whatsapp_message', {
        'query': 'Justin',
        'message': 'Please drop by at 5 PM',
      });
      expect(waRes['status'], 'whatsapp_opened');
      expect(fakeLauncher.whatsAppNumbers, contains('+91 9495973951'));

      // 5. Book local plumber service
      final beforeReqs = repo.serviceRequests.length;
      final svcRes = await runTool('request_local_service', {
        'serviceType': 'plumber',
        'title': 'Kitchen Tap Leak',
      });
      expect(svcRes['status'], 'service_requested');
      expect(repo.serviceRequests.length, beforeReqs + 1);

      // 6. Log wellness & toggle Extra-Large Text & switch language
      await runTool('log_wellness_good');
      expect(repo.checkedInToday, isTrue);

      await runTool('set_extra_large_text', {'enabled': true});
      expect(repo.extraLargeText, isTrue);

      await runTool('set_language', {'language': 'ml'});
      expect(switchedLang, JoseLanguage.malayalam);
      expect(repo.localeCode, 'ml');

      // 7. Highlight SOS button & trigger/cancel SOS
      await runTool('highlight_button', {'controlId': 'sos_button'});
      expect(repo.highlightedControlId, 'sos_button');

      await runTool('trigger_sos');
      expect(repo.sosPhase, SosPhase.countdown);

      await runTool('cancel_sos');
      expect(repo.sosPhase, SosPhase.idle);

      // 8. Save note & end conversation
      final noteRes = await runTool('save_voice_note', {
        'title': 'Doctor Question',
        'content': 'Ask Dr. Nair about evening dose',
      });
      expect(noteRes['status'], 'note_saved');
      expect(reminders, hasLength(1));

      await runTool('end_conversation', {'summary': 'Checked meds & booked plumber'});
      expect(endedSummary, 'Checked meds & booked plumber');
    });

    test('JoseAssistantController initializes from storage and handles tool callbacks',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final repo = EcosystemRepository(prefs: prefs, startAuthenticated: true);
      addTearDown(repo.dispose);

      final fakeLauncher = _FakeExternalLaunchService();
      final liveService = JoseGeminiLiveService();
      final controller = JoseAssistantController(
        repository: repo,
        storage: JoseStorageService(prefs: prefs),
        audioIo: JoseAudioIoService(enablePlatformPlugins: false),
        geminiLive: liveService,
        toolExecutor: JoseToolExecutor(
          repository: repo,
          launchService: fakeLauncher,
        ),
        enablePlatformPermissions: false,
      );
      addTearDown(controller.dispose);

      await controller.initialize();
      expect(controller.phase, JoseAssistantPhase.standby);
      expect(controller.settings.userName, 'Harry');

      // Simulate Gemini Live tool call arriving for log_wellness_good
      liveService.onToolCalls?.call([
        GeminiToolCall(
          id: 'tc_1',
          name: 'log_wellness_good',
          args: const {},
        ),
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(repo.checkedInToday, isTrue);
      expect(
        controller.messages.any((m) => m.sender == JoseMessageSender.systemTool),
        isTrue,
      );
    });

    test('parses 12h/24h/Material-formatted alarm times and saves medicine alarms',
        () async {
      final parsedNarrow = EcosystemRepository.parseSlotTime('2:05\u202FPM');
      expect(parsedNarrow.hour24, 14);
      expect(parsedNarrow.minute, 5);

      final parsed24 = EcosystemRepository.parseSlotTime('21:30');
      expect(parsed24.hour24, 21);
      expect(parsed24.minute, 30);

      final repo = EcosystemRepository();
      addTearDown(repo.dispose);
      final msg = await repo.addOrUpdateMedicine(
        name: 'Zincovit',
        dosage: '1 Tablet',
        slotLabel: '2:05 PM',
        hour24: 14,
        minute: 5,
        frequency: 'Twice daily',
      );
      expect(msg, contains('2:05 PM'));
      expect(
        repo.medicines.any(
          (m) => m.name == 'Zincovit' && m.hour24 == 14 && m.minute == 5,
        ),
        isTrue,
      );
    });
  });

  group('Authentication, Registration & Session Persistence', () {
    test('AuthSecurity normalizes phone identifiers and verifies salted hashes',
        () {
      expect(
        AuthSecurity.identifiersMatch('8281363016', '+91 8281363016'),
        isTrue,
      );
      expect(
        AuthSecurity.identifiersMatch('08281363016', '8281363016'),
        isTrue,
      );
      expect(AuthSecurity.isValidPhone('8281363016'), isTrue);
      expect(AuthSecurity.isValidPhone('12345'), isFalse);

      final hashed = AuthSecurity.hashSecret('mySecret99');
      expect(hashed, startsWith('v1:'));
      expect(AuthSecurity.verifySecret('mySecret99', hashed), isTrue);
      expect(AuthSecurity.verifySecret('wrongPass', hashed), isFalse);
    });

    test('validates Family registration, blocks duplicates, and persists session',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final repo = EcosystemRepository(prefs: prefs);
      addTearDown(repo.dispose);

      // Invalid short password rejected
      final shortPassErr = await repo.registerAccount(
        fullName: 'Meera Nair',
        role: AppRole.child,
        contact: 'meera@wecare.org',
        wardLabel: 'Bengaluru',
        password: '123',
        confirmPassword: '123',
      );
      expect(shortPassErr, contains('at least 6'));
      expect(repo.authStage, AuthEntryStage.welcome);

      // Password mismatch rejected
      final mismatchErr = await repo.registerAccount(
        fullName: 'Meera Nair',
        role: AppRole.child,
        contact: 'meera@wecare.org',
        wardLabel: 'Bengaluru',
        password: 'password1',
        confirmPassword: 'password2',
      );
      expect(mismatchErr, contains('do not match'));

      // Valid registration succeeds and stores salted password hash
      final okErr = await repo.registerAccount(
        fullName: 'Meera Nair',
        role: AppRole.child,
        contact: 'meera@wecare.org',
        wardLabel: 'Bengaluru',
        password: 'password123',
        confirmPassword: 'password123',
      );
      expect(okErr, isNull);
      expect(repo.authStage, AuthEntryStage.authenticated);
      expect(repo.activeAccount.fullName, 'Meera Nair');
      expect(repo.activeAccount.passwordHash, isNot(equals('password123')));

      // Duplicate contact rejected
      final dupErr = await repo.registerAccount(
        fullName: 'Meera Duplicate',
        role: AppRole.child,
        contact: 'MEERA@wecare.org',
        wardLabel: 'Bengaluru',
        password: 'password123',
        confirmPassword: 'password123',
      );
      expect(dupErr, contains('already exists'));

      // App restart restores logged-in session cleanly
      final restartedRepo = EcosystemRepository(prefs: prefs);
      addTearDown(restartedRepo.dispose);
      expect(restartedRepo.authStage, AuthEntryStage.authenticated);
      expect(restartedRepo.activeAccount.contact, 'meera@wecare.org');

      // Wrong password rejected after sign out
      await restartedRepo.signOutToWelcome();
      expect(restartedRepo.authStage, AuthEntryStage.welcome);

      final wrongLogin = await restartedRepo.signInWithCredentials(
        role: AppRole.child,
        identifier: 'meera@wecare.org',
        password: 'wrongpassword',
      );
      expect(wrongLogin, contains('Incorrect password'));
      expect(restartedRepo.authStage, AuthEntryStage.welcome);

      // Correct password signs back in
      final validLogin = await restartedRepo.signInWithCredentials(
        role: AppRole.child,
        identifier: 'meera@wecare.org',
        password: 'password123',
      );
      expect(validLogin, isNull);
      expect(restartedRepo.authStage, AuthEntryStage.authenticated);

      // Sign out clears persisted session across restart
      await restartedRepo.signOutToWelcome();
      final afterSignOutRepo = EcosystemRepository(prefs: prefs);
      addTearDown(afterSignOutRepo.dispose);
      expect(afterSignOutRepo.authStage, AuthEntryStage.welcome);
    });

    test('verifies Senior OTP and 4-digit Quick PIN accurately', () async {
      final repo = EcosystemRepository();
      addTearDown(repo.dispose);

      expect(repo.requestSeniorOtp('123'), contains('valid 10-digit'));
      expect(repo.requestSeniorOtp('8281363016'), isNull);
      final generatedOtp = repo.pendingSeniorOtpCode;
      expect(generatedOtp, isNotNull);
      expect(generatedOtp!.length, 4);

      final wrongOtpErr = await repo.verifySeniorOtpAndSignIn(
        rawPhone: '8281363016',
        otp: '0000',
      );
      expect(wrongOtpErr, contains('Incorrect OTP'));
      expect(repo.authStage, AuthEntryStage.welcome);

      final okOtpErr = await repo.verifySeniorOtpAndSignIn(
        rawPhone: '+91 8281363016',
        otp: generatedOtp,
      );
      expect(okOtpErr, isNull);
      expect(repo.authStage, AuthEntryStage.authenticated);

      await repo.signOutToWelcome();

      // Test seeded Harry PIN ('1234') vs wrong PIN
      final badPinErr = await repo.verifySeniorPinAndSignIn(
        rawPhone: '8281363016',
        pin: '9999',
      );
      expect(badPinErr, contains('Incorrect 4-digit PIN'));

      final okPinErr = await repo.verifySeniorPinAndSignIn(
        rawPhone: '8281363016',
        pin: '1234',
      );
      expect(okPinErr, isNull);
      expect(repo.authStage, AuthEntryStage.authenticated);
    });
  });

  group('WeatherService & Jose Weather Assessment', () {
    test('detects device coordinates, fetches live forecast & lets Jose assess it',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      final mockClient = MockClient((request) async {
        if (request.url.host == 'api.open-meteo.com') {
          return http.Response(
            jsonEncode({
              'current': {
                'temperature_2m': 31.4,
                'relative_humidity_2m': 78,
                'apparent_temperature': 35.2,
                'is_day': 1,
                'weather_code': 61,
                'wind_speed_10m': 14.5,
              },
              'daily': {
                'temperature_2m_max': [33.0],
                'temperature_2m_min': [25.0],
                'precipitation_probability_max': [75],
              },
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'locality': 'Edappally',
            'city': 'Kochi',
            'principalSubdivision': 'Kerala',
          }),
          200,
        );
      });

      final weatherService = WeatherService(
        httpClient: mockClient,
        locationResolverOverride: () async => const ResolvedCoordinates(
          latitude: 9.9312,
          longitude: 76.2673,
          isDeviceGps: true,
        ),
      );

      final repo = EcosystemRepository(
        prefs: prefs,
        weatherService: weatherService,
      );
      addTearDown(repo.dispose);

      // Tool execution fetches weather from device coordinates
      final executor = JoseToolExecutor(
        repository: repo,
        launchService: const ExternalLaunchService(enableLaunch: false),
      );
      final toolResult = await executor.execute(
        call: GeminiToolCall(
          id: 'tc_weather',
          name: 'get_current_weather',
          args: const {'refresh': true},
        ),
        reminders: const [],
        onSaveReminders: (_) async {},
        onSwitchLanguage: (_) async {},
        onEndConversation: (_) async {},
      );

      expect(toolResult['status'], 'ok');
      expect(toolResult['location'], 'Edappally, Kochi');
      expect(toolResult['isDeviceGpsLocation'], isTrue);
      expect(toolResult['seniorAssessment'], contains('31°C'));
      expect(toolResult['seniorAssessment'], contains('Rainy'));
      expect(toolResult['seniorAssessment'], contains('umbrella'));

      // Cached weather persists across repository restart
      final restoredRepo = EcosystemRepository(
        prefs: prefs,
        weatherService: weatherService,
      );
      addTearDown(restoredRepo.dispose);
      expect(restoredRepo.currentWeather, isNotNull);
      expect(restoredRepo.currentWeather!.locationLabel, 'Edappally, Kochi');

      // Asking Jose via text answers using device-location weather assessment
      final controller = JoseAssistantController(
        repository: restoredRepo,
        storage: JoseStorageService(prefs: prefs),
        audioIo: JoseAudioIoService(enablePlatformPlugins: false),
        geminiLive: JoseGeminiLiveService(),
        toolExecutor: executor,
        enablePlatformPermissions: false,
        enableLiveConnection: false,
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.sendTextMessage('How is the weather outside today?');

      expect(
        controller.messages.any(
          (m) =>
              m.sender == JoseMessageSender.systemTool &&
              m.toolName == 'get_current_weather',
        ),
        isTrue,
      );
      expect(
        controller.messages.any(
          (m) =>
              m.sender == JoseMessageSender.jose &&
              m.text.contains('Edappally, Kochi') &&
              m.text.contains('umbrella'),
        ),
        isTrue,
      );
    });
  });

  group('JoseSecretVault & API key isolation', () {
    test('provides embedded runtime key without persisting plaintext to prefs',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final repo = EcosystemRepository(prefs: prefs);
      addTearDown(repo.dispose);

      final storage = JoseStorageService(prefs: prefs);
      final controller = JoseAssistantController(
        repository: repo,
        storage: storage,
        audioIo: JoseAudioIoService(enablePlatformPlugins: false),
        geminiLive: JoseGeminiLiveService(),
        toolExecutor: JoseToolExecutor(
          repository: repo,
          launchService: const ExternalLaunchService(enableLaunch: false),
        ),
        enablePlatformPermissions: false,
        enableLiveConnection: false,
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      // Default key resolves dynamically without polluting SharedPreferences or override field
      final builtInKey = JoseConstants.resolvedDefaultGeminiApiKey;
      expect(builtInKey.length, 53);
      expect(controller.effectiveApiKey, builtInKey);
      expect(controller.hasCustomOverrideApiKey, isFalse);
      expect(controller.customOverrideApiKey, isEmpty);

      // Saving non-key setting keeps SharedPreferences free of the built-in key
      await controller.updateSettings(
        controller.settings.copyWith(voiceName: 'Aoede'),
      );
      final rawPrefs = prefs.getString('jose_settings_v1') ?? '';
      expect(rawPrefs, isNot(contains(builtInKey)));

      // Setting custom override uses custom key, and clearing reverts to built-in key
      await controller.updateSettings(
        controller.settings.copyWith(geminiApiKey: 'custom_override_123'),
      );
      expect(controller.hasCustomOverrideApiKey, isTrue);
      expect(controller.effectiveApiKey, 'custom_override_123');

      await controller.updateSettings(
        controller.settings.copyWith(geminiApiKey: ''),
      );
      expect(controller.hasCustomOverrideApiKey, isFalse);
      expect(controller.effectiveApiKey, builtInKey);
    });
  });

  group('Daily Medicine Intake Refresh & AI Medical Report Routine', () {
    test('automatically resets daily medicine intake & check-in on a new day',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      final day1Repo = EcosystemRepository(
        prefs: prefs,
        clock: () => DateTime(2026, 12, 5, 9, 0),
      );
      addTearDown(day1Repo.dispose);

      // Senior marks medicines taken and checks in on Dec 5
      day1Repo.toggleMedicineTaken(day1Repo.medicines.first.id);
      await day1Repo.logWellnessGood();
      expect(day1Repo.takenMedicinesCount, 1);
      expect(day1Repo.checkedInToday, isTrue);

      // Re-opening later on the SAME day preserves taken status
      final sameDayRepo = EcosystemRepository(
        prefs: prefs,
        clock: () => DateTime(2026, 12, 5, 20, 0),
      );
      addTearDown(sameDayRepo.dispose);
      expect(sameDayRepo.takenMedicinesCount, 1);
      expect(sameDayRepo.checkedInToday, isTrue);

      // Opening on the NEXT day (Dec 6) automatically resets taken & check-in
      final nextDayRepo = EcosystemRepository(
        prefs: prefs,
        clock: () => DateTime(2026, 12, 6, 7, 30),
      );
      addTearDown(nextDayRepo.dispose);
      expect(nextDayRepo.takenMedicinesCount, 0);
      expect(nextDayRepo.medicines.every((m) => !m.taken), isTrue);
      expect(nextDayRepo.checkedInToday, isFalse);
      expect(nextDayRepo.lastDailyResetDate, '2026-12-06');

      // Manual reset mid-day also works
      nextDayRepo.toggleMedicineTaken(nextDayRepo.medicines.first.id);
      expect(nextDayRepo.takenMedicinesCount, 1);
      await nextDayRepo.resetDailyMedicinesNow();
      expect(nextDayRepo.takenMedicinesCount, 0);
    });

    test('analyzes uploaded medical report with Gemini Interactions & persists routine',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      final mockClient = MockClient((request) async {
        expect(request.url.host, 'generativelanguage.googleapis.com');
        expect(request.url.path, '/v1beta/interactions');
        return http.Response(
          jsonEncode({
            'steps': [
              {
                'type': 'model_output',
                'content': [
                  {
                    'type': 'text',
                    'text': jsonEncode({
                      'reportTitle': 'HbA1c & BP Checkup PDF',
                      'clinicalSummary':
                          'Mildly elevated fasting glucose; steady BP.',
                      'workouts': [
                        '20-minute morning walk after breakfast',
                        '10-minute seated chair stretches',
                      ],
                      'foodGuidance': [
                        'Prefer ragi or oats with steamed vegetables',
                        'Avoid sugary tea and deep-fried snacks',
                      ],
                      'hydrationGoal':
                          'Drink 8 small glasses of plain water between 7 AM and 7 PM.',
                      'dailyHabits': [
                        'Log fasting sugar once a week before breakfast',
                      ],
                      'cautionNote':
                          'Continue prescribed Metformin & Amlodipine; stop walking if dizzy.',
                    }),
                  }
                ],
              }
            ],
          }),
          200,
        );
      });

      final aiService = MedicalReportAiService(httpClient: mockClient);
      final repo = EcosystemRepository(
        prefs: prefs,
        medicalReportAiService: aiService,
      );
      addTearDown(repo.dispose);

      final routine = await repo.analyzeMedicalReportAndPublishRoutine(
        reportNotes: 'HbA1c 7.1%, BP 135/85',
        fileName: 'lab_report.pdf',
      );
      expect(routine.generatedByAi, isTrue);
      expect(routine.workouts.first, contains('morning walk'));
      expect(routine.hydrationGoal, contains('8 small glasses'));

      // Persists across restart
      final restoredRepo = EcosystemRepository(prefs: prefs);
      addTearDown(restoredRepo.dispose);
      expect(restoredRepo.elderCareRoutine, isNotNull);
      expect(
        restoredRepo.elderCareRoutine!.reportTitle,
        'HbA1c & BP Checkup PDF',
      );
    });

    test('converts uploaded camera/gallery images and text files into PDF in-app',
        () async {
      // 1. Convert a valid 1x1 PNG image (e.g. photo scan) to PDF
      final pngBytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
      );
      final convertedImage = await ReportPdfConverter.ensurePdf(
        bytes: Uint8List.fromList(pngBytes),
        fileName: 'lab_scan.png',
      );
      expect(convertedImage.wasConverted, isTrue);
      expect(convertedImage.pdfFileName, 'lab_scan.pdf');
      expect(
        String.fromCharCodes(convertedImage.pdfBytes.take(5)),
        '%PDF-',
      );

      // 2. Convert a plain text / custom file to PDF
      final txtBytes = Uint8List.fromList(
        utf8.encode('Blood sugar fasting 140 mg/dL. Walk daily 20 mins.'),
      );
      final convertedTxt = await ReportPdfConverter.ensurePdf(
        bytes: txtBytes,
        fileName: 'notes.csv',
      );
      expect(convertedTxt.wasConverted, isTrue);
      expect(convertedTxt.pdfFileName, 'notes.pdf');
      expect(
        String.fromCharCodes(convertedTxt.pdfBytes.take(5)),
        '%PDF-',
      );

      // 3. Pass an existing PDF straight through unchanged
      final passThrough = await ReportPdfConverter.ensurePdf(
        bytes: convertedImage.pdfBytes,
        fileName: 'already.pdf',
      );
      expect(passThrough.wasConverted, isFalse);
      expect(passThrough.pdfFileName, 'already.pdf');
    });

    test('auto-deletes Jose chat messages after 24 hours', () async {
      final now = DateTime(2026, 12, 5, 12, 0);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'jose_transcript_v1': jsonEncode([
          JoseConversationMessage(
            id: 'old_msg',
            sender: JoseMessageSender.user,
            text: 'Yesterday morning question',
            timestamp: now.subtract(const Duration(hours: 25)),
          ).toJson(),
          JoseConversationMessage(
            id: 'fresh_msg',
            sender: JoseMessageSender.jose,
            text: 'Recent answer 2 hours ago',
            timestamp: now.subtract(const Duration(hours: 2)),
          ).toJson(),
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = EcosystemRepository(prefs: prefs);
      addTearDown(repo.dispose);

      var fakeClock = now;
      final storage = JoseStorageService(
        prefs: prefs,
        clock: () => fakeClock,
      );
      final controller = JoseAssistantController(
        repository: repo,
        storage: storage,
        audioIo: JoseAudioIoService(enablePlatformPlugins: false),
        geminiLive: JoseGeminiLiveService(),
        toolExecutor: JoseToolExecutor(
          repository: repo,
          launchService: const ExternalLaunchService(enableLaunch: false),
        ),
        enablePlatformPermissions: false,
        enableLiveConnection: false,
        clock: () => fakeClock,
      );
      addTearDown(controller.dispose);

      await controller.initialize();
      expect(controller.messages.length, 1);
      expect(controller.messages.first.id, 'fresh_msg');

      // Advance clock 23 hours later (fresh_msg is now 25h old -> auto-deleted)
      fakeClock = now.add(const Duration(hours: 23));
      controller.pruneExpiredMessages();
      expect(controller.messages, isEmpty);
    });

    test('reads ONLY recommendations (no filename/title) in selected language via Jose',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final repo = EcosystemRepository(prefs: prefs);
      addTearDown(repo.dispose);

      await repo.analyzeMedicalReportAndPublishRoutine(
        reportNotes: 'Fasting sugar 150, BP 140/90',
        fileName: 'secret_lab_report_2026.pdf',
      );
      await repo.setLocaleCode('hi');

      final hindiSpeech = MedicalReportAiService.buildRecommendationsOnlySpeech(
        repo.elderCareRoutine!,
        localeCode: 'hi',
      );
      expect(hindiSpeech, isNot(contains('secret_lab_report_2026.pdf')));
      expect(hindiSpeech, contains('व्यायाम'));
      expect(hindiSpeech, contains('भोजन'));
      expect(hindiSpeech, contains('पानी'));

      final controller = JoseAssistantController(
        repository: repo,
        storage: JoseStorageService(prefs: prefs),
        audioIo: JoseAudioIoService(enablePlatformPlugins: false),
        geminiLive: JoseGeminiLiveService(),
        toolExecutor: JoseToolExecutor(
          repository: repo,
          launchService: const ExternalLaunchService(enableLaunch: false),
        ),
        enablePlatformPermissions: false,
        enableLiveConnection: false,
      );
      addTearDown(controller.dispose);

      final spokenByJose = await controller.readCareRoutineWithJose();
      expect(spokenByJose, isNotNull);
      expect(spokenByJose, isNot(contains('secret_lab_report_2026')));
      expect(controller.settings.language, JoseLanguage.hindi);
      expect(
        controller.messages.any(
          (m) =>
              m.sender == JoseMessageSender.jose &&
              m.text.contains('व्यायाम'),
        ),
        isTrue,
      );
    });

    test('WakeWordMatcher and GoodbyePhraseMatcher match multilingual phrases and extract commands', () {
      expect(WakeWordMatcher.matches('Hey Tom'), isTrue);
      expect(WakeWordMatcher.matches('hey thomas check weather'), isTrue);
      expect(WakeWordMatcher.matches('ഹേയ് ടോം'), isTrue);
      expect(WakeWordMatcher.matches('हे टॉम'), isTrue);
      expect(WakeWordMatcher.matches('ஹே டாம்'), isTrue);
      expect(WakeWordMatcher.matches('good morning everyone'), isFalse);

      expect(
        WakeWordMatcher.extractTrailingCommand('Hey Tom, check my blood pressure'),
        'check my blood pressure',
      );
      expect(WakeWordMatcher.extractTrailingCommand('Hey Tom'), isEmpty);

      expect(GoodbyePhraseMatcher.matches('Goodbye'), isTrue);
      expect(GoodbyePhraseMatcher.matches('Bye Tom, talk later'), isTrue);
      expect(GoodbyePhraseMatcher.matches('good night'), isTrue);
      expect(GoodbyePhraseMatcher.matches('अलविदा टॉम'), isTrue);
      expect(GoodbyePhraseMatcher.matches('good morning Tom'), isFalse);
    });

    test('JoseAssistantController opens Tom on wake-word and returns Home on goodbye', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = EcosystemRepository(startAuthenticated: true);
      addTearDown(repo.dispose);

      final wakeService = JoseWakeWordService(enablePlatformPlugins: false);
      final controller = JoseAssistantController(
        repository: repo,
        storage: JoseStorageService(prefs: prefs),
        audioIo: JoseAudioIoService(enablePlatformPlugins: false),
        geminiLive: JoseGeminiLiveService(),
        toolExecutor: JoseToolExecutor(
          repository: repo,
          launchService: const ExternalLaunchService(enableLaunch: false),
        ),
        wakeWordService: wakeService,
        enablePlatformPermissions: false,
        enableLiveConnection: false,
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      expect(controller.handsFreeWakeEnabled, isTrue);
      await controller.setHandsFreeWakeEnabled(false);
      expect(controller.handsFreeWakeEnabled, isFalse);
      await controller.setHandsFreeWakeEnabled(true);
      expect(controller.handsFreeWakeEnabled, isTrue);

      expect(repo.seniorSubRoute, SeniorSubRoute.home);
      await controller.handleWakeWordDetected('check my medicines');
      expect(repo.seniorSubRoute, SeniorSubRoute.joseAssistant);

      controller.geminiLive.onInputTranscript?.call('Goodbye Tom');
      controller.geminiLive.onTurnComplete?.call();
      await Future<void>.delayed(const Duration(milliseconds: 2200));

      expect(repo.seniorSubRoute, SeniorSubRoute.home);
      expect(controller.phase, JoseAssistantPhase.standby);
    });

    test('JoseWakeWordService encodes 16kHz WAV and parses Gemini wake results', () {
      final wav = JoseWakeWordService.encodeWav16k(
        Float32List.fromList([0.0, 0.5, -0.5, 0.25]),
      );
      expect(wav.length, 44 + 8);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');

      final bareWake = JoseWakeWordService.parseGeminiWakeResult(
        '{"wake": true, "transcript": "Hey Tom", "command": "Tom"}',
      );
      expect(bareWake.wake, isTrue);
      expect(bareWake.command, isEmpty);

      final withCmd = JoseWakeWordService.parseGeminiWakeResult(
        '```json\n{"wake": true, "transcript": "Hey Tom check weather", "command": "Hey Tom check weather"}\n```',
      );
      expect(withCmd.wake, isTrue);
      expect(withCmd.command, 'check weather');
    });
  });
}
