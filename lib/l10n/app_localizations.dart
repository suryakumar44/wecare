import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_ml.dart';
import 'app_localizations_ta.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('hi'),
    Locale('ml'),
    Locale('ta'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'WeCare'**
  String get appTitle;

  /// No description provided for @appTagline.
  ///
  /// In en, this message translates to:
  /// **'Age With Dignity'**
  String get appTagline;

  /// No description provided for @backToHome.
  ///
  /// In en, this message translates to:
  /// **'Back to Home'**
  String get backToHome;

  /// No description provided for @tapToSpeak.
  ///
  /// In en, this message translates to:
  /// **'Tap & Speak (Voice Helper)'**
  String get tapToSpeak;

  /// No description provided for @readAloud.
  ///
  /// In en, this message translates to:
  /// **'Read Aloud'**
  String get readAloud;

  /// No description provided for @roleSenior.
  ///
  /// In en, this message translates to:
  /// **'Senior'**
  String get roleSenior;

  /// No description provided for @roleBuddy.
  ///
  /// In en, this message translates to:
  /// **'Neighbour'**
  String get roleBuddy;

  /// No description provided for @roleFamily.
  ///
  /// In en, this message translates to:
  /// **'Family'**
  String get roleFamily;

  /// No description provided for @roleSplitDemo.
  ///
  /// In en, this message translates to:
  /// **'Live Split View'**
  String get roleSplitDemo;

  /// No description provided for @goodMorning.
  ///
  /// In en, this message translates to:
  /// **'Good Morning'**
  String get goodMorning;

  /// No description provided for @goodAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good Afternoon'**
  String get goodAfternoon;

  /// No description provided for @goodEvening.
  ///
  /// In en, this message translates to:
  /// **'Good Evening'**
  String get goodEvening;

  /// No description provided for @sosBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'NEED HELP NOW'**
  String get sosBannerTitle;

  /// No description provided for @sosBannerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Alerts your neighbour, family & ambulance'**
  String get sosBannerSubtitle;

  /// No description provided for @sosCountdownTitle.
  ///
  /// In en, this message translates to:
  /// **'Sending Emergency Alert'**
  String get sosCountdownTitle;

  /// No description provided for @sosCountdownHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the green button below if this was a mistake'**
  String get sosCountdownHint;

  /// No description provided for @sosCancelButton.
  ///
  /// In en, this message translates to:
  /// **'I Am Safe — Cancel Alert'**
  String get sosCancelButton;

  /// No description provided for @sosActiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Help Is On The Way'**
  String get sosActiveTitle;

  /// No description provided for @sosDispatchedTo.
  ///
  /// In en, this message translates to:
  /// **'Alert sent to Neighbour Justin (180m away), Surya, and Medical Card shared.'**
  String get sosDispatchedTo;

  /// No description provided for @sosResolvedButton.
  ///
  /// In en, this message translates to:
  /// **'Mark Safe & Close Alert'**
  String get sosResolvedButton;

  /// No description provided for @imGoodButton.
  ///
  /// In en, this message translates to:
  /// **'I\'m Doing Good Today'**
  String get imGoodButton;

  /// No description provided for @imGoodDone.
  ///
  /// In en, this message translates to:
  /// **'Checked in today — Family notified'**
  String get imGoodDone;

  /// No description provided for @moodPrompt.
  ///
  /// In en, this message translates to:
  /// **'How are you feeling today?'**
  String get moodPrompt;

  /// No description provided for @moodHappy.
  ///
  /// In en, this message translates to:
  /// **'Happy'**
  String get moodHappy;

  /// No description provided for @moodOkay.
  ///
  /// In en, this message translates to:
  /// **'Okay'**
  String get moodOkay;

  /// No description provided for @moodLonely.
  ///
  /// In en, this message translates to:
  /// **'Lonely'**
  String get moodLonely;

  /// No description provided for @tileMedicines.
  ///
  /// In en, this message translates to:
  /// **'My Medicines & Health'**
  String get tileMedicines;

  /// No description provided for @tileMedicinesSub.
  ///
  /// In en, this message translates to:
  /// **'Check pills, reminders & Medical Card'**
  String get tileMedicinesSub;

  /// No description provided for @tileServices.
  ///
  /// In en, this message translates to:
  /// **'Ask Neighbour & Services'**
  String get tileServices;

  /// No description provided for @tileServicesSub.
  ///
  /// In en, this message translates to:
  /// **'Groceries, medicines, rides & local directory'**
  String get tileServicesSub;

  /// No description provided for @tileCommunity.
  ///
  /// In en, this message translates to:
  /// **'Talk & Connect'**
  String get tileCommunity;

  /// No description provided for @tileCommunitySub.
  ///
  /// In en, this message translates to:
  /// **'Call your Buddy, meetups & share your wisdom'**
  String get tileCommunitySub;

  /// No description provided for @tileSafety.
  ///
  /// In en, this message translates to:
  /// **'Safe Digital Helper'**
  String get tileSafety;

  /// No description provided for @tileSafetySub.
  ///
  /// In en, this message translates to:
  /// **'Check scam messages & practice UPI safely'**
  String get tileSafetySub;

  /// No description provided for @medsDueCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{All medicines taken today!} =1{1 medicine due now} other{{count} medicines due today}}'**
  String medsDueCount(int count);

  /// No description provided for @medTakeButton.
  ///
  /// In en, this message translates to:
  /// **'I Took This'**
  String get medTakeButton;

  /// No description provided for @medTakenLabel.
  ///
  /// In en, this message translates to:
  /// **'Taken'**
  String get medTakenLabel;

  /// No description provided for @medRefillButton.
  ///
  /// In en, this message translates to:
  /// **'Request Refill from Neighbour'**
  String get medRefillButton;

  /// No description provided for @medRefillSent.
  ///
  /// In en, this message translates to:
  /// **'Refill Requested'**
  String get medRefillSent;

  /// No description provided for @myMedicalCard.
  ///
  /// In en, this message translates to:
  /// **'My Medical Card'**
  String get myMedicalCard;

  /// No description provided for @errandRequestTitle.
  ///
  /// In en, this message translates to:
  /// **'What help do you need today?'**
  String get errandRequestTitle;

  /// No description provided for @errandMedicine.
  ///
  /// In en, this message translates to:
  /// **'Medicine Pickup'**
  String get errandMedicine;

  /// No description provided for @errandGrocery.
  ///
  /// In en, this message translates to:
  /// **'Groceries'**
  String get errandGrocery;

  /// No description provided for @errandRide.
  ///
  /// In en, this message translates to:
  /// **'Auto / Ride'**
  String get errandRide;

  /// No description provided for @errandBank.
  ///
  /// In en, this message translates to:
  /// **'Bank / Govt Help'**
  String get errandBank;

  /// No description provided for @verifiedDirectory.
  ///
  /// In en, this message translates to:
  /// **'Verified Local Directory'**
  String get verifiedDirectory;

  /// No description provided for @callNow.
  ///
  /// In en, this message translates to:
  /// **'Call Now'**
  String get callNow;

  /// No description provided for @buddyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your Community Buddy'**
  String get buddyTitle;

  /// No description provided for @circleTitle.
  ///
  /// In en, this message translates to:
  /// **'Neighbourhood Circle'**
  String get circleTitle;

  /// No description provided for @dignityTitle.
  ///
  /// In en, this message translates to:
  /// **'How I Can Help Neighbours'**
  String get dignityTitle;

  /// No description provided for @dignitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Share your experience, stories, or a friendly hand'**
  String get dignitySubtitle;

  /// No description provided for @scamShieldTitle.
  ///
  /// In en, this message translates to:
  /// **'Is This Message Safe?'**
  String get scamShieldTitle;

  /// No description provided for @scamCheckButton.
  ///
  /// In en, this message translates to:
  /// **'Check Message Safety'**
  String get scamCheckButton;

  /// No description provided for @upiSandboxTitle.
  ///
  /// In en, this message translates to:
  /// **'Risk-Free UPI Practice'**
  String get upiSandboxTitle;

  /// No description provided for @upiSandboxNote.
  ///
  /// In en, this message translates to:
  /// **'Practice Mode — ₹0 real money used'**
  String get upiSandboxNote;

  /// No description provided for @roleVolunteer.
  ///
  /// In en, this message translates to:
  /// **'Volunteer'**
  String get roleVolunteer;

  /// No description provided for @roleAdmin.
  ///
  /// In en, this message translates to:
  /// **'RWA Admin'**
  String get roleAdmin;

  /// No description provided for @viewSimple.
  ///
  /// In en, this message translates to:
  /// **'Simple'**
  String get viewSimple;

  /// No description provided for @viewIntermediate.
  ///
  /// In en, this message translates to:
  /// **'Intermediate'**
  String get viewIntermediate;

  /// No description provided for @chooseViewTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose Your Screen View'**
  String get chooseViewTitle;

  /// No description provided for @keepCurrentView.
  ///
  /// In en, this message translates to:
  /// **'Keep Current View'**
  String get keepCurrentView;

  /// No description provided for @modeLockedNote.
  ///
  /// In en, this message translates to:
  /// **'Screen view is locked by Surya for your comfort.'**
  String get modeLockedNote;

  /// No description provided for @silverWisdomTitle.
  ///
  /// In en, this message translates to:
  /// **'Silver Wisdom Exchange'**
  String get silverWisdomTitle;

  /// No description provided for @silverWisdomSub.
  ///
  /// In en, this message translates to:
  /// **'Two-way dignity: share your skills & get friendly tech help'**
  String get silverWisdomSub;

  /// No description provided for @restingToday.
  ///
  /// In en, this message translates to:
  /// **'Resting Today'**
  String get restingToday;

  /// No description provided for @restingTodaySub.
  ///
  /// In en, this message translates to:
  /// **'Pause requests anytime without guilt'**
  String get restingTodaySub;

  /// No description provided for @gratitudeWall.
  ///
  /// In en, this message translates to:
  /// **'Gratitude Wall'**
  String get gratitudeWall;

  /// No description provided for @qrHandshakeTitle.
  ///
  /// In en, this message translates to:
  /// **'Zero-Password QR Setup'**
  String get qrHandshakeTitle;

  /// No description provided for @linkedNeighboursTitle.
  ///
  /// In en, this message translates to:
  /// **'Linked Nearest Neighbours'**
  String get linkedNeighboursTitle;

  /// No description provided for @zeroAppNote.
  ///
  /// In en, this message translates to:
  /// **'No WeCare app needed — reached via SIM Call & WhatsApp'**
  String get zeroAppNote;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'hi', 'ml', 'ta'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'hi':
      return AppLocalizationsHi();
    case 'ml':
      return AppLocalizationsMl();
    case 'ta':
      return AppLocalizationsTa();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
