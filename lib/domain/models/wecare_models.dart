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
  });

  final String id;
  final String fullName;
  final AppRole role;
  final String contact;
  final String wardLabel;
  final String subtitle;
  final bool approved;

  bool get isDesktopApp => role == AppRole.admin || role == AppRole.splitDemo;

  WeCareAccount copyWith({
    String? fullName,
    String? contact,
    String? wardLabel,
    String? subtitle,
    bool? approved,
  }) {
    return WeCareAccount(
      id: id,
      fullName: fullName ?? this.fullName,
      role: role,
      contact: contact ?? this.contact,
      wardLabel: wardLabel ?? this.wardLabel,
      subtitle: subtitle ?? this.subtitle,
      approved: approved ?? this.approved,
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
    );
  }
}
