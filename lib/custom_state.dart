/// A state the person added on the Other wheel.
///
/// The title is what Mind Extension stores in the event's detail field.
/// The icon stays on the phone.
class CustomState {
  const CustomState({
    required this.id,
    required this.title,
    required this.icon,
  });

  final String id;
  final String title;

  /// Material Icons code point.
  final int icon;
}
