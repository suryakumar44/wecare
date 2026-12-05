import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wecare/data/repositories/ecosystem_repository.dart';
import 'package:wecare/data/services/alarm_ringer_service.dart';
import 'package:wecare/data/services/external_launch_service.dart';
import 'package:wecare/data/services/local_medicine_notification_service.dart';
import 'package:wecare/data/services/voice_speech_service.dart';
import 'package:wecare/data/services/weather_service.dart';
import 'package:wecare/domain/models/wecare_models.dart';
import 'package:wecare/main.dart';

WeCareApp _buildTestApp(
  EcosystemRepository repo, {
  SharedPreferences? prefs,
}) {
  return WeCareApp(
    repository: repo,
    prefs: prefs,
    speechService: VoiceSpeechService(enablePlatformPlugins: false),
    launchService: const ExternalLaunchService(enableLaunch: false),
    enablePlatformPlugins: false,
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Welcome -> Senior QR Sign In -> Simple Home flow',
      (WidgetTester tester) async {
    final repo = EcosystemRepository();
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('Independent at home.\nNever alone.'), findsOneWidget);
    await tester.ensureVisible(find.text('I Am a Senior Citizen'));
    await tester.tap(find.text('I Am a Senior Citizen'));
    await tester.pumpAndSettle();

    expect(find.text('Senior Sign In (Zero Passwords)'), findsOneWidget);
    await tester.ensureVisible(find.text('Scan Family QR Code (Instant)'));
    await tester.tap(find.text('Scan Family QR Code (Instant)'));
    await tester.pumpAndSettle();

    expect(find.text('View: Simple'), findsOneWidget);
    expect(find.text('NEED HELP NOW'), findsOneWidget);
  });

  testWidgets('Simple vs Intermediate mode switch requires confirmation',
      (WidgetTester tester) async {
    final repo = EcosystemRepository(startAuthenticated: true);
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('View: Simple'), findsOneWidget);

    await tester.tap(find.text('View: Simple'));
    await tester.pumpAndSettle();
    expect(find.text('Choose Your Screen View'), findsOneWidget);
    await tester.tap(find.text('Keep Current View'));
    await tester.pumpAndSettle();
    expect(find.text('View: Simple'), findsOneWidget);

    await tester.tap(find.text('View: Simple'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Intermediate Mode (Guided Cards)'));
    await tester.pumpAndSettle();
    expect(find.text('View: Intermediate'), findsOneWidget);
    expect(find.text('My Medicines & Health'), findsOneWidget);
  });

  testWidgets('SOS 3-second countdown can be safely cancelled or dispatched',
      (WidgetTester tester) async {
    final repo = EcosystemRepository(startAuthenticated: true);
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('NEED HELP NOW'));
    await tester.pump();
    expect(find.text('Sending Emergency Alert'), findsOneWidget);

    await tester.ensureVisible(find.text('I Am Safe — Cancel Alert'));
    await tester.tap(find.text('I Am Safe — Cancel Alert'));
    await tester.pumpAndSettle();
    expect(find.text('NEED HELP NOW'), findsOneWidget);

    await tester.tap(find.text('NEED HELP NOW'));
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Help Is On The Way'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);

    await tester.ensureVisible(find.text('Back to Home'));
    await tester.tap(find.text('Back to Home'));
    await tester.pumpAndSettle();
    expect(find.text('NEED HELP NOW'), findsOneWidget);

    await tester.tap(find.text('NEED HELP NOW'));
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Help Is On The Way'), findsOneWidget);

    await tester.ensureVisible(find.text('Mark Safe & Close Alert'));
    await tester.tap(find.text('Mark Safe & Close Alert'));
    await tester.pumpAndSettle();
    expect(find.text('NEED HELP NOW'), findsOneWidget);
  });

  testWidgets('Plumber + Child Pays Remotely flow & Coming Soon cards',
      (WidgetTester tester) async {
    final repo = EcosystemRepository(startAuthenticated: true);
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    // Use profile switcher to open Family dashboard
    await tester.ensureVisible(find.byIcon(Icons.account_circle_rounded));
    await tester.tap(find.byIcon(Icons.account_circle_rounded));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Family: Surya (Bengaluru)'));
    await tester.tap(find.text('Family: Surya (Bengaluru)'));
    await tester.pumpAndSettle();

    expect(find.text('Remote Family Care — Surya (Bengaluru)'), findsOneWidget);

    await tester.ensureVisible(find.text('Pay ₹150 Safely via UPI'));
    await tester.tap(find.text('Pay ₹150 Safely via UPI'));
    await tester.pumpAndSettle();
    expect(find.text('All verified RWA bills are settled! ✓'), findsOneWidget);

    await tester.ensureVisible(find.byIcon(Icons.account_circle_rounded));
    await tester.tap(find.byIcon(Icons.account_circle_rounded));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Senior: Harry (72)'));
    await tester.tap(find.text('Senior: Harry (72)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('View: Simple'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Intermediate Mode (Guided Cards)'));
    await tester.pumpAndSettle();

    // Safe Digital Helper & Silver Wisdom are disabled and show Coming Soon
    expect(find.text('Coming Soon'), findsNWidgets(2));
    await tester.ensureVisible(find.text('Safe Digital Helper'));
    await tester.tap(find.text('Safe Digital Helper'));
    await tester.pumpAndSettle();
    expect(repo.seniorSubRoute, SeniorSubRoute.home);
  });

  testWidgets('Talk & Connect and Safe Digital Helper stay disabled on Intermediate screen',
      (WidgetTester tester) async {
    final repo = EcosystemRepository(startAuthenticated: true);
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('View: Simple'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Intermediate Mode (Guided Cards)'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.text('Talk & Connect — Silver Wisdom Exchange'),
    );
    await tester.tap(find.text('Talk & Connect — Silver Wisdom Exchange'));
    await tester.pumpAndSettle();

    expect(repo.seniorSubRoute, SeniorSubRoute.home);
    expect(find.text('Coming Soon'), findsNWidgets(2));
  });

  testWidgets('Senior Simple Mode meets automated accessibility guidelines',
      (WidgetTester tester) async {
    final handle = tester.ensureSemantics();
    final repo = EcosystemRepository(startAuthenticated: true);
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('Welcome Screen meets automated accessibility guidelines',
      (WidgetTester tester) async {
    final handle = tester.ensureSemantics();
    final repo = EcosystemRepository();
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('Combined Desktop Admin portal meets accessibility guidelines',
      (WidgetTester tester) async {
    final handle = tester.ensureSemantics();
    final repo = EcosystemRepository(startAuthenticated: true);
    repo.setActiveRole(AppRole.admin);
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets(
      'Combined Desktop Admin (Volunteer + RWA KYC) + Family & Senior Mobile Medicine sync',
      (WidgetTester tester) async {
    final repo = EcosystemRepository();
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Admin Account (Volunteer & RWA)'));
    await tester.tap(find.text('Admin Account (Volunteer & RWA)'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Create Account'));
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'Aarav Sharma');
    await tester.enterText(
      find.byType(TextField).at(1),
      'aarav.volunteer@ward12rwa.org',
    );
    await tester.enterText(find.byType(TextField).at(2), 'ward12pass');
    await tester.enterText(find.byType(TextField).at(3), 'ward12pass');
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.text('Volunteer Field Badge (Pending Ward 12 KYC)'),
    );
    await tester.tap(find.text('Volunteer Field Badge (Pending Ward 12 KYC)'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.text('Create Admin Account & Open Desktop'),
    );
    await tester.tap(find.text('Create Admin Account & Open Desktop'));
    await tester.pumpAndSettle();

    expect(
      find.text('Indiranagar Ward 12 Community & RWA Admin Portal'),
      findsOneWidget,
    );
    expect(find.text('Pending Ward 12 RWA Approval'), findsOneWidget);

    await tester.ensureVisible(find.text('Approve RWA Badge').first);
    await tester.tap(find.text('Approve RWA Badge').first);
    await tester.pumpAndSettle();
    expect(find.text('Pending Ward 12 RWA Approval'), findsNothing);

    await tester.ensureVisible(find.text('Volunteer & Escorts'));
    await tester.tap(find.text('Volunteer & Escorts'));
    await tester.pumpAndSettle();
    expect(find.text('Safety Escorts & Local Errands'), findsOneWidget);

    await tester.ensureVisible(find.text('Family (Mobile)'));
    await tester.tap(find.text('Family (Mobile)'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('+ Add / Update Medicine Remotely'));
    await tester.tap(find.text('+ Add / Update Medicine Remotely'));
    await tester.pumpAndSettle();

    expect(find.text('Add / Update Parent Medicine'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).first,
      'Calcium 500mg',
    );
    await tester.ensureVisible(find.text('Save & Sync Alarm'));
    await tester.tap(find.text('Save & Sync Alarm'));
    await tester.pumpAndSettle();

    expect(find.textContaining('0 / 4 Taken'), findsOneWidget);

    await tester.ensureVisible(find.text('Senior (Mobile)'));
    await tester.tap(find.text('Senior (Mobile)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('View: Simple'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Intermediate Mode (Guided Cards)'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('My Medicines & Health'));
    await tester.tap(find.text('My Medicines & Health'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Calcium 500mg'), findsOneWidget);
  });

  testWidgets('Circular voice button opens Jose conversation and chat page',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final repo = EcosystemRepository(prefs: prefs, startAuthenticated: true);
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo, prefs: prefs));
    await tester.pumpAndSettle();

    // Old listening bar is removed; circular trigger button is present
    expect(find.textContaining('Listening hands-free'), findsNothing);
    expect(
      find.bySemanticsLabel('Talk to Tom, open voice assistant and chat'),
      findsOneWidget,
    );

    await tester.tap(
      find.bySemanticsLabel('Talk to Tom, open voice assistant and chat'),
    );
    await tester.pumpAndSettle();

    expect(repo.seniorSubRoute, SeniorSubRoute.joseAssistant);
    expect(find.text('Tom'), findsOneWidget);
    expect(
      find.text('Tap the circle above to talk with Tom'),
      findsOneWidget,
    );

    // Back to Home returns cleanly
    await tester.tap(find.text('Back to Home'));
    await tester.pumpAndSettle();
    expect(repo.seniorSubRoute, SeniorSubRoute.home);

    // Quick phrase pill opens Jose chat page
    await tester.ensureVisible(find.text('"My tap is leaking"'));
    await tester.tap(find.text('"My tap is leaking"'));
    await tester.pumpAndSettle();
    expect(repo.seniorSubRoute, SeniorSubRoute.joseAssistant);
    expect(
      find.text('My kitchen tap is leaking, send a plumber'),
      findsOneWidget,
    );
  });

  testWidgets('Jose Assistant page meets automated accessibility guidelines',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final handle = tester.ensureSemantics();
    final repo = EcosystemRepository(prefs: prefs, startAuthenticated: true);
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo, prefs: prefs));
    await tester.pumpAndSettle();

    await tester.tap(
      find.bySemanticsLabel('Talk to Tom, open voice assistant and chat'),
    );
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets(
      'Senior SOS immediately pops urgent alert dialogs in Family and Admin sections',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = EcosystemRepository(startAuthenticated: true);
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    // Senior triggers SOS
    await tester.ensureVisible(find.text('NEED HELP NOW'));
    await tester.tap(find.text('NEED HELP NOW'));
    await tester.pump();
    expect(repo.sosPhase, SosPhase.countdown);
    expect(find.text('EMERGENCY SOS'), findsOneWidget);

    // Switch to Family (Mobile) while countdown/SOS is running -> Family popup appears
    await tester.tap(find.text('Family (Mobile)'));
    await tester.pumpAndSettle();
    expect(find.text('URGENT SOS: Harry Needs Help!'), findsOneWidget);
    expect(
      find.text('Just-In-Time Medical Card (Unlocked During SOS)'),
      findsOneWidget,
    );

    // Dismiss popup via Acknowledge -> persistent Family SOS banner stays visible
    await tester.ensureVisible(find.text('Acknowledge'));
    await tester.tap(find.text('Acknowledge'));
    await tester.pumpAndSettle();
    expect(find.textContaining('URGENT: Appa triggered SOS!'), findsOneWidget);

    // Advance past 3-second countdown so SOS enters active phase
    await tester.pump(const Duration(seconds: 4));

    // Switch to Admin (Desktop) -> Admin SOS Escalation popup appears
    await tester.ensureVisible(find.text('Admin (Desktop)'));
    await tester.tap(find.text('Admin (Desktop)'));
    await tester.pumpAndSettle();
    expect(find.text('Ward 12 SOS Escalation: Harry'), findsOneWidget);
    expect(find.text('Dispatch Volunteer Escort Now'), findsOneWidget);

    await tester.ensureVisible(find.text('Dispatch Volunteer Escort Now'));
    await tester.tap(find.text('Dispatch Volunteer Escort Now'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Escort Assigned'), findsOneWidget);

    await tester.ensureVisible(find.text('Mark Resolved').last);
    await tester.tap(find.text('Mark Resolved').last);
    await tester.pumpAndSettle();
    expect(repo.sosPhase, SosPhase.idle);
    expect(find.text('Ward 12 SOS Escalation: Harry'), findsNothing);
  });

  testWidgets(
      'SOS routes push notification & alarm strictly to Family/Admin, not Senior',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final notifications = LocalMedicineNotificationService(
      enablePlatformPlugin: false,
    );
    final alarmRinger = AlarmRingerService(enableNativeAudio: false);
    final repo = EcosystemRepository(
      startAuthenticated: true,
      medicineNotifications: notifications,
      alarmRinger: alarmRinger,
    );
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    // Senior clicks SOS -> Senior phone does NOT fire Family push notification or alarm
    await tester.ensureVisible(find.text('NEED HELP NOW'));
    await tester.tap(find.text('NEED HELP NOW'));
    await tester.pump();
    expect(notifications.sosNotificationSentCount, 0);
    expect(alarmRinger.sosAlarmStartCount, 0);

    // Switch to Family account -> Meera gets SOS push notification + alarm ring
    await tester.tap(find.text('Family (Mobile)'));
    await tester.pumpAndSettle();
    expect(notifications.sosNotificationSentCount, 1);
    expect(alarmRinger.sosAlarmStartCount, 1);
    expect(repo.isSosAlarmRinging, isTrue);

    await tester.ensureVisible(find.text('Silence Family Alarm Ring'));
    await tester.tap(find.text('Silence Family Alarm Ring'));
    await tester.pumpAndSettle();
    expect(repo.isSosAlarmRinging, isFalse);

    repo.resolveSos();
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Mood section is removed from Simple and Intermediate while Extra-Large Text stays active',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();

    final repo = EcosystemRepository(prefs: prefs, startAuthenticated: true);
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo, prefs: prefs));
    await tester.pumpAndSettle();

    expect(find.text('How are you feeling today?'), findsNothing);
    expect(find.text('Extra-Large Text'), findsOneWidget);

    await tester.ensureVisible(find.text('Extra-Large Text'));
    await tester.tap(find.text('Extra-Large Text'));
    await tester.pumpAndSettle();
    expect(repo.extraLargeText, isTrue);

    await tester.ensureVisible(find.text('View: Simple'));
    await tester.tap(find.text('View: Simple'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Intermediate Mode (Guided Cards)'));
    await tester.pumpAndSettle();

    expect(find.text('How are you feeling today?'), findsNothing);
  });

  testWidgets(
      'Family adds, edits time/frequency, removes medicine syncing to Senior & alarm rings',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final notifications = LocalMedicineNotificationService(
      enablePlatformPlugin: false,
    );
    final alarmRinger = AlarmRingerService(enableNativeAudio: false);
    final repo = EcosystemRepository(
      startAuthenticated: true,
      medicineNotifications: notifications,
      alarmRinger: alarmRinger,
    );
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    // Family adds medicine with frequency Twice daily
    await tester.tap(find.text('Family (Mobile)'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('+ Add / Update Medicine Remotely'));
    await tester.tap(find.text('+ Add / Update Medicine Remotely'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Atorvastatin 10mg');
    await tester.ensureVisible(find.text('Twice daily'));
    await tester.tap(find.text('Twice daily'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Save & Sync Alarm'));
    await tester.tap(find.text('Save & Sync Alarm'));
    await tester.pumpAndSettle();

    expect(find.text('Atorvastatin 10mg'), findsOneWidget);
    expect(find.textContaining('Twice daily'), findsOneWidget);

    // Edit time & frequency from Family dashboard
    await tester.ensureVisible(find.text('Edit').last);
    await tester.tap(find.text('Edit').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(2), '9:30 PM');
    await tester.ensureVisible(find.text('Three times daily'));
    await tester.tap(find.text('Three times daily'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save & Sync Alarm'));
    await tester.pumpAndSettle();

    expect(find.textContaining('9:30 PM • Three times daily'), findsOneWidget);

    // Switch to Senior Intermediate -> MedicinesScreen shows updated medicine
    await tester.ensureVisible(find.text('Senior (Mobile)'));
    await tester.tap(find.text('Senior (Mobile)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View: Simple'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Intermediate Mode (Guided Cards)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('My Medicines & Health'));
    await tester.tap(find.text('My Medicines & Health'));
    await tester.pumpAndSettle();

    expect(find.text('Atorvastatin 10mg'), findsOneWidget);
    expect(find.text('9:30 PM • Three times daily'), findsOneWidget);

    // Ring medicine alarm on Senior & mark taken to stop alarm
    await tester.ensureVisible(find.text('Test Medicine Alarm Ring'));
    await tester.tap(find.text('Test Medicine Alarm Ring'));
    await tester.pumpAndSettle();
    expect(alarmRinger.medicineAlarmStartCount, 1);
    expect(find.textContaining('MEDICINE ALARM:'), findsOneWidget);

    await tester.tap(find.text('Take Now & Stop Alarm'));
    await tester.pumpAndSettle();
    expect(alarmRinger.isRinging, isFalse);

    // Family removes Atorvastatin 10mg -> disappears on Senior list too
    await tester.ensureVisible(find.text('Family (Mobile)'));
    await tester.tap(find.text('Family (Mobile)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Remove').last);
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();

    expect(
      repo.medicines.any((m) => m.name == 'Atorvastatin 10mg'),
      isFalse,
    );
  });

  testWidgets(
      'Family login validation, password verification & auth screen accessibility',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = EcosystemRepository();
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    // Open Family Member Account login screen
    await tester.tap(find.text('Family Member Account'));
    await tester.pumpAndSettle();

    // Automated accessibility audit on RoleAuthScreen
    final handle = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();

    // Submitting wrong password displays clear error banner and stays signed out
    await tester.enterText(find.byType(TextField).at(1), 'wrong123');
    await tester.ensureVisible(find.text('Sign In to Family Mobile App'));
    await tester.tap(find.text('Sign In to Family Mobile App'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Incorrect password'), findsOneWidget);
    expect(repo.authStage, AuthEntryStage.familyAuth);

    // Valid seeded password ('wecare123') authenticates cleanly
    await tester.enterText(find.byType(TextField).at(1), 'wecare123');
    await tester.tap(find.text('Sign In to Family Mobile App'));
    await tester.pumpAndSettle();
    expect(repo.authStage, AuthEntryStage.authenticated);
    expect(repo.activeRole, AppRole.child);
    expect(find.text('+ Add / Update Medicine Remotely'), findsOneWidget);
  });

  testWidgets('Senior OTP & PIN verification + SeniorAuthScreen accessibility',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = EcosystemRepository();
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('I Am a Senior Citizen'));
    await tester.pumpAndSettle();

    // Automated accessibility audit on SeniorAuthScreen
    final handle = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();

    // Switch to 4-Digit Quick PIN and verify rejection of wrong PIN + acceptance of demo PIN
    await tester.ensureVisible(find.text('4-Digit Quick PIN'));
    await tester.tap(find.text('4-Digit Quick PIN'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(1), '0000');
    await tester.ensureVisible(find.text('Verify PIN & Enter Home'));
    await tester.tap(find.text('Verify PIN & Enter Home'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Incorrect 4-digit PIN'), findsOneWidget);
    expect(repo.authStage, AuthEntryStage.seniorAuth);

    await tester.enterText(find.byType(TextField).at(1), '1234');
    await tester.tap(find.text('Verify PIN & Enter Home'));
    await tester.pumpAndSettle();
    expect(repo.authStage, AuthEntryStage.authenticated);
    expect(repo.activeRole, AppRole.senior);
    expect(find.text('NEED HELP NOW'), findsOneWidget);
  });

  testWidgets(
      'Senior home shows detected location weather & Ask Jose assesses it',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final mockClient = MockClient((request) async {
      if (request.url.host == 'api.open-meteo.com') {
        return http.Response(
          jsonEncode({
            'current': {
              'temperature_2m': 27.0,
              'relative_humidity_2m': 60,
              'apparent_temperature': 28.0,
              'is_day': 1,
              'weather_code': 0,
              'wind_speed_10m': 9.0,
            },
            'daily': {
              'temperature_2m_max': [30.0],
              'temperature_2m_min': [21.0],
              'precipitation_probability_max': [10],
            },
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({'locality': 'Green Park', 'city': 'Bengaluru'}),
        200,
      );
    });

    final weatherService = WeatherService(
      httpClient: mockClient,
      locationResolverOverride: () async => const ResolvedCoordinates(
        latitude: 12.9716,
        longitude: 77.5946,
        isDeviceGps: true,
      ),
    );
    final repo = EcosystemRepository(
      startAuthenticated: true,
      weatherService: weatherService,
    );
    addTearDown(repo.dispose);
    await repo.refreshWeather();

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('27°C • Clear sky'), findsOneWidget);
    expect(find.textContaining('Green Park, Bengaluru (GPS)'), findsOneWidget);

    final handle = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();

    await tester.ensureVisible(find.text('Ask Tom'));
    await tester.tap(find.text('Ask Tom'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Green Park, Bengaluru'), findsWidgets);
    expect(find.textContaining('Comfortable weather'), findsWidgets);
  });

  testWidgets(
      'Family uploads medical report and Elder section displays AI workout, food & water routine',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = EcosystemRepository(startAuthenticated: true);
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    // Go to Family Member section
    await tester.tap(find.text('Family (Mobile)'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Upload Medical Report (AI)'));
    await tester.tap(find.text('Upload Medical Report (AI)'));
    await tester.pumpAndSettle();

    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('Any File'), findsOneWidget);

    await tester.enterText(
      find.byType(TextField).first,
      'Fasting sugar 155 mg/dL, mild knee stiffness, BP 140/90',
    );
    await tester.tap(find.text('Analyze Report & Publish to Elder'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Published on Elder Screen:'), findsOneWidget);

    // Switch back to Senior (Mobile) -> Routine appears on Elder home screen
    await tester.ensureVisible(find.text('Senior (Mobile)'));
    await tester.tap(find.text('Senior (Mobile)'));
    await tester.pumpAndSettle();

    expect(find.text('Daily Health Routine (From Family)'), findsOneWidget);
    expect(find.text('Gentle Workout & Movement'), findsOneWidget);
    expect(find.text('Food & Nutrition'), findsOneWidget);
    expect(find.text('Water & Hydration'), findsOneWidget);
    expect(find.text('Read with Tom'), findsOneWidget);

    final handle = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();

    // Tapping 'Read with Jose' opens Jose chat with recommendations (no file/title)
    await tester.ensureVisible(find.text('Read with Tom'));
    await tester.tap(find.text('Read with Tom'));
    await tester.pumpAndSettle();

    expect(
      find.text('Chat history auto-deletes after 24 hours'),
      findsOneWidget,
    );
    expect(find.textContaining('Workout and movement'), findsWidgets);
  });

  testWidgets('Senior Home shows Hands-Free Hey Tom status pill and toggles cleanly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = EcosystemRepository(startAuthenticated: true);
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('Hands-Free: Say "Hey Tom"'), findsWidgets);

    final handle = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();

    await tester.ensureVisible(find.text('Hands-Free: Say "Hey Tom"').first);
    await tester.tap(find.text('Hands-Free: Say "Hey Tom"').first);
    await tester.pumpAndSettle();

    expect(find.text('Hands-Free Paused — Tap to Resume'), findsWidgets);

    await tester.tap(find.text('Hands-Free Paused — Tap to Resume').first);
    await tester.pumpAndSettle();

    expect(find.text('Hands-Free: Say "Hey Tom"'), findsWidgets);
  });
}
