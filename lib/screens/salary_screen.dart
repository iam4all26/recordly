import 'package:flutter/material.dart';
import 'settings_payroll_screen.dart';
import 'staff_pay_screens.dart';

/// Salary levels and each staff member's salary, side by side on one screen.
class SalaryScreen extends StatelessWidget {
  const SalaryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Salaries'),
          bottom: const TabBar(tabs: [Tab(text: 'Salary levels'), Tab(text: 'Staff salaries')]),
        ),
        body: const TabBarView(children: [
          SettingsPayrollScreen(mode: PayrollRulesMode.levels, embedded: true),
          StaffSalariesScreen(embedded: true),
        ]),
      ),
    );
  }
}
