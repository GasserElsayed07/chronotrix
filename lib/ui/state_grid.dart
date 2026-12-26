import 'package:material_ui/material_ui.dart';

import '../custom_state.dart';
import '../states.dart';
import 'theme.dart';

/// The grid of states. Used on the home screen and in the Switch picker.
///
/// Other is left off this grid. A bare Other tap would save a vessel with
/// no title. Custom states from the Other wheel are listed under it.
class StateGrid extends StatelessWidget {
  const StateGrid({
    super.key,
    required this.selectedSlug,
    required this.onSelect,
    this.selectedDetail,
    this.customs = const [],
    this.onSelectCustom,
  });

  final String? selectedSlug;
  final String? selectedDetail;
  final List<CustomState> customs;
  final ValueChanged<String> onSelect;
  final ValueChanged<String>? onSelectCustom;

  @override
  Widget build(BuildContext context) {
    final builtIn = [
      for (final state in ActivityStates.all)
        if (state.slug != ActivityStates.other) state,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _grid(
          itemCount: builtIn.length,
          builder: (index) {
            final state = builtIn[index];
            final selected =
                state.slug == selectedSlug &&
                selectedSlug != ActivityStates.other;
            return _tile(
              label: state.label,
              selected: selected,
              onTap: () => onSelect(state.slug),
            );
          },
        ),
        if (customs.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'OTHER',
            style: TextStyle(
              color: ChronoColors.muted,
              fontSize: 11,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          _grid(
            itemCount: customs.length,
            builder: (index) {
              final state = customs[index];
              final selected =
                  selectedSlug == ActivityStates.other &&
                  (selectedDetail ?? '') == state.title;
              return _tile(
                label: state.title,
                selected: selected,
                onTap: () => onSelectCustom?.call(state.title),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _grid({
    required int itemCount,
    required Widget Function(int index) builder,
  }) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: itemCount,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.45,
      ),
      itemBuilder: (context, index) => builder(index),
    );
  }

  Widget _tile({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? ChronoColors.raised : ChronoColors.card,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: ChronoColors.border),
        borderRadius: BorderRadius.circular(2),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Center(
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: ChronoColors.text,
                fontSize: 13,
                height: 1.2,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
