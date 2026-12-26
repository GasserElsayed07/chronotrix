import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../app_controller.dart';
import 'state_grid.dart';
import 'theme.dart';

/// Opened by the notification's Switch button.
///
/// It is a real screen (not a dialog) so Android can launch it directly,
/// even when the app was not sitting in memory.
class PickerPage extends StatelessWidget {
  const PickerPage({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ChronoColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Switch',
                    style: TextStyle(fontSize: 20, color: ChronoColors.text),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close, color: ChronoColors.muted),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                return StateGrid(
                  selectedSlug: controller.current?.state,
                  selectedDetail: controller.current?.detail,
                  customs: controller.customs,
                  onSelect: (slug) => _select(context, slug),
                  onSelectCustom: (title) =>
                      _select(context, 'other', detail: title),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _select(
    BuildContext context,
    String slug, {
    String? detail,
  }) async {
    await controller.switchTo(slug, detail: detail);
    if (!context.mounted) return;
    // From the notification, leave the app after the tap. The sticky
    // notification is already updated. From anywhere else, just close this page.
    if (controller.closePickerWithApp) {
      await SystemNavigator.pop();
      return;
    }
    Navigator.of(context).pop();
  }
}

Route<void> pickerRoute(AppController controller) {
  return MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (context) => PickerPage(controller: controller),
  );
}
