import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Patients', const Color(0xFF2F6AE0), () => Perms.canRead(tPatient), () => EntityListScreen(spec: specPatient)),
      Module(Icons.receipt_long_rounded, 'Care plans', const Color(0xFF2EA66B), () => Perms.canRead(tPlan), () => EntityListScreen(spec: specPlan)),
      Module(Icons.inventory_2_rounded, 'Visits and tasks', const Color(0xFFF08A24), () => Perms.canRead(tVisit), () => EntityListScreen(spec: specVisit, prefill: {'visitDate': dateStr(today())})),
      Module(Icons.event_note_rounded, 'Medication and treatment', const Color(0xFF8B6CF0), () => Perms.canRead(tMed), () => EntityListScreen(spec: specMed)),
      Module(Icons.assignment_rounded, 'Alerts and incidents', const Color(0xFFE5484D), () => Perms.canRead(tIncident), () => EntityListScreen(spec: specIncident, prefill: {'incidentDate': dateStr(today())})),
      Module(Icons.payments_rounded, 'Billing', const Color(0xFF0EA5C6), () => Perms.canRead(tBill), () => EntityListScreen(spec: specBill, prefill: {'billDate': dateStr(today())})),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tPatient)) (Icons.people_alt_rounded, 'Add patient', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specPatient)),
      if (Perms.canWrite(tPlan)) (Icons.receipt_long_rounded, 'Add care plan', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specPlan)),
      if (Perms.canWrite(tVisit)) (Icons.inventory_2_rounded, 'Add visit', const Color(0xFFF08A24), () => EntityEditScreen(spec: specVisit, prefill: {'visitDate': dateStr(today())})),
      if (Perms.canWrite(tMed)) (Icons.event_note_rounded, 'Add medication', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specMed)),
      if (Perms.canWrite(tIncident)) (Icons.assignment_rounded, 'Add incident', const Color(0xFFE5484D), () => EntityEditScreen(spec: specIncident, prefill: {'incidentDate': dateStr(today())})),
      if (Perms.canWrite(tBill)) (Icons.payments_rounded, 'Add bill', const Color(0xFF0EA5C6), () => EntityEditScreen(spec: specBill, prefill: {'billDate': dateStr(today())})),

    ];
