import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_controller.dart';
import '../data/activity_event.dart';
import '../states.dart';
import '../time_format.dart';
import 'settings_sheet.dart';
import 'state_grid.dart';
import 'theme.dart';

/// The only screen. Current state, the switches, and the last few taps.
///
/// A [Timer] rebuilds the elapsed time every second. That timer is local.
/// It does not talk to the network. The notification has its own once-a-minute
/// timer on the Android side.
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            if (!controller.ready) {
              return const Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 1),
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                _Header(
                  onSettings: () => showSettingsSheet(context, controller),
                ),
                const SizedBox(height: 36),
                _Now(controller: controller),
                const SizedBox(height: 28),
                StateGrid(
                  selectedSlug: controller.current?.state,
                  selectedDetail: controller.current?.detail,
                  customs: controller.customs,
                  onSelect: controller.switchTo,
                  onSelectCustom: (title) =>
                      controller.switchTo('other', detail: title),
                ),
                const SizedBox(height: 32),
                const Text(
                  'RECENT',
                  style: TextStyle(
                    color: ChronoColors.muted,
                    fontSize: 11,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                if (controller.recent.isEmpty)
                  const Text(
                    'No switches yet.',
                    style: TextStyle(color: ChronoColors.muted),
                  )
                else
                  for (final event in controller.recent)
                    _RecentRow(event: event),
                const SizedBox(height: 32),
                const Text(
                  'SYNC LOG',
                  style: TextStyle(
                    color: ChronoColors.muted,
                    fontSize: 11,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                if (controller.syncLog.isEmpty)
                  const Text(
                    'No sync attempts yet.',
                    style: TextStyle(color: ChronoColors.muted),
                  )
                else
                  for (final line in controller.syncLog)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        line,
                        style: TextStyle(
                          color: ChronoColors.muted,
                          fontSize: 12,
                          height: 1.35,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onSettings});

  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Text(
          'Chronotrix',
          style: TextStyle(fontSize: 16, color: ChronoColors.text),
        ),
        const Spacer(),
        IconButton(
          onPressed: onSettings,
          icon: const Icon(Icons.tune, color: ChronoColors.muted, size: 20),
        ),
      ],
    );
  }
}

class _Now extends StatelessWidget {
  const _Now({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final current = controller.current;
    final label = current == null
        ? 'Free'
        : ActivityStates.displayLabel(current.state, current.detail);
    final duration = current == null
        ? '—'
        : formatDuration(DateTime.now().difference(current.time));
    final since = current == null
        ? 'Not started'
        : 'since ${formatClock(current.time)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: ChronoColors.text,
            fontSize: 40,
            height: 1.05,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          duration,
          style: const TextStyle(
            color: ChronoColors.text,
            fontSize: 40,
            height: 1,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 10),
        Text(since, style: const TextStyle(color: ChronoColors.muted)),
        const SizedBox(height: 16),
        _SyncPill(controller: controller),
        if (controller.note != null) ...[
          const SizedBox(height: 8),
          Text(
            controller.note!,
            style: const TextStyle(color: ChronoColors.muted, fontSize: 13),
          ),
        ],
        if (controller.syncLog.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            controller.syncLog.last,
            style: const TextStyle(
              color: ChronoColors.muted,
              fontSize: 12,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ],
    );
  }
}

class _SyncPill extends StatelessWidget {
  const _SyncPill({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: ChronoColors.card,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: ChronoColors.border),
          borderRadius: BorderRadius.circular(2),
        ),
        child: InkWell(
          onTap: controller.syncing
              ? null
              : () => controller.flush(interactive: true, source: 'pill'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              controller.pillLabel,
              style: const TextStyle(color: ChronoColors.text, fontSize: 13),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.event});

  final ActivityEvent event;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: ChronoColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              ActivityStates.displayLabel(event.state, event.detail),
              style: const TextStyle(color: ChronoColors.text),
            ),
          ),
          Text(
            formatClock(event.time),
            style: const TextStyle(color: ChronoColors.muted, fontSize: 13),
          ),
          const SizedBox(width: 12),
          Text(
            event.synced ? 'synced' : 'pending',
            style: const TextStyle(color: ChronoColors.muted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
