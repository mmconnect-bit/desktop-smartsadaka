import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../screens/contribution_screen.dart';
import '../screens/printer_settings_screen.dart';
import 'accounting.dart';
import 'admin.dart';
import 'communications.dart';
import 'dashboard.dart';
import 'finance.dart';
import 'goals_pledges.dart';
import 'members.dart';
import 'ministries_reports.dart';
import 'payroll.dart';
import 'profile.dart';
import 'receipts.dart';

/// One screen in the side menu.
class Section {
  const Section(this.id, this.label, this.icon, this.builder, {this.permission, this.visible});
  final String id;
  final String label;
  final IconData icon;
  final Widget Function(BuildContext context) builder;

  /// Website permission needed (null = everyone logged in).
  final String? permission;

  /// Extra condition (super admin, church features).
  final bool Function(Profile p)? visible;

  bool allowed(Profile p) => (permission == null || p.can(permission!)) && (visible?.call(p) ?? true);
}

class SectionGroup {
  const SectionGroup(this.label, this.sections, {this.permissions});
  final String label;
  final List<Section> sections;

  /// The group shows when the user has any of these (website sidebar rule).
  final List<String>? permissions;

  List<Section> allowed(Profile p) =>
      (permissions == null || p.canAny(permissions!)) ? sections.where((s) => s.allowed(p)).toList() : const [];
}

/// Same groups, items and permissions as the website sidebar
/// (resources/views/layouts/sidebar.blade.php), plus this PC's own screens.
final menu = <SectionGroup>[
  SectionGroup('Dashboard', permissions: ['dashboard.view'], [
    Section('dashboard', 'Dashboard', Icons.home_outlined, (_) => const DashboardSection(), permission: 'dashboard.view'),
  ]),
  SectionGroup('Members', permissions: ['members.view', 'finances.pledges'], [
    Section('members', 'Members', Icons.groups_outlined, (_) => const MembersSection(), permission: 'members.list'),
    Section('goals', 'Member goals', Icons.flag_outlined, (_) => const GoalsSection(), permission: 'members.goals'),
    Section('pledges', 'Pledges', Icons.volunteer_activism_outlined, (_) => const PledgesSection(), permission: 'finances.pledges'),
  ]),
  SectionGroup('Finances', permissions: ['finances.view'], [
    Section('stewardship', 'Stewardship', Icons.payments_outlined, (_) => const StewardshipSection(), permission: 'finances.stewardship'),
    Section('receipts', 'Receipts', Icons.receipt_long_outlined, (_) => const ReceiptsSection(), permission: 'finances.receipts'),
    Section('money-requests', 'Money requests', Icons.request_quote_outlined, (_) => const MoneyRequestsSection(),
        permission: 'finances.money_requests'),
    Section('expenditures', 'Expenditure', Icons.account_balance_wallet_outlined, (_) => const ExpendituresSection(),
        permission: 'finances.stewardship'),
    Section('expenses', 'Expenses', Icons.shopping_bag_outlined, (_) => const ExpensesSection(), permission: 'finances.stewardship'),
    Section('income', 'Other income', Icons.add_circle_outline, (_) => const IncomeSection(), permission: 'finances.income'),
    Section('currencies', 'Foreign currency', Icons.currency_exchange, (_) => const ForeignCurrencySection(),
        permission: 'finances.receipts'),
  ]),
  SectionGroup('Employees & payroll', permissions: ['payroll.view'], [
    Section('employees', 'Employees', Icons.badge_outlined, (_) => const EmployeesSection(), permission: 'payroll.employees'),
    Section('payroll', 'Payroll', Icons.receipt_outlined, (_) => const PayrollSection(), permission: 'payroll.payroll'),
    Section('payroll-generate', 'Generate payroll', Icons.calculate_outlined, (_) => const GeneratePayrollSection(),
        permission: 'payroll.generate'),
  ]),
  SectionGroup('Ministries & reports', permissions: ['ministries.view'], [
    Section('ministries', 'Ministries', Icons.church_outlined, (_) => const MinistriesSection(), permission: 'ministries.manage'),
    Section('reports', 'Reports & statements', Icons.insert_chart_outlined, (_) => const ReportsSection(), permission: 'reports.view'),
  ]),
  SectionGroup('Communications', permissions: ['communications.view'], [
    Section('announcements', 'Announcements', Icons.campaign_outlined, (_) => const AnnouncementsSection(),
        permission: 'communications.announcements'),
    Section('messages', 'Messages', Icons.sms_outlined, (_) => const MessagesSection(), permission: 'communications.messages'),
  ]),
  SectionGroup('Administration', permissions: ['admin.view'], [
    Section('settings', 'Settings', Icons.settings_outlined, (_) => const SettingsSection(), permission: 'admin.settings'),
    Section('users', 'Management', Icons.manage_accounts_outlined, (_) => const UsersSection(), permission: 'admin.management'),
    Section('purchases', 'Purchases', Icons.shopping_cart_outlined, (_) => const PurchasesSection(),
        permission: 'admin.settings', visible: (p) => p.feature('purchases_enabled')),
  ]),
  SectionGroup('Accounting', permissions: ['accounting.view'], [
    Section('accounting', 'Accounting', Icons.account_balance_outlined, (_) => const AccountingDashboardSection(),
        permission: 'accounting.view'),
    Section('chart', 'Chart of accounts', Icons.list_alt, (_) => const ChartOfAccountsSection(), permission: 'accounting.view'),
    Section('journal', 'Journal', Icons.menu_book_outlined, (_) => const JournalSection(), permission: 'accounting.view'),
    Section('accounting-reports', 'Accounting reports', Icons.table_chart_outlined, (_) => const AccountingReportsSection(),
        permission: 'accounting.view'),
  ]),
  SectionGroup('Messaging settings', permissions: ['admin.view'], [
    Section('messaging', 'Messaging settings', Icons.tune, (_) => const MessagingSettingsSection(),
        permission: 'admin.view', visible: (p) => p.isSuperAdmin),
  ]),
  SectionGroup('This computer', [
    Section('printer', 'Receipt printer', Icons.print_outlined, (_) => const PrinterSettingsScreen()),
    Section('profile', 'My profile', Icons.person_outline, (_) => const ProfileSection()),
  ]),
];
