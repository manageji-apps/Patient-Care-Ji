import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Patients', 'Care plans', 'Care plans by status', 'Overdue care plans', 'Visits and tasks', 'Visits and tasks by status', 'Overdue visits and tasks', 'Medication and treatment', 'Alerts and incidents', 'Alerts and incidents by status', 'Overdue alerts and incidents', 'Billing', 'Billing by status', 'Billing by mode', 'Overdue billing'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Patients':
      final rows = [for (final x in await Store.sorted(tPatient)) if (true) [x.s('no'), x.s('name'), x.s('age'), x.s('condition'), x.s('address'), x.s('mobile'), x.s('consent')]];
      return ReportTable(name, ['No', 'Name', 'Age', 'Condition', 'Address', 'Mobile', 'Consent'], rows, notes: []);
    case 'Care plans':
      final rows = [for (final x in await Store.sorted(tPlan)) if (r.has(x.s('reviewDate'))) [x.s('patientName'), x.s('goals'), x.s('frequency'), x.s('responsible'), d(x, 'reviewDate'), x.s('status')]];
      return ReportTable(name, ['Patient', 'Goals', 'Frequency', 'Responsible', 'Review date', 'Status'], rows, notes: []);
    case 'Care plans by status':
      final rs = [for (final x in await Store.list(tPlan)) if (r.has(x.s('reviewDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue care plans':
      final rows = [for (final x in await Store.sorted(tPlan)) if (r.has(x.s('reviewDate')) && (planAlert(x) == 3)) [x.s('patientName'), x.s('goals'), x.s('frequency'), x.s('responsible'), d(x, 'reviewDate'), x.s('status')]];
      return ReportTable(name, ['Patient', 'Goals', 'Frequency', 'Responsible', 'Review date', 'Status'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Visits and tasks':
      final rows = [for (final x in await Store.sorted(tVisit)) if (r.has(x.s('visitDate'))) [x.s('no'), x.s('patientName'), d(x, 'visitDate'), x.s('visitTime'), x.s('caregiver'), x.s('tasksDone'), x.s('vitals')]];
      return ReportTable(name, ['No', 'Patient', 'Visit date', 'Visit time', 'Caregiver', 'Tasks done', 'Vitals'], rows, notes: []);
    case 'Visits and tasks by status':
      final rs = [for (final x in await Store.list(tVisit)) if (r.has(x.s('visitDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue visits and tasks':
      final rows = [for (final x in await Store.sorted(tVisit)) if (r.has(x.s('visitDate')) && (visitAlert(x) == 3)) [x.s('no'), x.s('patientName'), d(x, 'visitDate'), x.s('visitTime'), x.s('caregiver'), x.s('tasksDone'), x.s('vitals')]];
      return ReportTable(name, ['No', 'Patient', 'Visit date', 'Visit time', 'Caregiver', 'Tasks done', 'Vitals'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Medication and treatment':
      final rows = [for (final x in await Store.sorted(tMed)) if (r.has(x.s('startDate'))) [x.s('patientName'), x.s('drug'), x.s('schedule'), d(x, 'startDate'), x.s('adherence'), x.s('sideEffects')]];
      return ReportTable(name, ['Patient', 'Drug', 'Schedule', 'Start date', 'Adherence', 'Side effects'], rows, notes: []);
    case 'Alerts and incidents':
      final rows = [for (final x in await Store.sorted(tIncident)) if (r.has(x.s('incidentDate'))) [x.s('no'), x.s('patientName'), d(x, 'incidentDate'), x.s('kind'), x.s('severity'), x.s('action'), x.s('escalatedTo')]];
      return ReportTable(name, ['No', 'Patient', 'Incident date', 'Kind', 'Severity', 'Action', 'Escalated to'], rows, notes: []);
    case 'Alerts and incidents by status':
      final rs = [for (final x in await Store.list(tIncident)) if (r.has(x.s('incidentDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue alerts and incidents':
      final rows = [for (final x in await Store.sorted(tIncident)) if (r.has(x.s('incidentDate')) && (incidentAlert(x) == 3)) [x.s('no'), x.s('patientName'), d(x, 'incidentDate'), x.s('kind'), x.s('severity'), x.s('action'), x.s('escalatedTo')]];
      return ReportTable(name, ['No', 'Patient', 'Incident date', 'Kind', 'Severity', 'Action', 'Escalated to'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Billing':
      final rows = [for (final x in await Store.sorted(tBill)) if (r.has(x.s('billDate'))) [x.s('no'), x.s('patientName'), d(x, 'billDate'), x.s('description'), x.s('amount'), x.s('extra'), x.s('discount')]];
      return ReportTable(name, ['No', 'Patient', 'Bill date', 'Description', 'Amount', 'Extra', 'Discount'], rows, notes: []);
    case 'Billing by status':
      final rs = [for (final x in await Store.list(tBill)) if (r.has(x.s('billDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Billing by mode':
      final rs = [for (final x in await Store.list(tBill)) if (r.has(x.s('billDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('mode').isEmpty ? '(none)' : x.s('mode'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('total')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Mode', 'Count', 'Total'], rows, notes: [r.label]);
    case 'Overdue billing':
      final rows = [for (final x in await Store.sorted(tBill)) if (r.has(x.s('billDate')) && (billAlert(x) == 3)) [x.s('no'), x.s('patientName'), d(x, 'billDate'), x.s('description'), x.s('amount'), x.s('extra'), x.s('discount')]];
      return ReportTable(name, ['No', 'Patient', 'Bill date', 'Description', 'Amount', 'Extra', 'Discount'], rows, notes: ['Records whose date has passed and which are not finished.']);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}
