import 'package:flutter/foundation.dart';
import '../core/app_limits.dart';
import 'application_draft.dart';
import 'flagged_document.dart';
import 'permit_status.dart';

class SubmittedApplication {
  const SubmittedApplication({
    required this.draft,
    required this.referenceNo,
    required this.submittedAt,
    this.isRenewal = false,
  });

  final ApplicationDraft draft;
  final String referenceNo;
  final DateTime submittedAt;
  final bool isRenewal;
}

class AppealRecord {
  const AppealRecord({
    required this.ticketNo,
    required this.applicationRef,
    required this.submittedAt,
    required this.files,
    required this.statementLength,
  });

  final String ticketNo;
  final String applicationRef;
  final DateTime submittedAt;
  final List<String> files;
  final int statementLength;
}

class StickerReplacementRequest {
  const StickerReplacementRequest({
    required this.reason,
    required this.details,
    required this.requestedAt,
  });

  final String reason;
  final String details;
  final DateTime requestedAt;
}

/// A vehicle registered by the user, with the status of its permit.
class VehicleRecord {
  VehicleRecord({
    required this.id,
    required this.draft,
    required this.referenceNo,
    required this.registeredAt,
    this.status = PermitStatus.pending,
    this.pendingVerification = false,
    this.remoteId,
    this.applicationId,
    this.permitId,
    this.permitNo,
    this.zoneLabel,
    this.validFrom,
    this.validUntil,
    this.stickerStatus,
    this.flagged = const [],
    this.officerNote,
    this.declinedAt,
    this.appealUsed = false,
    this.appeal,
    this.appealStarted = false,
    this.replacement,
  });

  final int id;
  final ApplicationDraft draft;
  String referenceNo;
  final DateTime registeredAt;
  PermitStatus status;

  /// True after a plate change, until the Security Office verifies it again.
  bool pendingVerification;

  // Filled when the data comes from the server.
  final String? remoteId;
  final String? applicationId;
  final String? permitId;
  final String? permitNo;
  final String? zoneLabel;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final String? stickerStatus;
  final List<FlaggedDocument> flagged;
  final String? officerNote;

  /// When the latest application was declined (for the 7-day appeal window).
  final DateTime? declinedAt;

  /// True when the latest application already has an appeal.
  final bool appealUsed;

  /// The appeal of the latest application, if any.
  final AppealRecord? appeal;

  /// True once the Security Office started reviewing that appeal.
  final bool appealStarted;

  /// The open sticker replacement request of this vehicle's permit.
  final StickerReplacementRequest? replacement;

  /// A declined application that can no longer be appealed.
  bool get declinedFinal {
    if (status != PermitStatus.declined) return false;
    if (appealUsed) return true;
    final d = declinedAt;
    return d != null && DateTime.now().isAfter(d.add(const Duration(days: 7)));
  }

  VehicleType get type => draft.vehicleType ?? VehicleType.fourWheel;
  String get plate => draft.plateDisplay;
  String get makeModel => draft.makeModel.trim();
  String get title => makeModel.isEmpty ? plate : makeModel;
}

/// The data shown in the app. In prototype mode it lives in memory; when the
/// app is connected to Supabase, DataService fills it from the database.
class ApplicationStore extends ChangeNotifier {
  ApplicationStore._();

  static final ApplicationStore instance = ApplicationStore._();

  ApplicationDraft? draft;
  final List<SubmittedApplication> submittedList = [];
  PermitStatus status = PermitStatus.none;
  AppealRecord? lastAppeal;

  /// True once the Security Office clicked "Start review" on the appeal.
  bool appealReviewStarted = false;
  StickerReplacementRequest? replacement;
  int _appealCount = 0;

  final List<VehicleRecord> _vehicles = [];
  VehicleRecord? _sampleVehicle;
  int _nextVehicleId = 1;

  /// TESTING ONLY: pretend this many vehicle slots are used.
  int? debugSlots;

  // ---------- the vehicle the screens are about ----------

  /// The vehicle the user picked (server id, or local id in prototype mode).
  String? _focusKey;

  String _keyOf(VehicleRecord v) => v.remoteId ?? 'local-${v.id}';

  /// How urgently a vehicle needs the user's attention (lower comes first).
  int _urgency(VehicleRecord v) {
    if (v.declinedFinal) return 9;
    return switch (v.status) {
      PermitStatus.stickerReady => 0,
      PermitStatus.declined => 1,
      PermitStatus.expiringSoon => 2,
      PermitStatus.expired => 3,
      PermitStatus.approved => 4,
      PermitStatus.appealReview => 5,
      PermitStatus.underReview => 6,
      PermitStatus.pending => 7,
      PermitStatus.active => 8,
      _ => 10,
    };
  }

  /// The vehicle that Home, Permit Details, Sticker Pickup, Renewal, Appeal
  /// and Replacement are about. It is the one the user picked; otherwise the
  /// one that needs attention first.
  VehicleRecord? get focus {
    final list = vehicles;
    if (list.isEmpty) return null;
    final key = _focusKey;
    if (key != null) {
      for (final v in list) {
        if (_keyOf(v) == key) return v;
      }
    }
    var best = list.first;
    for (final v in list) {
      if (_urgency(v) < _urgency(best)) best = v;
    }
    return best;
  }

  bool isFocus(int id) => focus?.id == id;

  /// Makes this vehicle the one the screens are about.
  void focusVehicle(int id) {
    final v = vehicleById(id);
    if (v == null) return;
    _focusKey = _keyOf(v);
    _syncFocus();
    notifyListeners();
  }

  /// Picks the vehicle of an application by its reference number.
  void focusReference(String referenceNo) {
    for (final v in vehicles) {
      if (v.referenceNo == referenceNo) {
        focusVehicle(v.id);
        return;
      }
    }
  }

  /// Picks the vehicle named in a text (reference no., permit no. or plate),
  /// for example a notification. Nothing changes when none is named.
  void focusFromText(String text) {
    final t = text.toUpperCase().replaceAll(' ', '');
    for (final v in vehicles) {
      final keys = <String>[
        v.referenceNo,
        if (v.permitNo != null) v.permitNo!,
        v.plate,
      ];
      for (final k in keys) {
        final key = k.toUpperCase().replaceAll(' ', '');
        if (key.length >= 4 && key != '-' && t.contains(key)) {
          focusVehicle(v.id);
          return;
        }
      }
    }
  }

  /// Copies the picked vehicle's status, appeal and replacement to the fields
  /// the screens read.
  void _syncFocus() {
    final v = focus;
    if (v == null) {
      status = draft != null ? PermitStatus.draft : PermitStatus.none;
      return;
    }
    status = v.status;
    if (v.remoteId == null) return; // prototype mode keeps its own values
    final a = v.appeal;
    if (a == null) {
      lastAppeal = null;
    } else if (lastAppeal == null || lastAppeal!.ticketNo != a.ticketNo) {
      lastAppeal = a;
    }
    appealReviewStarted = v.appealStarted;
    final rq = v.replacement;
    if (rq == null) {
      replacement = null;
    } else {
      final old = replacement;
      if (old == null || old.reason != rq.reason || old.requestedAt != rq.requestedAt) {
        replacement = rq;
      }
    }
  }

  SubmittedApplication? get submitted =>
      submittedList.isEmpty ? null : submittedList.last;

  bool _hasVehicleStatus(PermitStatus s) =>
      s != PermitStatus.none && s != PermitStatus.draft;

  /// The user's vehicles. While testing with the status chips on Home and no
  /// real vehicle exists yet, one sample vehicle is shown.
  List<VehicleRecord> get vehicles {
    if (_vehicles.isNotEmpty) return List<VehicleRecord>.unmodifiable(_vehicles);
    if (_hasVehicleStatus(status)) {
      final sample = _sampleVehicle ?? _makeSample(status);
      _sampleVehicle = sample;
      sample.status = status;
      return [sample];
    }
    return const <VehicleRecord>[];
  }

  VehicleRecord? vehicleById(int id) {
    for (final v in vehicles) {
      if (v.id == id) return v;
    }
    return null;
  }

  bool isPrimary(int id) {
    final list = vehicles;
    return list.isNotEmpty && list.first.id == id;
  }

  int get slotsUsed => debugSlots ?? vehicles.length;

  bool get limitReached => slotsUsed >= kMaxVehicles;

  VehicleRecord _makeSample(PermitStatus s) {
    final d = ApplicationDraft()
      ..vehicleType = VehicleType.fourWheel
      ..plate = 'ABC 1234'
      ..makeModel = 'Toyota Vios 1.3 XLE'
      ..color = 'Pearl White'
      ..modelYear = '2023'
      ..license = const PickedDoc(name: 'drivers_license.jpg', sizeBytes: 1800000)
      ..orcr = const PickedDoc(name: 'lto_or_cr.pdf', sizeBytes: 2400000)
      ..ucuId = const PickedDoc(name: 'ucu_id.png', sizeBytes: 3100000);
    return VehicleRecord(
      id: 0,
      draft: d,
      referenceNo: 'UCU-APP-2026-0142',
      registeredAt: DateTime(2026, 10, 1),
      status: s,
    );
  }

  // ---------- server data ----------

  /// Replaces everything with the data loaded from the database.
  void loadSnapshot({
    required List<VehicleRecord> vehicles,
    required List<SubmittedApplication> submitted,
    ApplicationDraft? draft,
  }) {
    _vehicles
      ..clear()
      ..addAll(vehicles);
    _sampleVehicle = null;
    submittedList
      ..clear()
      ..addAll(submitted);
    this.draft = draft;
    status = PermitStatus.none; // so no sample vehicle is made below
    _syncFocus();
    notifyListeners();
  }

  /// Forgets everything (used when logging out).
  void clear() {
    draft = null;
    submittedList.clear();
    _vehicles.clear();
    _sampleVehicle = null;
    status = PermitStatus.none;
    lastAppeal = null;
    appealReviewStarted = false;
    replacement = null;
    debugSlots = null;
    _focusKey = null;
    notifyListeners();
  }

  // ---------- prototype mode ----------

  void setStatus(PermitStatus s) {
    status = s;
    final v = _vehicles.isEmpty ? null : focus;
    if (v != null && _hasVehicleStatus(s)) {
      v.status = s;
    }
    notifyListeners();
  }

  void saveDraft(ApplicationDraft d) {
    draft = d;
    status = PermitStatus.draft;
    notifyListeners();
  }

  void discardDraft() {
    draft = null;
    if (status == PermitStatus.draft) status = PermitStatus.none;
    notifyListeners();
  }

  SubmittedApplication _add(ApplicationDraft d, {required bool renewal}) {
    final now = DateTime.now();
    final number = 142 + submittedList.length;
    final sub = SubmittedApplication(
      draft: d,
      referenceNo: 'UCU-APP-${now.year}-${number.toString().padLeft(4, '0')}',
      submittedAt: now,
      isRenewal: renewal,
    );
    submittedList.add(sub);
    return sub;
  }

  void _promoteSample() {
    if (_vehicles.isEmpty) {
      final list = vehicles;
      if (list.isNotEmpty) _vehicles.add(list.first);
    }
    _sampleVehicle = null;
  }

  SubmittedApplication submit(ApplicationDraft d) {
    _promoteSample();
    final sub = _add(d, renewal: false);
    _vehicles.add(
      VehicleRecord(
        id: _nextVehicleId++,
        draft: d.clone(),
        referenceNo: sub.referenceNo,
        registeredAt: sub.submittedAt,
      ),
    );
    draft = null;
    _focusKey = _keyOf(_vehicles.last);
    _syncFocus();
    notifyListeners();
    return sub;
  }

  SubmittedApplication submitRenewal(ApplicationDraft d) {
    final sub = _add(d, renewal: true);
    replacement = null;
    final primary = focus;
    if (primary != null) {
      primary.referenceNo = sub.referenceNo;
      primary.draft.orcr = d.orcr;
      primary.draft.license = d.license;
      if (d.ucuId != null) primary.draft.ucuId = d.ucuId;
      primary.pendingVerification = false;
    }
    setStatus(PermitStatus.pending);
    return sub;
  }

  AppealRecord submitAppeal({
    required String applicationRef,
    required List<String> files,
    required int statementLength,
  }) {
    final now = DateTime.now();
    final number = 142 + _appealCount;
    _appealCount++;
    final record = AppealRecord(
      ticketNo: 'APL-${now.year}-${number.toString().padLeft(4, '0')}',
      applicationRef: applicationRef,
      submittedAt: now,
      files: files,
      statementLength: statementLength,
    );
    lastAppeal = record;
    setStatus(PermitStatus.appealReview);
    return record;
  }

  void requestReplacement({required String reason, required String details}) {
    replacement = StickerReplacementRequest(
      reason: reason,
      details: details,
      requestedAt: DateTime.now(),
    );
    notifyListeners();
  }

  void updateVehicle(
    int id, {
    required String plate,
    required String makeModel,
    required String color,
    required String modelYear,
    required bool needsVerification,
    PickedDoc? newOrcr,
  }) {
    final v = vehicleById(id);
    if (v == null) return;
    v.draft
      ..plate = plate
      ..makeModel = makeModel
      ..color = color
      ..modelYear = modelYear;
    if (newOrcr != null) v.draft.orcr = newOrcr;
    if (needsVerification) v.pendingVerification = true;
    notifyListeners();
  }

  void markVerified(int id) {
    final v = vehicleById(id);
    if (v == null) return;
    v.pendingVerification = false;
    notifyListeners();
  }

  void removeVehicle(int id) {
    if (_vehicles.isNotEmpty) {
      final removed = vehicleById(id);
      if (removed != null && _keyOf(removed) == _focusKey) _focusKey = null;
      _vehicles.removeWhere((v) => v.id == id);
      if (_vehicles.isEmpty) {
        status = PermitStatus.none;
      } else {
        _syncFocus();
      }
    } else if (_sampleVehicle != null && _sampleVehicle!.id == id) {
      _sampleVehicle = null;
      status = PermitStatus.none;
    }
    replacement = null;
    notifyListeners();
  }
}