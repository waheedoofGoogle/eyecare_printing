import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'exam_form_screen.dart';
import 'history_screen.dart';

/// الهيكل الرئيسي: تبويبان (إدخال فحص / السجل والنسخ الاحتياطي).
/// NavigationRail جانبي على الشاشات العريضة، وNavigationBar سفلي على الضيقة.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _destinations = [
    NavigationRailDestination(
      icon: Icon(Icons.document_scanner_outlined),
      selectedIcon: Icon(Icons.edit_document),
      label: Text('إدخال فحص'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.history_rounded),
      selectedIcon: Icon(Icons.history),
      label: Text('السجل'),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: LayoutBuilder(
        builder: (context, cons) {
          final wide = cons.maxWidth >= 820;
          final body = IndexedStack(
            index: _index,
            children: [
              const ExamFormScreen(),
              HistoryScreen(visible: _index == 1),
            ],
          );
          if (wide) {
            return Scaffold(
              body: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _index,
                    onDestinationSelected: (i) => setState(() => _index = i),
                    extended: cons.maxWidth >= 1100,
                    minExtendedWidth: 176,
                    backgroundColor: Colors.white,
                    labelType: cons.maxWidth >= 1100
                        ? NavigationRailLabelType.none
                        : NavigationRailLabelType.all,
                    leading: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Icon(Icons.visibility_rounded,
                          size: 34, color: Color(0xFF0B5CAD)),
                    ),
                    destinations: _destinations,
                  ),
                  const VerticalDivider(width: 1, thickness: 1),
                  Expanded(child: body),
                ],
              ),
            );
          }
          return Scaffold(
            body: body,
            bottomNavigationBar: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.document_scanner_outlined),
                  selectedIcon: Icon(Icons.edit_document),
                  label: 'إدخال فحص',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history_rounded),
                  selectedIcon: Icon(Icons.history),
                  label: 'السجل',
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
