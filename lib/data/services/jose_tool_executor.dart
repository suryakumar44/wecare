import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/jose_models.dart';
import '../../domain/models/wecare_models.dart';
import '../repositories/ecosystem_repository.dart';
import 'external_launch_service.dart';
import 'jose_gemini_live_service.dart';
import 'medical_report_ai_service.dart';
import 'weather_service.dart';

/// Executes Jose's live function calls directly against WeCare's
/// [EcosystemRepository], [ExternalLaunchService], and reminders/notes store.
class JoseToolExecutor {
  JoseToolExecutor({
    required this.repository,
    required this.launchService,
  });

  final EcosystemRepository repository;
  final ExternalLaunchService launchService;
  static const _uuid = Uuid();

  Future<Map<String, dynamic>> execute({
    required GeminiToolCall call,
    required List<JoseReminderItem> reminders,
    required Future<void> Function(List<JoseReminderItem>) onSaveReminders,
    required Future<void> Function(JoseLanguage) onSwitchLanguage,
    required Future<void> Function(String summary) onEndConversation,
  }) async {
    final args = call.args;

    switch (call.name) {
      case 'schedule_medicine':
        final name = (args['name'] as String? ?? '').trim();
        final dosage = (args['dosage'] as String? ?? '1 Tablet').trim();
        final times = (args['times'] as List<dynamic>? ?? ['08:00'])
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
        final frequency = (args['frequency'] as String? ?? 'Once daily').trim();

        if (name.isEmpty) {
          return {'status': 'error', 'message': 'Medicine name is required.'};
        }

        final primarySlot = times.isNotEmpty ? times.first : '08:00';
        final parsed = EcosystemRepository.parseSlotTime(primarySlot);
        final formattedSlot = _format12Hour(parsed.hour24, parsed.minute);

        final existingIdx = repository.medicines.indexWhere(
          (m) => m.name.toLowerCase() == name.toLowerCase(),
        );
        final message = await repository.addOrUpdateMedicine(
          existingId:
              existingIdx >= 0 ? repository.medicines[existingIdx].id : null,
          name: name,
          dosage: dosage,
          slotLabel: formattedSlot,
          hour24: parsed.hour24,
          minute: parsed.minute,
          frequency: frequency,
        );

        return {
          'status': 'scheduled',
          'medicineName': name,
          'dosage': dosage,
          'slotLabel': formattedSlot,
          'frequency': frequency,
          'message': message,
        };

      case 'get_medicine_schedule':
        final pendingOnly = args['pendingOnly'] == true;
        final filtered = repository.medicines
            .where((m) => !pendingOnly || !m.taken)
            .map((m) => {
                  'id': m.id,
                  'name': m.name,
                  'dosage': m.dosage,
                  'slotLabel': m.slotLabel,
                  'frequency': m.frequency,
                  'taken': m.taken,
                  'refillRequested': m.refillRequested,
                })
            .toList();

        return {
          'date': DateFormat('yyyy-MM-dd').format(DateTime.now()),
          'dueCount': repository.dueMedicinesCount,
          'takenCount': repository.takenMedicinesCount,
          'totalCount': repository.medicines.length,
          'medicines': filtered,
        };

      case 'mark_medicine_taken':
        final query = (args['medicineName'] as String? ?? '').trim();
        if (repository.medicines.isEmpty) {
          return {'status': 'no_medicines', 'message': 'No medicines scheduled.'};
        }

        final med = _findMatchingMedicine(query);
        if (med.taken) {
          return {
            'status': 'already_taken',
            'medicine': med.name,
            'slot': med.slotLabel,
          };
        }
        repository.toggleMedicineTaken(med.id);
        if (repository.ringingMedicineAlarm?.id == med.id) {
          await repository.stopActiveAlarm();
        }
        return {
          'status': 'marked_taken',
          'medicine': med.name,
          'slot': med.slotLabel,
          'remainingDue': repository.dueMedicinesCount,
        };

      case 'request_medicine_refill':
        final query = (args['medicineName'] as String? ?? '').trim();
        if (repository.medicines.isEmpty) {
          return {'status': 'no_medicines'};
        }
        final med = _findMatchingMedicine(query);
        repository.requestMedicineRefill(med.id);
        return {
          'status': 'refill_requested',
          'medicine': med.name,
          'pharmacy': 'Sree Krishna Pharmacy',
        };

      case 'call_contact':
        final query = (args['query'] as String? ?? '').trim();
        return _callContact(query);

      case 'send_whatsapp_message':
        final query = (args['query'] as String? ?? 'Meera').trim();
        final message = (args['message'] as String? ?? '').trim();
        return _openWhatsApp(query, message);

      case 'add_linked_neighbour':
        final name = (args['name'] as String? ?? '').trim();
        final phone = (args['phoneNumber'] as String? ?? '').trim();
        final house = (args['houseLabel'] as String? ?? 'Nearby House').trim();
        if (name.isEmpty || phone.isEmpty) {
          return {
            'status': 'error',
            'message': 'Neighbour name and phone number are required.',
          };
        }
        repository.addLinkedNeighbour(
          name: name,
          phone: phone,
          houseLabel: house,
        );
        return {
          'status': 'neighbour_added',
          'name': name,
          'phoneNumber': phone,
        };

      case 'request_local_service':
        final serviceType =
            (args['serviceType'] as String? ?? 'plumber').toLowerCase();
        final partner = _findPartner(serviceType);
        final rawTitle = (args['title'] as String? ?? '').trim();
        final childPays = args['childPaysRemotely'] != false;
        final title = rawTitle.isNotEmpty
            ? rawTitle
            : '${partner.category} (Tom Voice)';
        repository.requestService(
          title: title,
          partner: partner,
          paymentOption: childPays
              ? PaymentOption.childPaysRemotely
              : PaymentOption.cashOnDelivery,
          escortRequested: true,
        );
        return {
          'status': 'service_requested',
          'title': title,
          'partner': partner.name,
          'fixedRate': partner.fixedRateLabel,
          'paymentOption':
              childPays ? 'Child Pays Remotely' : 'Cash on Delivery',
        };

      case 'log_wellness_good':
        await repository.logWellnessGood();
        return {
          'status': 'checked_in',
          'seniorName': repository.medicalCard.seniorName,
          'checkInTime': repository.checkInTimeLabel,
        };

      case 'trigger_sos':
        repository.triggerSosCountdown();
        return {
          'status': 'sos_countdown_started',
          'secondsRemaining': repository.sosSecondsRemaining,
        };

      case 'cancel_sos':
        if (repository.sosPhase == SosPhase.countdown) {
          repository.cancelSos();
          return {'status': 'sos_cancelled'};
        } else if (repository.sosPhase == SosPhase.active) {
          repository.resolveSos();
          return {'status': 'sos_resolved'};
        }
        return {'status': 'sos_not_active'};

      case 'set_extra_large_text':
        final enabled = args['enabled'] == true;
        repository.setExtraLargeText(enabled);
        return {'status': 'updated', 'extraLargeText': enabled};

      case 'switch_view_mode':
        final modeStr = (args['mode'] as String? ?? 'simple').toLowerCase();
        final mode = modeStr == 'intermediate'
            ? SeniorViewMode.intermediate
            : SeniorViewMode.simple;
        await repository.setSeniorViewMode(mode, bypassLock: true);
        return {'status': 'view_updated', 'mode': mode.name};

      case 'open_screen':
        final screen = (args['screen'] as String? ?? 'home').toLowerCase();
        repository.setActiveRole(AppRole.senior);
        switch (screen) {
          case 'medicines':
            repository.setSeniorSubRoute(SeniorSubRoute.medicines);
            return {'status': 'opened', 'screen': 'medicines'};
          case 'services':
            repository.setSeniorSubRoute(SeniorSubRoute.services);
            return {'status': 'opened', 'screen': 'services'};
          default:
            repository.setSeniorSubRoute(SeniorSubRoute.home);
            return {'status': 'opened', 'screen': 'home'};
        }

      case 'highlight_button':
        final controlId =
            (args['controlId'] as String? ?? 'sos_button').trim();
        repository.setActiveRole(AppRole.senior);
        repository.setSeniorSubRoute(SeniorSubRoute.home);
        if (repository.seniorViewMode != SeniorViewMode.simple) {
          await repository.setSeniorViewMode(
            SeniorViewMode.simple,
            bypassLock: true,
          );
        }
        repository.setHighlightedControl(
          controlId,
          label: _friendlyControlName(controlId),
        );
        return {
          'status': 'highlighted',
          'controlId': controlId,
          'label': _friendlyControlName(controlId),
        };

      case 'set_reminder_or_alarm':
        final title = (args['title'] as String? ?? '').trim();
        final dateTimeIso = (args['dateTimeIso'] as String? ?? '').trim();
        final notes = (args['notes'] as String? ?? '').trim();
        final reminder = JoseReminderItem(
          id: _uuid.v4(),
          title: title.isEmpty ? 'Reminder' : title,
          content: notes,
          scheduledIso: dateTimeIso,
          createdAtIso: DateTime.now().toIso8601String(),
        );
        final updated = List<JoseReminderItem>.from(reminders)
          ..insert(0, reminder);
        await onSaveReminders(updated);
        final parsedAt = DateTime.tryParse(dateTimeIso);
        if (parsedAt != null) {
          await repository.medicineNotifications.scheduleOneOffReminder(
            reminderId: reminder.id,
            title: reminder.title,
            body: notes.isEmpty ? 'Scheduled by Tom' : notes,
            scheduledAt: parsedAt,
          );
        }
        return {
          'status': 'scheduled',
          'title': reminder.title,
          'scheduledIso': reminder.scheduledIso,
        };

      case 'save_voice_note':
        final title = (args['title'] as String? ?? 'Voice Note').trim();
        final content = (args['content'] as String? ?? '').trim();
        final note = JoseReminderItem(
          id: _uuid.v4(),
          title: title,
          content: content,
          isNoteOnly: true,
          createdAtIso: DateTime.now().toIso8601String(),
        );
        final updated = List<JoseReminderItem>.from(reminders)..insert(0, note);
        await onSaveReminders(updated);
        return {
          'status': 'note_saved',
          'title': note.title,
        };

      case 'get_care_routine':
        final routine = repository.elderCareRoutine;
        if (routine == null) {
          return {
            'status': 'empty',
            'message':
                'No custom daily health routine has been uploaded by family yet.',
          };
        }
        return {
          'status': 'ok',
          'selectedLanguage': repository.localeCode,
          'workouts': routine.workouts,
          'foodGuidance': routine.foodGuidance,
          'hydrationGoal': routine.hydrationGoal,
          'dailyHabits': routine.dailyHabits,
          'cautionNote': routine.cautionNote,
          'spokenRecommendationsOnly':
              MedicalReportAiService.buildRecommendationsOnlySpeech(
            routine,
            localeCode: repository.localeCode,
          ),
        };

      case 'get_current_weather':
        final shouldRefresh = args['refresh'] == true;
        final report =
            (repository.currentWeather == null || shouldRefresh)
                ? await repository.refreshWeather(requestPermission: true)
                : repository.currentWeather;
        if (report == null) {
          return {
            'status': 'unavailable',
            'message':
                repository.weatherNote ??
                    'Unable to detect live weather right now. Please check internet connection.',
          };
        }
        return {
          'status': 'ok',
          'location': report.locationLabel,
          'isDeviceGpsLocation': report.isDeviceGpsLocation,
          'temperatureC': report.temperatureC,
          'feelsLikeC': report.feelsLikeC,
          'condition': report.conditionLabel,
          'humidityPercent': report.humidityPercent,
          'windSpeedKmh': report.windSpeedKmh,
          if (report.tempMinC != null) 'tempMinC': report.tempMinC,
          if (report.tempMaxC != null) 'tempMaxC': report.tempMaxC,
          if (report.rainChancePercent != null)
            'rainChancePercent': report.rainChancePercent,
          'seniorAssessment': WeatherService.formatJoseAssessment(report),
        };

      case 'get_daily_briefing':
        final now = DateTime.now();
        final pendingMeds = repository.medicines
            .where((m) => !m.taken)
            .map((m) => {
                  'name': m.name,
                  'dosage': m.dosage,
                  'slotLabel': m.slotLabel,
                })
            .toList();
        final weather = repository.currentWeather;
        return {
          'localDateTime': DateFormat('EEEE, MMM d, yyyy – hh:mm a').format(now),
          'seniorName': repository.medicalCard.seniorName,
          'checkedInToday': repository.checkedInToday,
          'pendingMedicines': pendingMeds,
          'takenCount': repository.takenMedicinesCount,
          'totalMedicines': repository.medicines.length,
          if (weather != null)
            'weatherSummary': WeatherService.formatJoseAssessment(weather),
          'activeServiceRequests': repository.serviceRequests
              .map((r) => {'title': r.title, 'status': r.statusLabel})
              .toList(),
          'upcomingReminders': reminders
              .where((r) => !r.isCompleted && !r.isNoteOnly)
              .take(5)
              .map((r) => {'title': r.title, 'scheduledIso': r.scheduledIso})
              .toList(),
          'savedNotesCount': reminders.where((r) => r.isNoteOnly).length,
        };

      case 'set_language':
        final langCode = (args['language'] as String? ?? 'auto').toLowerCase();
        final lang = JoseLanguage.fromCode(langCode);
        await onSwitchLanguage(lang);
        if (lang != JoseLanguage.auto) {
          await repository.setLocaleCode(lang.code);
        }
        return {
          'status': 'language_updated',
          'language': lang.displayName,
        };

      case 'end_conversation':
        final summary = (args['summary'] as String? ?? '').trim();
        await onEndConversation(summary);
        return {'status': 'ending_session'};

      default:
        return {
          'status': 'unknown_tool',
          'message': 'Tool ${call.name} is not implemented.',
        };
    }
  }

  Future<Map<String, dynamic>> _callContact(String rawQuery) async {
    final query = rawQuery.trim();
    final lower = query.toLowerCase();

    if (lower.contains('108') || lower.contains('ambulance')) {
      final launched = await launchService.callPhone('108');
      return {
        'status': launched ? 'call_initiated' : 'dialer_unavailable',
        'contact': 'Ambulance 108',
        'phoneNumber': '108',
      };
    }
    if (lower.contains('112') || lower.contains('police')) {
      final launched = await launchService.callPhone('112');
      return {
        'status': launched ? 'call_initiated' : 'dialer_unavailable',
        'contact': 'Emergency 112',
        'phoneNumber': '112',
      };
    }
    if (lower.contains('surya') ||
        lower.contains('meera') ||
        lower.contains('daughter') ||
        lower.contains('family') ||
        lower.contains('സൂര്യ') ||
        lower.contains('सूर्या') ||
        lower.contains('சூர்யா')) {
      final phone = repository.medicalCard.emergencyContactPhone;
      final launched = await launchService.callPhone(phone);
      return {
        'status': launched ? 'call_initiated' : 'dialer_unavailable',
        'contact': repository.medicalCard.emergencyContactName,
        'phoneNumber': phone,
      };
    }

    for (final nbr in repository.linkedNeighbours) {
      final words = nbr.name.toLowerCase().split(RegExp(r'[\s()]+'));
      if (words.any((w) => w.length >= 3 && lower.contains(w)) ||
          (nbr.name.toLowerCase().contains('justin') &&
              (lower.contains('ജസ്റ്റിൻ') ||
                  lower.contains('जस्टिन') ||
                  lower.contains('ஜஸ்டின்'))) ||
          (nbr.name.toLowerCase().contains('sayooj') &&
              (lower.contains('സയൂജ്') ||
                  lower.contains('सयूज') ||
                  lower.contains('சயூஜ்'))) ||
          (lower.contains('neighbour') && nbr.isPrimary)) {
        final launched = await launchService.callPhone(nbr.phone);
        return {
          'status': launched ? 'call_initiated' : 'dialer_unavailable',
          'contact': nbr.name,
          'phoneNumber': nbr.phone,
        };
      }
    }

    for (final partner in repository.partners) {
      final pLower = partner.name.toLowerCase();
      if (pLower.contains(lower) ||
          (lower.contains('plumber') && partner.id == 'partner_plumber') ||
          (lower.contains('pharmac') && partner.id == 'partner_pharmacy') ||
          (lower.contains('auto') && partner.id == 'partner_auto') ||
          (lower.contains('kirana') && partner.id == 'partner_groceries')) {
        final launched = await launchService.callPhone(partner.phone);
        return {
          'status': launched ? 'call_initiated' : 'dialer_unavailable',
          'contact': partner.name,
          'phoneNumber': partner.phone,
        };
      }
    }

    if (RegExp(r'^[+0-9\s-]{6,}$').hasMatch(query)) {
      final launched = await launchService.callPhone(query);
      return {
        'status': launched ? 'call_initiated' : 'dialer_unavailable',
        'contact': query,
        'phoneNumber': query,
      };
    }

    final deviceMatches = await launchService.searchContacts(query);
    if (deviceMatches.isNotEmpty) {
      final match = deviceMatches.first;
      final launched = await launchService.callPhone(match.phone);
      return {
        'status': launched ? 'call_initiated' : 'dialer_unavailable',
        'contact': match.name,
        'phoneNumber': match.phone,
      };
    }

    return {
      'status': 'contact_not_found',
      'availableContacts': [
        repository.medicalCard.emergencyContactName,
        ...repository.linkedNeighbours.map((n) => n.name),
      ],
      'message':
          'Could not find "$query". Available: Surya, ${repository.linkedNeighbours.map((n) => n.name).join(", ")}.',
    };
  }

  Future<Map<String, dynamic>> _openWhatsApp(
    String rawQuery,
    String rawBody,
  ) async {
    final query = rawQuery.trim();
    final lower = query.toLowerCase();
    var targetName = 'Surya';
    var targetPhone = repository.medicalCard.emergencyContactPhone;

    if (!lower.contains('surya') &&
        !lower.contains('meera') &&
        !lower.contains('daughter') &&
        !lower.contains('family')) {
      var matched = false;
      for (final nbr in repository.linkedNeighbours) {
        if (lower.contains(nbr.name.split(' ').first.toLowerCase())) {
          targetName = nbr.name;
          targetPhone = nbr.phone;
          matched = true;
          break;
        }
      }
      if (!matched) {
        final deviceMatches = await launchService.searchContacts(query);
        if (deviceMatches.isNotEmpty) {
          targetName = deviceMatches.first.name;
          targetPhone = deviceMatches.first.phone;
        }
      }
    }

    final message = rawBody.isNotEmpty
        ? rawBody
        : 'Hi $targetName, this is ${repository.medicalCard.seniorName}.';
    final opened = await launchService.openWhatsApp(
      phoneNumber: targetPhone,
      message: message,
    );
    return {
      'status': opened ? 'whatsapp_opened' : 'whatsapp_unavailable',
      'contact': targetName,
      'message': message,
    };
  }

  MedicineItem _findMatchingMedicine(String query) {
    final lower = query.toLowerCase();
    if (lower.isNotEmpty && lower != 'next') {
      for (final med in repository.medicines) {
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
    return repository.nextDueMedicine;
  }

  ServicePartner _findPartner(String query) {
    final lower = query.toLowerCase();
    if (lower.contains('grocer') ||
        lower.contains('tiffin') ||
        lower.contains('meal') ||
        lower.contains('food') ||
        lower.contains('kirana')) {
      return repository.partners.firstWhere(
        (p) => p.id == 'partner_groceries',
        orElse: () => repository.partners.first,
      );
    }
    if (lower.contains('auto') ||
        lower.contains('cab') ||
        lower.contains('ride')) {
      return repository.partners.firstWhere(
        (p) => p.id == 'partner_auto',
        orElse: () => repository.partners.first,
      );
    }
    if (lower.contains('pharmac') || lower.contains('medicine')) {
      return repository.partners.firstWhere(
        (p) => p.id == 'partner_pharmacy',
        orElse: () => repository.partners.first,
      );
    }
    return repository.partners.firstWhere(
      (p) => p.id == 'partner_plumber',
      orElse: () => repository.partners.first,
    );
  }

  String _format12Hour(int hour24, int minute) {
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final h12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final mm = minute.toString().padLeft(2, '0');
    return '$h12:$mm $period';
  }

  String _friendlyControlName(String id) {
    switch (id) {
      case 'sos_button':
        return 'NEED HELP NOW (SOS)';
      case 'take_medicine_button':
        return 'Take Medicine';
      case 'call_meera_button':
        return 'Call Daughter Meera';
      case 'check_in_button':
        return "I'm Doing Good Today";
      case 'extra_large_text_chip':
        return 'Extra-Large Text';
      case 'read_aloud_button':
        return 'Read Aloud';
      default:
        return 'Highlighted Button';
    }
  }
}
