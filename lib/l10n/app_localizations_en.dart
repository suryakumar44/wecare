// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'WeCare';

  @override
  String get appTagline => 'Age With Dignity';

  @override
  String get backToHome => 'Back to Home';

  @override
  String get tapToSpeak => 'Tap & Speak (Voice Helper)';

  @override
  String get readAloud => 'Read Aloud';

  @override
  String get roleSenior => 'Senior';

  @override
  String get roleBuddy => 'Neighbour';

  @override
  String get roleFamily => 'Family';

  @override
  String get roleSplitDemo => 'Live Split View';

  @override
  String get goodMorning => 'Good Morning';

  @override
  String get goodAfternoon => 'Good Afternoon';

  @override
  String get goodEvening => 'Good Evening';

  @override
  String get sosBannerTitle => 'NEED HELP NOW';

  @override
  String get sosBannerSubtitle => 'Alerts your neighbour, family & ambulance';

  @override
  String get sosCountdownTitle => 'Sending Emergency Alert';

  @override
  String get sosCountdownHint =>
      'Tap the green button below if this was a mistake';

  @override
  String get sosCancelButton => 'I Am Safe — Cancel Alert';

  @override
  String get sosActiveTitle => 'Help Is On The Way';

  @override
  String get sosDispatchedTo =>
      'Alert sent to Neighbour Justin (180m away), Surya, and Medical Card shared.';

  @override
  String get sosResolvedButton => 'Mark Safe & Close Alert';

  @override
  String get imGoodButton => 'I\'m Doing Good Today';

  @override
  String get imGoodDone => 'Checked in today — Family notified';

  @override
  String get moodPrompt => 'How are you feeling today?';

  @override
  String get moodHappy => 'Happy';

  @override
  String get moodOkay => 'Okay';

  @override
  String get moodLonely => 'Lonely';

  @override
  String get tileMedicines => 'My Medicines & Health';

  @override
  String get tileMedicinesSub => 'Check pills, reminders & Medical Card';

  @override
  String get tileServices => 'Ask Neighbour & Services';

  @override
  String get tileServicesSub => 'Groceries, medicines, rides & local directory';

  @override
  String get tileCommunity => 'Talk & Connect';

  @override
  String get tileCommunitySub => 'Call your Buddy, meetups & share your wisdom';

  @override
  String get tileSafety => 'Safe Digital Helper';

  @override
  String get tileSafetySub => 'Check scam messages & practice UPI safely';

  @override
  String medsDueCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count medicines due today',
      one: '1 medicine due now',
      zero: 'All medicines taken today!',
    );
    return '$_temp0';
  }

  @override
  String get medTakeButton => 'I Took This';

  @override
  String get medTakenLabel => 'Taken';

  @override
  String get medRefillButton => 'Request Refill from Neighbour';

  @override
  String get medRefillSent => 'Refill Requested';

  @override
  String get myMedicalCard => 'My Medical Card';

  @override
  String get errandRequestTitle => 'What help do you need today?';

  @override
  String get errandMedicine => 'Medicine Pickup';

  @override
  String get errandGrocery => 'Groceries';

  @override
  String get errandRide => 'Auto / Ride';

  @override
  String get errandBank => 'Bank / Govt Help';

  @override
  String get verifiedDirectory => 'Verified Local Directory';

  @override
  String get callNow => 'Call Now';

  @override
  String get buddyTitle => 'Your Community Buddy';

  @override
  String get circleTitle => 'Neighbourhood Circle';

  @override
  String get dignityTitle => 'How I Can Help Neighbours';

  @override
  String get dignitySubtitle =>
      'Share your experience, stories, or a friendly hand';

  @override
  String get scamShieldTitle => 'Is This Message Safe?';

  @override
  String get scamCheckButton => 'Check Message Safety';

  @override
  String get upiSandboxTitle => 'Risk-Free UPI Practice';

  @override
  String get upiSandboxNote => 'Practice Mode — ₹0 real money used';

  @override
  String get roleVolunteer => 'Volunteer';

  @override
  String get roleAdmin => 'RWA Admin';

  @override
  String get viewSimple => 'Simple';

  @override
  String get viewIntermediate => 'Intermediate';

  @override
  String get chooseViewTitle => 'Choose Your Screen View';

  @override
  String get keepCurrentView => 'Keep Current View';

  @override
  String get modeLockedNote =>
      'Screen view is locked by Surya for your comfort.';

  @override
  String get silverWisdomTitle => 'Silver Wisdom Exchange';

  @override
  String get silverWisdomSub =>
      'Two-way dignity: share your skills & get friendly tech help';

  @override
  String get restingToday => 'Resting Today';

  @override
  String get restingTodaySub => 'Pause requests anytime without guilt';

  @override
  String get gratitudeWall => 'Gratitude Wall';

  @override
  String get qrHandshakeTitle => 'Zero-Password QR Setup';

  @override
  String get linkedNeighboursTitle => 'Linked Nearest Neighbours';

  @override
  String get zeroAppNote =>
      'No WeCare app needed — reached via SIM Call & WhatsApp';
}
