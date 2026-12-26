import 'package:material_ui/material_ui.dart';

/// Icons the add-state picker offers, laid out like an emoji keyboard.
const customStateIcons = <IconData>[
  Icons.favorite,
  Icons.star,
  Icons.palette,
  Icons.music_note,
  Icons.movie,
  Icons.sports_esports,
  Icons.restaurant,
  Icons.local_cafe,
  Icons.flight,
  Icons.directions_car,
  Icons.directions_bike,
  Icons.pets,
  Icons.groups,
  Icons.call,
  Icons.email,
  Icons.work,
  Icons.school,
  Icons.menu_book,
  Icons.fitness_center,
  Icons.schedule,
  Icons.home,
  Icons.shopping_cart,
  Icons.attach_money,
  Icons.build,
  Icons.brush,
  Icons.photo_camera,
  Icons.videocam,
  Icons.mic,
  Icons.headphones,
  Icons.spa,
  Icons.local_hospital,
  Icons.volunteer_activism,
  Icons.flag,
  Icons.map,
  Icons.place,
  Icons.settings,
  Icons.visibility,
  Icons.edit,
  Icons.chat,
  Icons.person,
  Icons.sports_soccer,
  Icons.park,
  Icons.beach_access,
  Icons.cake,
  Icons.celebration,
  Icons.lightbulb,
  Icons.computer,
  Icons.phone_android,
];

IconData iconFromCode(int code) {
  for (final icon in customStateIcons) {
    if (icon.codePoint == code) return icon;
  }
  return customStateIcons.first;
}
