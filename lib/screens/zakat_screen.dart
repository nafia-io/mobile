import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../widgets/deen/deen_widgets.dart';
import '../widgets/nafia_app_bar.dart';

/// The pushed `/insights/zakat` page (Home's Zakat tile). It shows the same
/// content as the Deen tab's Zakat page, so both doors lead to one design.
class ZakatScreen extends StatelessWidget {
  const ZakatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: const NafiaAppBar(title: 'Zakat'),
      body: const ZakatTabContent(),
    );
  }
}
