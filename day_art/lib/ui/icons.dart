// Line icons from design-refs/shared.js (24 px grid, 1.5 stroke).

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

enum DIcon {
  sun('<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M6.3 17.7l-1.4 1.4M19.1 4.9l-1.4 1.4"/>'),
  grid('<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/>'),
  heart('<path d="M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7Z"/>'),
  note('<path d="M12 20h9M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/>'),
  search('<circle cx="11" cy="11" r="7"/><path d="m20 20-4-4"/>'),
  drive('<path d="M22 12H2M5.5 5.1 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.5-6.9A2 2 0 0 0 16.8 4H7.2a2 2 0 0 0-1.7 1.1ZM6 16h.01M10 16h.01"/>'),
  cal('<rect x="3" y="4" width="18" height="18" rx="2"/><path d="M16 2v4M8 2v4M3 10h18"/>'),
  plus('<path d="M5 12h14M12 5v14"/>'),
  minus('<path d="M5 12h14"/>'),
  max('<path d="M8 3H5a2 2 0 0 0-2 2v3M21 8V5a2 2 0 0 0-2-2h-3M3 16v3a2 2 0 0 0 2 2h3M16 21h3a2 2 0 0 0 2-2v-3"/>'),
  left('<path d="m15 18-6-6 6-6"/>'),
  right('<path d="m9 18 6-6-6-6"/>'),
  exp('<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4M17 8l-5-5-5 5M12 3v12"/>'),
  filter('<path d="M22 3H2l8 9.5V19l4 2v-8.5L22 3Z"/>'),
  clock('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'),
  ok('<path d="M21.8 10A10 10 0 1 1 17 3.3"/><path d="m9 11 3 3L22 4"/>'),
  sidebar('<rect x="3" y="3" width="18" height="18" rx="2"/><path d="M9 3v18"/>'),
  panel('<rect x="3" y="3" width="18" height="18" rx="2"/><path d="M15 3v18"/>'),
  more('<circle cx="5" cy="12" r="1"/><circle cx="12" cy="12" r="1"/><circle cx="19" cy="12" r="1"/>'),
  folder('<path d="M4 20h16a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.7-.9l-.8-1.2A2 2 0 0 0 7.9 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z"/>'),
  image('<rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="9" cy="9" r="2"/><path d="m21 15-3.1-3.1a2 2 0 0 0-2.8 0L6 21"/>'),
  close('<path d="M18 6 6 18M6 6l12 12"/>'),
  settings('<path d="M4 21v-7M4 10V3M12 21v-9M12 8V3M20 21v-5M20 12V3M2 14h4M10 8h4M18 16h4"/>'),
  sparkle('<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9Z"/><path d="M19 17v4M17 19h4"/>'),
  trash('<path d="M3 6h18M8 6V4h8v2M19 6l-1 14H6L5 6"/>'),
  back('<path d="M19 12H5M12 19l-7-7 7-7"/>'),
  info('<circle cx="12" cy="12" r="9"/><path d="M12 16v-4M12 8h.01"/>'),
  // chevron.up.chevron.down (pop-up buttons, settings plan §6.2)
  updown('<path d="m8 9.5 4-4 4 4M8 14.5l4 4 4-4"/>');

  const DIcon(this.body);
  final String body;
}

class DayIcon extends StatelessWidget {
  const DayIcon(this.icon, {super.key, this.size = 18, this.color, this.filled = false});

  final DIcon icon;
  final double size;
  final Color? color;

  /// Fill the shape too (used for the active heart).
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF000000);
    final hex = '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    final a = c.a.toStringAsFixed(3);
    final fill = filled ? '$hex" fill-opacity="$a' : 'none';
    final svg =
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="$fill" stroke="$hex" '
        'stroke-opacity="$a" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
        '${icon.body}</svg>';
    return SvgPicture.string(svg, width: size, height: size);
  }
}
