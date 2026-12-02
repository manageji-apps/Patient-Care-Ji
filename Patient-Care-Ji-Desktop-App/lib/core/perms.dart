import 'app_state.dart';
import 'db.dart';

/// Role-based access control. A person can hold several roles; the admin (Super Admin, who created the organisation) holds all of them.
/// The same matrix is enforced by the spreadsheet script (google-apps-script/Code.gs): a device never receives a record its roles
/// and assignments may not read, and the sheet refuses writes the roles may not make. Hiding screens is never the only control.
const roleLabels = <String, String>{
  'org_admin': 'Organisation Admin',
  'coordinator': 'Care Coordinator',
  'caregiver': 'Nurse / Caregiver',
  'doctor': 'Doctor',
  'accountant': 'Accountant',
  'auditor': 'Viewer / Auditor',
  'family': 'Patient / Family',
};

const roleHelp = <String, String>{
  'org_admin': 'Everything: all records, users, settings and reports.',
  'coordinator': 'All data, plans, staff and reports.',
  'caregiver': 'Visits, tasks and observations.',
  'doctor': 'Reviews plans and handles escalations.',
  'accountant': 'Billing.',
  'auditor': 'Read-only: every record and the reports; cannot change anything.',
  'family': 'Sees own visits, plans and bills (matched by mobile number).',
};

/// Record types. `null` = every approved user.
const _read = <String, Set<String>?>{
  'unit': null,
  'patient': {'org_admin', 'coordinator', 'caregiver', 'doctor', 'accountant', 'auditor', 'family'},
  'plan': {'org_admin', 'coordinator', 'caregiver', 'doctor', 'accountant', 'auditor'},
  'visit': {'org_admin', 'coordinator', 'caregiver', 'doctor', 'accountant', 'auditor'},
  'med': {'org_admin', 'coordinator', 'caregiver', 'doctor', 'accountant', 'auditor'},
  'incident': {'org_admin', 'coordinator', 'caregiver', 'doctor', 'accountant', 'auditor'},
  'bill': {'org_admin', 'coordinator', 'caregiver', 'doctor', 'accountant', 'auditor'},
  'settings': null, 'audit': null,
};
const _write = <String, Set<String>?>{
  'unit': {'org_admin', 'coordinator'},
  'patient': {'org_admin', 'coordinator', 'caregiver', 'doctor'},
  'plan': {'org_admin', 'coordinator', 'doctor'},
  'visit': {'org_admin', 'coordinator', 'caregiver'},
  'med': {'org_admin', 'coordinator', 'caregiver', 'doctor'},
  'incident': {'org_admin', 'coordinator', 'caregiver', 'doctor'},
  'bill': {'org_admin', 'coordinator', 'accountant'},
  'settings': <String>{}, 'audit': null,
};

/// Types whose records belong to one branch / department (`unitId`); a person only sees the units they are assigned to.
const scopedTypes = <String>{'patient', 'plan', 'visit', 'med', 'incident', 'bill'};
/// Types a person may always read when they created the record themselves.
const ownReadTypes = <String>{};
/// For these types only the listed roles see every record; anyone else with access to the type sees only the records they created
/// or that are about them (`mobile` equals their number).
const readAllRoles = <String, Set<String>>{
  'patient': {'org_admin', 'coordinator', 'caregiver', 'doctor', 'accountant', 'auditor'}
};
/// Roles that see every unit's records of a type.
const allUnitsFor = <String, Set<String>>{
  'patient': {'coordinator'},
  'plan': {'coordinator'},
  'visit': {'coordinator'},
  'med': {'coordinator'},
  'incident': {'coordinator'},
  'bill': {'coordinator'}
};

class Perms {
  static AppState get _a => AppState.instance;

  static bool _has(Set<String>? allowed) {
    if (_a.isAdmin) return true;
    if (allowed == null) return true;
    return _a.roles.any(allowed.contains);
  }

  static bool hasRole(String r) => _a.isAdmin || _a.roles.contains(r);
  static bool hasAny(Set<String> r) => _a.isAdmin || _a.roles.any(r.contains);
  static bool get seesAllUnits => _a.isAdmin || _a.roles.contains('org_admin') || _a.roles.contains('auditor');

  static bool canRead(String type) => _has(_read[type]) || ownReadTypes.contains(type);
  static bool canWrite(String type) => _has(_write[type]);

  /// Record-level rule (mirror of visible_() in Code.gs).
  static bool canSee(Rec r) {
    final t = r.type;
    if (_a.isAdmin) return true;
    if (ownReadTypes.contains(t) && r.by == _a.mobile) return true;
    if (!_has(_read[t])) return false;
    final all = readAllRoles[t];
    if (all != null && !_a.roles.any(all.contains)) {
      if (r.by != _a.mobile && r.s('mobile') != _a.mobile) return false;
    }
    if (scopedTypes.contains(t)) return _inScope(r);
    return true;
  }

  static bool _inScope(Rec r) {
    final m = r.s('unitId');
    if (m.isEmpty || seesAllUnits) return true;
    final all = allUnitsFor[r.type];
    if (all != null && _a.roles.any(all.contains)) return true;
    return _a.scope.contains(m);
  }

  static bool get manageUsers => _a.isAdmin;
  static bool get reports => _a.isAdmin || _a.roles.any(const {'org_admin', 'coordinator', 'accountant', 'auditor'}.contains);

  static String rolesText(List<String> r) => r.isEmpty ? roleLabels['family'] ?? '' : r.map((x) => roleLabels[x] ?? x).join(', ');
}
