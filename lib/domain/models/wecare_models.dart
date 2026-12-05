// Core immutable domain models for the WeCare ecosystem.

enum AppRole {
  senior,
  child,
  admin,
  splitDemo,
}

enum AuthEntryStage {
  welcome,
  seniorAuth,
  seniorSetup,
  familyAuth,
  adminAuth,
  authenticated,
}

enum SeniorViewMode {
  simple,
  intermediate,
}

enum SeniorSubRoute {
  home,
  medicines,
  services,
  silverWisdom,
  safeDigitalHelper,
  joseAssistant,
}

enum MoodOption {
  happy,
  okay,
  lonely,
}

enum SosPhase {
  idle,
  countdown,
  active,
}

enum ScamVerdict {
  danger,
  caution,
  noRedFlags,
}

enum PaymentOption {
  cashOnDelivery,
  childPaysRemotely,
}

class MedicineItem {
  const MedicineItem({
    required this.id,
    required this.name,
    required this.dosage,
    required this.slotLabel,
    required this.taken,
    this.hour24 = 8,
    this.minute = 0,
    this.frequency = 'Once daily',
    this.refillRequested = false,
  });

  final String id;
  final String name;
  final String dosage;
  final String slotLabel;
  final bool taken;
  final int hour24;
  final int minute;
  final String frequency;
  final bool refillRequested;

  MedicineItem copyWith({
    String? name,
    String? dosage,
    String? slotLabel,
    bool? taken,
    int? hour24,
    int? minute,
    String? frequency,
    bool? refillRequested,
  }) {
    return MedicineItem(
      id: id,
      name: name ?? this.name,
      dosage: dosage ?? this.dosage,
      slotLabel: slotLabel ?? this.slotLabel,
      taken: taken ?? this.taken,
      hour24: hour24 ?? this.hour24,
      minute: minute ?? this.minute,
      frequency: frequency ?? this.frequency,
      refillRequested: refillRequested ?? this.refillRequested,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'dosage': dosage,
        'slotLabel': slotLabel,
        'taken': taken,
        'hour24': hour24,
        'minute': minute,
        'frequency': frequency,
        'refillRequested': refillRequested,
      };

  factory MedicineItem.fromJson(Map<String, dynamic> json) => MedicineItem(
        id: json['id'] as String,
        name: json['name'] as String,
        dosage: json['dosage'] as String,
        slotLabel: json['slotLabel'] as String,
        taken: json['taken'] as bool? ?? false,
        hour24: json['hour24'] as int? ?? 8,
        minute: json['minute'] as int? ?? 0,
        frequency: json['frequency'] as String? ?? 'Once daily',
        refillRequested: json['refillRequested'] as bool? ?? false,
      );
}

class MedicalCardInfo {
  const MedicalCardInfo({
    required this.seniorName,
    required this.age,
    required this.bloodGroup,
    required this.conditions,
    required this.allergies,
    required this.address,
    required this.emergencyContactName,
    required this.emergencyContactPhone,
  });

  final String seniorName;
  final int age;
  final String bloodGroup;
  final String conditions;
  final String allergies;
  final String address;
  final String emergencyContactName;
  final String emergencyContactPhone;

  MedicalCardInfo copyWith({
    String? seniorName,
    int? age,
    String? bloodGroup,
    String? conditions,
    String? allergies,
    String? address,
    String? emergencyContactName,
    String? emergencyContactPhone,
  }) {
    return MedicalCardInfo(
      seniorName: seniorName ?? this.seniorName,
      age: age ?? this.age,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      conditions: conditions ?? this.conditions,
      allergies: allergies ?? this.allergies,
      address: address ?? this.address,
      emergencyContactName: emergencyContactName ?? this.emergencyContactName,
      emergencyContactPhone:
          emergencyContactPhone ?? this.emergencyContactPhone,
    );
  }
}

class LinkedNeighbour {
  const LinkedNeighbour({
    required this.id,
    required this.name,
    required this.phone,
    required this.distanceLabel,
    required this.houseLabel,
    required this.isPrimary,
  });

  final String id;
  final String name;
  final String phone;
  final String distanceLabel;
  final String houseLabel;
  final bool isPrimary;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'distanceLabel': distanceLabel,
        'houseLabel': houseLabel,
        'isPrimary': isPrimary,
      };

  factory LinkedNeighbour.fromJson(Map<String, dynamic> json) =>
      LinkedNeighbour(
        id: json['id'] as String,
        name: json['name'] as String,
        phone: json['phone'] as String,
        distanceLabel: json['distanceLabel'] as String? ?? 'Nearby',
        houseLabel: json['houseLabel'] as String? ?? '',
        isPrimary: json['isPrimary'] as bool? ?? false,
      );
}

class ServicePartner {
  const ServicePartner({
    required this.id,
    required this.name,
    required this.category,
    required this.fixedRateLabel,
    required this.fixedFeeInr,
    required this.phone,
    required this.verifiedByRwa,
  });

  final String id;
  final String name;
  final String category;
  final String fixedRateLabel;
  final int fixedFeeInr;
  final String phone;
  final bool verifiedByRwa;
}

class ServiceRequest {
  const ServiceRequest({
    required this.id,
    required this.title,
    required this.partnerName,
    required this.feeInr,
    required this.paymentOption,
    required this.escortRequested,
    required this.escortAcceptedBy,
    required this.paidByChild,
    required this.statusLabel,
    required this.createdAtLabel,
  });

  final String id;
  final String title;
  final String partnerName;
  final int feeInr;
  final PaymentOption paymentOption;
  final bool escortRequested;
  final String? escortAcceptedBy;
  final bool paidByChild;
  final String statusLabel;
  final String createdAtLabel;

  ServiceRequest copyWith({
    String? escortAcceptedBy,
    bool? paidByChild,
    String? statusLabel,
  }) {
    return ServiceRequest(
      id: id,
      title: title,
      partnerName: partnerName,
      feeInr: feeInr,
      paymentOption: paymentOption,
      escortRequested: escortRequested,
      escortAcceptedBy: escortAcceptedBy ?? this.escortAcceptedBy,
      paidByChild: paidByChild ?? this.paidByChild,
      statusLabel: statusLabel ?? this.statusLabel,
      createdAtLabel: createdAtLabel,
    );
  }
}

class SilverWisdomOffer {
  const SilverWisdomOffer({
    required this.id,
    required this.title,
    required this.description,
    required this.directionLabel,
    required this.isSeniorToCommunity,
    required this.isActive,
  });

  final String id;
  final String title;
  final String description;
  final String directionLabel;
  final bool isSeniorToCommunity;
  final bool isActive;

  SilverWisdomOffer copyWith({bool? isActive}) {
    return SilverWisdomOffer(
      id: id,
      title: title,
      description: description,
      directionLabel: directionLabel,
      isSeniorToCommunity: isSeniorToCommunity,
      isActive: isActive ?? this.isActive,
    );
  }
}

class WisdomExchangeSession {
  const WisdomExchangeSession({
    required this.id,
    required this.title,
    required this.partnerName,
    required this.scheduleLabel,
    required this.isSeniorTeaching,
    required this.accepted,
  });

  final String id;
  final String title;
  final String partnerName;
  final String scheduleLabel;
  final bool isSeniorTeaching;
  final bool accepted;

  WisdomExchangeSession copyWith({bool? accepted}) {
    return WisdomExchangeSession(
      id: id,
      title: title,
      partnerName: partnerName,
      scheduleLabel: scheduleLabel,
      isSeniorTeaching: isSeniorTeaching,
      accepted: accepted ?? this.accepted,
    );
  }
}

class GratitudeNote {
  const GratitudeNote({
    required this.id,
    required this.fromName,
    required this.message,
    required this.timeLabel,
  });

  final String id;
  final String fromName;
  final String message;
  final String timeLabel;
}

class VolunteerKycCandidate {
  const VolunteerKycCandidate({
    required this.id,
    required this.name,
    required this.roleLabel,
    required this.addressLabel,
    required this.verificationSummary,
    required this.approved,
  });

  final String id;
  final String name;
  final String roleLabel;
  final String addressLabel;
  final String verificationSummary;
  final bool approved;

  VolunteerKycCandidate copyWith({bool? approved}) {
    return VolunteerKycCandidate(
      id: id,
      name: name,
      roleLabel: roleLabel,
      addressLabel: addressLabel,
      verificationSummary: verificationSummary,
      approved: approved ?? this.approved,
    );
  }
}

class CommunityEvent {
  const CommunityEvent({
    required this.id,
    required this.title,
    required this.whenWhere,
    required this.rsvpJoined,
  });

  final String id;
  final String title;
  final String whenWhere;
  final bool rsvpJoined;

  CommunityEvent copyWith({bool? rsvpJoined}) {
    return CommunityEvent(
      id: id,
      title: title,
      whenWhere: whenWhere,
      rsvpJoined: rsvpJoined ?? this.rsvpJoined,
    );
  }
}

class ScamAnalysisResult {
  const ScamAnalysisResult({
    required this.verdict,
    required this.headline,
    required this.advice,
    required this.matchedPhrases,
    required this.inputText,
  });

  final ScamVerdict verdict;
  final String headline;
  final String advice;
  final List<String> matchedPhrases;
  final String inputText;
}

class WardSummary {
  const WardSummary({
    required this.wardName,
    required this.seniorsCount,
    required this.verifiedVolunteers,
    required this.status,
  });

  final String wardName;
  final int seniorsCount;
  final int verifiedVolunteers;
  final String status;
}

/// Persistent account record for Senior (Mobile), Family Member (Mobile),
/// and Combined Volunteer + RWA Admin (Desktop).
class WeCareAccount {
  const WeCareAccount({
    required this.id,
    required this.fullName,
    required this.role,
    required this.contact,
    required this.wardLabel,
    required this.subtitle,
    this.approved = true,
    this.passwordHash,
    this.pinHash,
  });

  final String id;
  final String fullName;
  final AppRole role;
  final String contact;
  final String wardLabel;
  final String subtitle;
  final bool approved;
  final String? passwordHash;
  final String? pinHash;

  bool get isDesktopApp => role == AppRole.admin || role == AppRole.splitDemo;

  WeCareAccount copyWith({
    String? fullName,
    String? contact,
    String? wardLabel,
    String? subtitle,
    bool? approved,
    String? passwordHash,
    String? pinHash,
  }) {
    return WeCareAccount(
      id: id,
      fullName: fullName ?? this.fullName,
      role: role,
      contact: contact ?? this.contact,
      wardLabel: wardLabel ?? this.wardLabel,
      subtitle: subtitle ?? this.subtitle,
      approved: approved ?? this.approved,
      passwordHash: passwordHash ?? this.passwordHash,
      pinHash: pinHash ?? this.pinHash,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'fullName': fullName,
        'role': role.name,
        'contact': contact,
        'wardLabel': wardLabel,
        'subtitle': subtitle,
        'approved': approved,
        if (passwordHash != null) 'passwordHash': passwordHash,
        if (pinHash != null) 'pinHash': pinHash,
      };

  factory WeCareAccount.fromJson(Map<String, dynamic> json) {
    final roleName = json['role'] as String? ?? 'senior';
    final parsedRole = AppRole.values.firstWhere(
      (r) => r.name == roleName,
      orElse: () => AppRole.senior,
    );
    return WeCareAccount(
      id: json['id'] as String,
      fullName: json['fullName'] as String,
      role: parsedRole,
      contact: json['contact'] as String? ?? '',
      wardLabel: json['wardLabel'] as String? ?? 'Ward 12',
      subtitle: json['subtitle'] as String? ?? '',
      approved: json['approved'] as bool? ?? true,
      passwordHash: json['passwordHash'] as String?,
      pinHash: json['pinHash'] as String?,
    );
  }
}

/// Real-time local weather snapshot detected from device coordinates + Open-Meteo.
class WeatherReport {
  const WeatherReport({
    required this.latitude,
    required this.longitude,
    required this.locationLabel,
    required this.temperatureC,
    required this.feelsLikeC,
    required this.humidityPercent,
    required this.windSpeedKmh,
    required this.weatherCode,
    required this.conditionLabel,
    required this.seniorAdvice,
    required this.isDay,
    required this.fetchedAt,
    this.tempMinC,
    this.tempMaxC,
    this.rainChancePercent,
    this.isDeviceGpsLocation = true,
  });

  final double latitude;
  final double longitude;
  final String locationLabel;
  final double temperatureC;
  final double feelsLikeC;
  final int humidityPercent;
  final double windSpeedKmh;
  final int weatherCode;
  final String conditionLabel;
  final String seniorAdvice;
  final bool isDay;
  final DateTime fetchedAt;
  final double? tempMinC;
  final double? tempMaxC;
  final int? rainChancePercent;
  final bool isDeviceGpsLocation;

  String get temperatureRounded => '${temperatureC.round()}°C';

  Map<String, dynamic> toJson() => {
        'latitude': latitude,
        'longitude': longitude,
        'locationLabel': locationLabel,
        'temperatureC': temperatureC,
        'feelsLikeC': feelsLikeC,
        'humidityPercent': humidityPercent,
        'windSpeedKmh': windSpeedKmh,
        'weatherCode': weatherCode,
        'conditionLabel': conditionLabel,
        'seniorAdvice': seniorAdvice,
        'isDay': isDay,
        'fetchedAt': fetchedAt.toIso8601String(),
        if (tempMinC != null) 'tempMinC': tempMinC,
        if (tempMaxC != null) 'tempMaxC': tempMaxC,
        if (rainChancePercent != null) 'rainChancePercent': rainChancePercent,
        'isDeviceGpsLocation': isDeviceGpsLocation,
      };

  factory WeatherReport.fromJson(Map<String, dynamic> json) {
    return WeatherReport(
      latitude: (json['latitude'] as num?)?.toDouble() ?? 12.9716,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 77.5946,
      locationLabel: json['locationLabel'] as String? ?? 'Local Area',
      temperatureC: (json['temperatureC'] as num?)?.toDouble() ?? 26.0,
      feelsLikeC: (json['feelsLikeC'] as num?)?.toDouble() ?? 26.0,
      humidityPercent: (json['humidityPercent'] as num?)?.toInt() ?? 55,
      windSpeedKmh: (json['windSpeedKmh'] as num?)?.toDouble() ?? 8.0,
      weatherCode: (json['weatherCode'] as num?)?.toInt() ?? 0,
      conditionLabel: json['conditionLabel'] as String? ?? 'Clear sky',
      seniorAdvice: json['seniorAdvice'] as String? ?? '',
      isDay: json['isDay'] as bool? ?? true,
      fetchedAt: DateTime.tryParse(json['fetchedAt'] as String? ?? '') ??
          DateTime.now(),
      tempMinC: (json['tempMinC'] as num?)?.toDouble(),
      tempMaxC: (json['tempMaxC'] as num?)?.toDouble(),
      rainChancePercent: (json['rainChancePercent'] as num?)?.toInt(),
      isDeviceGpsLocation: json['isDeviceGpsLocation'] as bool? ?? true,
    );
  }
}

/// AI-generated daily workout, nutrition, hydration, and habit routine
/// produced from an uploaded elder medical report.
class ElderCareRoutine {
  const ElderCareRoutine({
    required this.reportTitle,
    required this.clinicalSummary,
    required this.workouts,
    required this.foodGuidance,
    required this.hydrationGoal,
    required this.dailyHabits,
    required this.cautionNote,
    required this.generatedAt,
    required this.uploadedBy,
    this.generatedByAi = true,
  });

  final String reportTitle;
  final String clinicalSummary;
  final List<String> workouts;
  final List<String> foodGuidance;
  final String hydrationGoal;
  final List<String> dailyHabits;
  final String cautionNote;
  final DateTime generatedAt;
  final String uploadedBy;
  final bool generatedByAi;

  Map<String, dynamic> toJson() => {
        'reportTitle': reportTitle,
        'clinicalSummary': clinicalSummary,
        'workouts': workouts,
        'foodGuidance': foodGuidance,
        'hydrationGoal': hydrationGoal,
        'dailyHabits': dailyHabits,
        'cautionNote': cautionNote,
        'generatedAt': generatedAt.toIso8601String(),
        'uploadedBy': uploadedBy,
        'generatedByAi': generatedByAi,
      };

  factory ElderCareRoutine.fromJson(Map<String, dynamic> json) {
    List<String> stringList(String key) {
      final raw = json[key] as List<dynamic>? ?? const [];
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    return ElderCareRoutine(
      reportTitle: json['reportTitle'] as String? ?? 'Medical Report Routine',
      clinicalSummary: json['clinicalSummary'] as String? ?? '',
      workouts: stringList('workouts'),
      foodGuidance: stringList('foodGuidance'),
      hydrationGoal: json['hydrationGoal'] as String? ??
          '6–8 small glasses of water spaced through the day.',
      dailyHabits: stringList('dailyHabits'),
      cautionNote: json['cautionNote'] as String? ??
          'Follow your doctor\'s primary prescription and stop any exercise if dizzy.',
      generatedAt: DateTime.tryParse(json['generatedAt'] as String? ?? '') ??
          DateTime.now(),
      uploadedBy: json['uploadedBy'] as String? ?? 'Family Caregiver',
      generatedByAi: json['generatedByAi'] as bool? ?? true,
    );
  }
}
