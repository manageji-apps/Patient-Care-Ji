import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tPatient = 'patient';
const tPlan = 'plan';
const tVisit = 'visit';
const tMed = 'med';
const tIncident = 'incident';
const tBill = 'bill';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tPatient, tPlan, tVisit, tMed, tIncident, tBill, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tPatient};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const patientConsent = ['Pending', 'Given'];
const planStatus = ['Draft', 'Active', 'Completed', 'Stopped'];
const visitStatus = ['Scheduled', 'Done', 'Missed'];
const medAdherence = ['Good', 'Partial', 'Poor'];
const incidentKind = ['Fall', 'Symptom change', 'Medication error', 'Other'];
const incidentSeverity = ['Low', 'Medium', 'Critical'];
const incidentStatus = ['Open', 'Escalated', 'Closed'];
const billMode = ['Cash', 'UPI', 'Card', 'Bank transfer', 'Insurance', 'Other'];
const billStatus = ['Unpaid', 'Part paid', 'Paid'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specPatient = Spec(
  type: tPatient, title: 'Patient', plural: 'Patients', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('age', 'Age', FT.number),
    Fld('condition', 'Condition', FT.text),
    Fld('address', 'Address', FT.text),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('consent', 'Consent', FT.choice, opts: patientConsent, def: 'Pending'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('age'), r.s('condition'), r.s('address')]),
  numberPrefix: 'PCP',
  beforeSave: patientBefore,
  children: [ChildDef(tPlan, 'patientId', 'Care plans'), ChildDef(tVisit, 'patientId', 'Visits')],
);

final specPlan = Spec(
  type: tPlan, title: 'Care plan', plural: 'Care plans', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('patientId', 'Patient', FT.ref, ref: tPatient, req: true),
    Fld('goals', 'Goals', FT.text, req: true),
    Fld('tasks', 'Tasks', FT.multiline),
    Fld('frequency', 'Frequency', FT.text),
    Fld('responsible', 'Responsible', FT.text),
    Fld('reviewDate', 'Review date', FT.date),
    Fld('status', 'Status', FT.choice, opts: planStatus, def: 'Draft'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('patientName'), r.s('goals')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('frequency'), r.s('responsible'), fmtDate(r.s('reviewDate'))]),
  statusKey: 'status',
  dateKey: 'reviewDate',
  descending: true,
  alert: (r) => planAlert(r),
);

final specVisit = Spec(
  type: tVisit, title: 'Visit', plural: 'Visits and tasks', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('patientId', 'Patient', FT.ref, ref: tPatient, req: true),
    Fld('visitDate', 'Visit date', FT.date, req: true),
    Fld('visitTime', 'Visit time', FT.time),
    Fld('caregiver', 'Caregiver', FT.text),
    Fld('tasksDone', 'Tasks done', FT.text),
    Fld('vitals', 'Vitals', FT.text),
    Fld('observations', 'Observations', FT.text),
    Fld('status', 'Status', FT.choice, opts: visitStatus, def: 'Scheduled'),
    Fld('charge', 'Charge', FT.money),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('patientName'), fmtDate(r.s('visitDate'))]),
  subtitleOf: (r) => _joinNonEmpty([r.s('caregiver'), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'VIS',
  dateKey: 'visitDate',
  descending: true,
  alert: (r) => visitAlert(r),
  actions: [
      RecAction('Done', Icons.task_alt, (r) => r.s('status') == 'Scheduled', (r) => {'status': 'Done'}, roles: {'org_admin', 'coordinator', 'caregiver'}, ),
      RecAction('Missed', Icons.report_gmailerrorred, (r) => r.s('status') == 'Scheduled', (r) => {'status': 'Missed'}, roles: {'org_admin', 'coordinator'}, ),
    ],
);

final specMed = Spec(
  type: tMed, title: 'Medication', plural: 'Medication and treatment', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('patientId', 'Patient', FT.ref, ref: tPatient, req: true),
    Fld('drug', 'Drug', FT.text, req: true),
    Fld('schedule', 'Schedule', FT.text),
    Fld('startDate', 'Start date', FT.date),
    Fld('adherence', 'Adherence', FT.choice, opts: medAdherence, def: 'Good'),
    Fld('sideEffects', 'Side effects', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('patientName'), r.s('drug')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('schedule'), fmtDate(r.s('startDate')), r.s('adherence')]),
  dateKey: 'startDate',
  descending: true,
);

final specIncident = Spec(
  type: tIncident, title: 'Incident', plural: 'Alerts and incidents', icon: Icons.assignment_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('patientId', 'Patient', FT.ref, ref: tPatient, req: true),
    Fld('incidentDate', 'Incident date', FT.date, req: true),
    Fld('kind', 'Kind', FT.choice, opts: incidentKind, def: 'Symptom change'),
    Fld('severity', 'Severity', FT.choice, opts: incidentSeverity, def: 'Low'),
    Fld('action', 'Action', FT.text),
    Fld('escalatedTo', 'Escalated to', FT.text),
    Fld('status', 'Status', FT.choice, opts: incidentStatus, def: 'Open'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('patientName'), r.s('kind')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('incidentDate')), r.s('severity'), r.s('action')]),
  statusKey: 'status',
  numberPrefix: 'INC',
  dateKey: 'incidentDate',
  descending: true,
  alert: (r) => incidentAlert(r),
  actions: [
      RecAction('Escalate', Icons.priority_high_rounded, (r) => r.s('status') == 'Open', (r) => {'status': 'Escalated'}, roles: {'org_admin', 'coordinator', 'caregiver'}, ),
      RecAction('Close', Icons.task_alt, (r) => r.s('status') == 'Open' || r.s('status') == 'Escalated', (r) => {'status': 'Closed'}, roles: {'org_admin', 'coordinator', 'doctor'}, ),
    ],
);

final specBill = Spec(
  type: tBill, title: 'Bill', plural: 'Billing', icon: Icons.payments_rounded, color: const Color(0xFF0EA5C6),
  fields: [
    Fld('patientId', 'Patient', FT.ref, ref: tPatient, req: true),
    Fld('billDate', 'Bill date', FT.date, req: true),
    Fld('description', 'Description', FT.text),
    Fld('amount', 'Amount', FT.money),
    Fld('extra', 'Extra', FT.money),
    Fld('discount', 'Discount', FT.money),
    Fld('total', 'Total', FT.money),
    Fld('paid', 'Paid', FT.money),
    Fld('balance', 'Balance', FT.money),
    Fld('mode', 'Mode', FT.choice, opts: billMode, def: 'Cash'),
    Fld('status', 'Status', FT.choice, opts: billStatus, def: 'Unpaid'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('patientName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('billDate')), r.s('description'), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount')))]),
  statusKey: 'status',
  numberPrefix: 'PCB',
  dateKey: 'billDate',
  descending: true,
  alert: (r) => billAlert(r),
  beforeSave: billBefore,
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tPatient: specPatient,
  tPlan: specPlan,
  tVisit: specVisit,
  tMed: specMed,
  tIncident: specIncident,
  tBill: specBill,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


Future<Map<String, dynamic>?> patientBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['mobile'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tPatient)).any((x) => x.s('mobile').toLowerCase() == '${d['mobile'] ?? ''}'.toLowerCase())) {
      _say('This mobile already exists.');
      return null;
    }
  }
  return d;
}

int planAlert(Rec r) {
  if ({'Completed', 'Stopped'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('reviewDate'), 7);
}

int visitAlert(Rec r) {
  if ({'Done'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('visitDate'), 0);
}

int incidentAlert(Rec r) => (r.s('status') != 'Closed' && r.s('severity') == 'Critical') ? 3 : ((r.s('status') != 'Closed') ? 2 : 1);

int billAlert(Rec r) {
  if ({'Paid'}.contains(r.s('status'))) return 1;
  if (num_(r, 'balance') <= 0.5) return 1;
  return dateAlert(r.s('billDate'), 0);
}

Map<String, dynamic> _calcBill(Map<String, dynamic> d) {
  d['total'] = double.parse((_nv(d['amount'])+_nv(d['extra'])-_nv(d['discount'])).toStringAsFixed(2));
  d['balance'] = double.parse((_nv(d['total'])-_nv(d['paid'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> billBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['discount']) > _nv(d['amount']) + _nv(d['extra'])) {
    _say('Discount cannot be more than the bill.');
    return null;
  }
  if (_nv(d['paid']) > _nv(d['total']) + 0.5) {
    _say('Paid is more than the bill total.');
    return null;
  }
  _calcBill(d);
  d['status'] = _nv(d['balance']) <= 0.5 ? 'Paid' : (_nv(d['paid']) > 0 ? 'Part paid' : 'Unpaid');
  return d;
}