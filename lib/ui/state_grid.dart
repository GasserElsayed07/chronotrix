import 'package:material_ui/material_ui.dart';

import '../states.dart';
import 'theme.dart';

/// The grid of states. Used on the home screen and in the Switch picker.
class StateGrid extends StatelessWidget {
  const StateGrid({
    super.key,
    required this.selectedSlug,
    required this.onSelect,
  });

  final String? selectedSlug;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: ActivityStates.all.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.45,
      ),
      itemBuilder: (context, index) {
        final state = ActivityStates.all[index];
        final selected = state.slug == selectedSlug;
        return Material(
          color: selected ? ChronoColors.raised : ChronoColors.card,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: ChronoColors.border),
            borderRadius: BorderRadius.circular(2),
          ),
          child: InkWell(
            onTap: () => onSelect(state.slug),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Center(
                child: Text(
                  state.label,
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
      },
    );
  }
}
