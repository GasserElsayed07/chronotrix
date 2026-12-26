/// The activity states Chronotrix can switch to.
///
/// These slugs are the exact strings Mind Extension stores. The companion
/// prompt originally listed one slug, `college_training`. The live app has
/// since split that into `college` and `training`, and added `sleep`.
/// Sending the old slug would be rejected, so this list follows the server.
library;

class ActivityStateOption {
  const ActivityStateOption(this.slug, this.label);

  /// Sent to the API and stored in SQLite. Never shown as-is if we know it.
  final String slug;

  /// What the person sees on screen and in the notification.
  final String label;
}

class ActivityStates {
  static const all = <ActivityStateOption>[
    ActivityStateOption('work', 'Work'),
    ActivityStateOption('personal_projects', 'Personal Projects'),
    ActivityStateOption('praying', 'Praying'),
    ActivityStateOption('eating', 'Eating'),
    ActivityStateOption('with_friends', 'With Friends'),
    ActivityStateOption('mashawer', 'Mashawer'),
    ActivityStateOption('studying', 'Studying'),
    ActivityStateOption('college', 'College'),
    ActivityStateOption('training', 'Training'),
    ActivityStateOption('sleep', 'Sleep'),
    ActivityStateOption('free', 'Free'),
    ActivityStateOption('other', 'Other'),
  ];

  /// Other is a vessel. The real name lives in the event detail.
  static const other = 'other';

  static bool isKnown(String slug) => labelFor(slug) != null;

  /// Returns null for a slug this app does not know.
  static String? labelFor(String slug) {
    for (final state in all) {
      if (state.slug == slug) return state.label;
    }
    return null;
  }

  /// Label for display. Unknown slugs are shown in a readable form so a new
  /// server state does not crash the phone before the app is updated.
  static String labelOrSlug(String slug) {
    return labelFor(slug) ??
        slug
            .split('_')
            .where((part) => part.isNotEmpty)
            .map(
              (part) =>
                  '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}',
            )
            .join(' ');
  }

  /// What the person sees. Other shows the custom title it is holding.
  static String displayLabel(String state, [String? detail]) {
    if (state == other) {
      final title = detail?.trim() ?? '';
      if (title.isNotEmpty) return title;
    }
    return labelOrSlug(state);
  }
}
