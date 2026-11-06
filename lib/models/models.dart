import 'package:flutter/material.dart';

/// Date with the time stripped, so dates compare and key cleanly.
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseIsoDate(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

enum BillCategory {
  electricity(Icons.bolt, Color(0xFFF59E0B), 'Electricity', 'Kuryente'),
  water(Icons.water_drop, Color(0xFF0EA5E9), 'Water', 'Tubig'),
  internet(Icons.wifi, Color(0xFF6366F1), 'Internet', 'Internet'),
  mobile(Icons.smartphone, Color(0xFF8B5CF6), 'Mobile plan', 'Postpaid'),
  creditCard(Icons.credit_card, Color(0xFFEF4444), 'Credit card', 'Credit card'),
  rent(Icons.home, Color(0xFF10B981), 'Rent', 'Upa'),
  loan(Icons.account_balance, Color(0xFF64748B), 'Loan', 'Utang / loan'),
  government(Icons.shield, Color(0xFF2563EB), 'SSS / PhilHealth / Pag-IBIG', 'SSS / PhilHealth / Pag-IBIG'),
  insurance(Icons.health_and_safety, Color(0xFF14B8A6), 'Insurance', 'Insurance'),
  subscription(Icons.subscriptions, Color(0xFFEC4899), 'Subscription', 'Subscription'),
  tuition(Icons.school, Color(0xFFF97316), 'Tuition', 'Matrikula'),
  other(Icons.receipt_long, Color(0xFF78716C), 'Other', 'Iba pa');

  const BillCategory(this.icon, this.color, this.en, this.fil);
  final IconData icon;
  final Color color;
  final String en;
  final String fil;

  String label(bool filipino) => filipino ? fil : en;

  static BillCategory byName(String? s) =>
      values.firstWhere((c) => c.name == s, orElse: () => other);
}

/// A recurring (or one-off) bill. The day of [firstDue] is the due day; months
/// that are too short clamp it to their last day.
class Bill {
  const Bill({
    required this.id,
    required this.name,
    required this.category,
    required this.firstDue,
    this.amount,
    this.everyMonths = 1,
    this.autoDebit = false,
    this.remindDaysBefore = 3,
    this.accountNo,
    this.notes,
    this.archived = false,
  });

  final String id;
  final String name;
  final BillCategory category;

  /// Fixed amount, or null when it changes every cycle (Meralco, credit cards).
  final double? amount;
  final DateTime firstDue;

  /// 1 monthly, 2 every other month, 3 quarterly, 6 twice a year, 12 yearly,
  /// 0 one-time.
  final int everyMonths;
  final bool autoDebit;
  final int remindDaysBefore;
  final String? accountNo;
  final String? notes;
  final bool archived;

  bool get varies => amount == null;
  int get dueDay => firstDue.day;

  Bill copyWith({
    String? name,
    BillCategory? category,
    double? Function()? amount,
    DateTime? firstDue,
    int? everyMonths,
    bool? autoDebit,
    int? remindDaysBefore,
    String? Function()? accountNo,
    String? Function()? notes,
    bool? archived,
  }) =>
      Bill(
        id: id,
        name: name ?? this.name,
        category: category ?? this.category,
        amount: amount != null ? amount() : this.amount,
        firstDue: firstDue ?? this.firstDue,
        everyMonths: everyMonths ?? this.everyMonths,
        autoDebit: autoDebit ?? this.autoDebit,
        remindDaysBefore: remindDaysBefore ?? this.remindDaysBefore,
        accountNo: accountNo != null ? accountNo() : this.accountNo,
        notes: notes != null ? notes() : this.notes,
        archived: archived ?? this.archived,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category.name,
        'amount': amount,
        'firstDue': isoDate(firstDue),
        'everyMonths': everyMonths,
        'autoDebit': autoDebit,
        'remindDaysBefore': remindDaysBefore,
        'accountNo': accountNo,
        'notes': notes,
        'archived': archived,
      };

  factory Bill.fromJson(Map<String, dynamic> j) => Bill(
        id: j['id'] as String,
        name: j['name'] as String,
        category: BillCategory.byName(j['category'] as String?),
        amount: (j['amount'] as num?)?.toDouble(),
        firstDue: parseIsoDate(j['firstDue'] as String),
        everyMonths: (j['everyMonths'] as num?)?.toInt() ?? 1,
        autoDebit: j['autoDebit'] as bool? ?? false,
        remindDaysBefore: (j['remindDaysBefore'] as num?)?.toInt() ?? 3,
        accountNo: j['accountNo'] as String?,
        notes: j['notes'] as String?,
        archived: j['archived'] as bool? ?? false,
      );
}

/// The actual bill for one cycle: what the statement says is owed, which can
/// differ from the schedule (Meralco's due date moves a few days each month).
class Statement {
  const Statement({
    required this.id,
    required this.billId,
    required this.cycle,
    required this.amount,
    this.dueDate,
    this.kwh,
    this.periodStart,
    this.periodEnd,
    this.photoPath,
    this.scanned = false,
  });

  final String id;
  final String billId;

  /// The scheduled occurrence this statement belongs to.
  final DateTime cycle;
  final double amount;

  /// Due date printed on the bill, when it differs from [cycle].
  final DateTime? dueDate;
  final int? kwh;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final String? photoPath;
  final bool scanned;

  Map<String, dynamic> toJson() => {
        'id': id,
        'billId': billId,
        'cycle': isoDate(cycle),
        'amount': amount,
        'dueDate': dueDate == null ? null : isoDate(dueDate!),
        'kwh': kwh,
        'periodStart': periodStart == null ? null : isoDate(periodStart!),
        'periodEnd': periodEnd == null ? null : isoDate(periodEnd!),
        'photoPath': photoPath,
        'scanned': scanned,
      };

  factory Statement.fromJson(Map<String, dynamic> j) => Statement(
        id: j['id'] as String,
        billId: j['billId'] as String,
        cycle: parseIsoDate(j['cycle'] as String),
        amount: (j['amount'] as num).toDouble(),
        dueDate: j['dueDate'] == null ? null : parseIsoDate(j['dueDate'] as String),
        kwh: (j['kwh'] as num?)?.toInt(),
        periodStart: j['periodStart'] == null ? null : parseIsoDate(j['periodStart'] as String),
        periodEnd: j['periodEnd'] == null ? null : parseIsoDate(j['periodEnd'] as String),
        photoPath: j['photoPath'] as String?,
        scanned: j['scanned'] as bool? ?? false,
      );
}

/// How a bill was paid.
enum PayMethod {
  gcash(Icons.account_balance_wallet, Color(0xFF2563EB), 'GCash', 'GCash'),
  maya(Icons.account_balance_wallet_outlined, Color(0xFF10B981), 'Maya', 'Maya'),
  bank(Icons.account_balance, Color(0xFF64748B), 'Bank transfer', 'Bank transfer'),
  card(Icons.credit_card, Color(0xFFEF4444), 'Card', 'Card'),
  counter(Icons.storefront, Color(0xFFF59E0B), 'Over the counter', 'Sa counter'),
  cash(Icons.payments, Color(0xFF16A34A), 'Cash', 'Cash');

  const PayMethod(this.icon, this.color, this.en, this.fil);
  final IconData icon;
  final Color color;
  final String en;
  final String fil;

  String label(bool filipino) => filipino ? fil : en;

  static PayMethod? byName(String? s) {
    for (final m in values) {
      if (m.name == s) return m;
    }
    return null;
  }
}

/// A cycle that was paid (or skipped).
class Payment {
  const Payment({
    required this.id,
    required this.billId,
    required this.cycle,
    required this.paidOn,
    required this.amount,
    this.note,
    this.photoPath,
    this.skipped = false,
    this.auto = false,
    this.method,
  });

  final String id;
  final String billId;
  final DateTime cycle;
  final DateTime paidOn;
  final double amount;
  final String? note;
  final String? photoPath;
  final bool skipped;

  /// Recorded by the app for an auto-debit bill once its due date passed.
  final bool auto;
  final PayMethod? method;

  Map<String, dynamic> toJson() => {
        'id': id,
        'billId': billId,
        'cycle': isoDate(cycle),
        'paidOn': isoDate(paidOn),
        'amount': amount,
        'note': note,
        'photoPath': photoPath,
        'skipped': skipped,
        'auto': auto,
        'method': method?.name,
      };

  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
        id: j['id'] as String,
        billId: j['billId'] as String,
        cycle: parseIsoDate(j['cycle'] as String),
        paidOn: parseIsoDate(j['paidOn'] as String),
        amount: (j['amount'] as num).toDouble(),
        note: j['note'] as String?,
        photoPath: j['photoPath'] as String?,
        skipped: j['skipped'] as bool? ?? false,
        auto: j['auto'] as bool? ?? false,
        method: PayMethod.byName(j['method'] as String?),
      );
}

enum RenewalKind {
  passport(Icons.flight, 'Passport', 'Pasaporte', 120),
  driversLicense(Icons.badge, "Driver's license", 'Lisensya', 10 * 12),
  carRegistration(Icons.directions_car, 'Car registration (LTO)', 'Rehistro ng sasakyan (LTO)', 12),
  motorcycleRegistration(Icons.two_wheeler, 'Motorcycle registration (LTO)', 'Rehistro ng motor (LTO)', 12),
  prcLicense(Icons.workspace_premium, 'PRC license', 'PRC license', 36),
  nbiClearance(Icons.verified_user, 'NBI clearance', 'NBI clearance', 12),
  insurance(Icons.health_and_safety, 'Insurance policy', 'Insurance', 12),
  businessPermit(Icons.storefront, "Business / mayor's permit", 'Business permit', 12),
  postalId(Icons.mail, 'Postal ID', 'Postal ID', 36),
  other(Icons.event_repeat, 'Other', 'Iba pa', 12);

  const RenewalKind(this.icon, this.en, this.fil, this.validMonths);
  final IconData icon;
  final String en;
  final String fil;

  /// Typical validity after renewing, used to suggest the next expiry.
  final int validMonths;

  bool get usesPlate => this == carRegistration || this == motorcycleRegistration;

  String label(bool filipino) => filipino ? fil : en;

  static RenewalKind byName(String? s) =>
      values.firstWhere((k) => k.name == s, orElse: () => other);
}

class Renewal {
  const Renewal({
    required this.id,
    required this.kind,
    required this.name,
    required this.expiresOn,
    this.remindDaysBefore = 60,
    this.plate,
    this.notes,
  });

  final String id;
  final RenewalKind kind;
  final String name;
  final DateTime expiresOn;
  final int remindDaysBefore;
  final String? plate;
  final String? notes;

  Renewal copyWith({
    RenewalKind? kind,
    String? name,
    DateTime? expiresOn,
    int? remindDaysBefore,
    String? Function()? plate,
    String? Function()? notes,
  }) =>
      Renewal(
        id: id,
        kind: kind ?? this.kind,
        name: name ?? this.name,
        expiresOn: expiresOn ?? this.expiresOn,
        remindDaysBefore: remindDaysBefore ?? this.remindDaysBefore,
        plate: plate != null ? plate() : this.plate,
        notes: notes != null ? notes() : this.notes,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'name': name,
        'expiresOn': isoDate(expiresOn),
        'remindDaysBefore': remindDaysBefore,
        'plate': plate,
        'notes': notes,
      };

  factory Renewal.fromJson(Map<String, dynamic> j) => Renewal(
        id: j['id'] as String,
        kind: RenewalKind.byName(j['kind'] as String?),
        name: j['name'] as String,
        expiresOn: parseIsoDate(j['expiresOn'] as String),
        remindDaysBefore: (j['remindDaysBefore'] as num?)?.toInt() ?? 60,
        plate: j['plate'] as String?,
        notes: j['notes'] as String?,
      );
}

class AppData {
  const AppData({
    this.bills = const [],
    this.statements = const [],
    this.payments = const [],
    this.renewals = const [],
    this.sample = false,
  });

  final List<Bill> bills;
  final List<Statement> statements;
  final List<Payment> payments;
  final List<Renewal> renewals;

  /// The pretend household from "Try with sample data": nothing worth backing up.
  final bool sample;

  bool get isEmpty => bills.isEmpty && renewals.isEmpty;

  Bill? bill(String id) {
    for (final b in bills) {
      if (b.id == id) return b;
    }
    return null;
  }

  Renewal? renewal(String id) {
    for (final r in renewals) {
      if (r.id == id) return r;
    }
    return null;
  }

  AppData copyWith({
    List<Bill>? bills,
    List<Statement>? statements,
    List<Payment>? payments,
    List<Renewal>? renewals,
  }) =>
      AppData(
        bills: bills ?? this.bills,
        statements: statements ?? this.statements,
        payments: payments ?? this.payments,
        renewals: renewals ?? this.renewals,
        sample: sample,
      );

  Map<String, dynamic> toJson() => {
        'app': 'bayarin',
        'version': 1,
        'bills': bills.map((b) => b.toJson()).toList(),
        'statements': statements.map((s) => s.toJson()).toList(),
        'payments': payments.map((p) => p.toJson()).toList(),
        'renewals': renewals.map((r) => r.toJson()).toList(),
        if (sample) 'sample': true,
      };

  factory AppData.fromJson(Map<String, dynamic> j) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) f) =>
        ((j[key] as List?) ?? const []).map((e) => f(Map<String, dynamic>.from(e as Map))).toList();
    return AppData(
      bills: list('bills', Bill.fromJson),
      statements: list('statements', Statement.fromJson),
      payments: list('payments', Payment.fromJson),
      renewals: list('renewals', Renewal.fromJson),
      sample: j['sample'] as bool? ?? false,
    );
  }
}
