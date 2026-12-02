import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/external_launch_service.dart';
import 'package:wecare/data/services/jose_assistant_controller.dart';
import 'package:wecare/data/services/jose_audio_io_service.dart';
import 'package:wecare/data/services/jose_gemini_live_service.dart';
import 'package:wecare/data/services/jose_storage_service.dart';
import 'package:wecare/data/services/jose_tool_executor.dart';
import 'package:wecare/data/services/local_medicine_notification_service.dart';
import 'package:wecare/data/services/scam_detector_service.dart';
import 'package:wecare/data/services/voice_intent_service.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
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
}
