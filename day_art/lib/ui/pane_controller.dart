// Collapsible sidebar and info pane (Set A plan §4, R3; intro plan §6).
//
// Sidebar, remembered per width band (`pane_<band>_sidebar`):
//
// | width       | default            | manual expand        |
// | ≥ 1200      | expanded (inline)  | —                    |
// | 900 – 1199  | expanded (inline)  | —                    |
// | < 900       | collapsed          | overlay              |
// | fullscreen  | collapsed          | overlay, not saved   |
//
// Info pane, one global choice (`pane_info_expanded`, intro plan §6.1):
//
// | situation                         | info pane                            |
// | first launch (no key)             | collapsed in every band              |
// | wide (≥ 1200)                     | `pane_info_expanded`, inline         |
// | medium / narrow (overlay)         | collapsed at launch and on narrowing |
// | widened back to wide              | `pane_info_expanded`                 |
// | manual toggle, not fullscreen     | written to `pane_info_expanded`      |
// | fullscreen                        | collapsed; toggles are not saved     |
//
// The old per-band keys `pane_wide_info`, `pane_medium_info` and
// `pane_narrow_info` are deleted on construction and never read.

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PaneBand { wide, medium, narrow, fullScreen }

class PaneLayoutController extends ChangeNotifier {
  PaneLayoutController(this._prefs) {
    for (final b in const [PaneBand.wide, PaneBand.medium, PaneBand.narrow]) {
      final legacy = 'pane_${b.name}_info';
      if (_prefs.containsKey(legacy)) _prefs.remove(legacy);
    }
  }

  final SharedPreferences _prefs;

  static const animation = Duration(milliseconds: 280);
  static const wideMin = 1200.0;
  static const mediumMin = 900.0;

  /// Info pane expanded on the wide band (inline). Absent means collapsed.
  static const infoKey = 'pane_info_expanded';

  PaneBand _band = PaneBand.wide;
  bool _fullScreen = false;
  final Map<PaneBand, bool> _fsOverride = {};

  /// Info pane shown as an overlay on the medium / narrow band. Runtime only:
  /// every launch and every narrowing starts collapsed (D12).
  bool _infoOverlayOpen = false;

  /// True while a collapse/expand animation runs; the gallery waits for it to
  /// finish before re-laying out (plan §4.1).
  final animating = ValueNotifier(false);

  PaneBand get band => _band;

  static PaneBand bandFor(double width) => width >= wideMin
      ? PaneBand.wide
      : width >= mediumMin
          ? PaneBand.medium
          : PaneBand.narrow;

  /// Called by the shell on every layout with the window width.
  void updateWidth(double width) {
    final b = _fullScreen ? PaneBand.fullScreen : bandFor(width);
    if (b != _band) {
      _band = b;
      // Narrowing collapses the info overlay without writing the choice.
      _infoOverlayOpen = false;
      // Notify after the current build.
      SchedulerBinding.instance.addPostFrameCallback((_) => notifyListeners());
    }
  }

  void setFullScreen(bool on) {
    if (_fullScreen == on) return;
    _fullScreen = on;
    _fsOverride.clear();
    _infoOverlayOpen = false;
    _band = on ? PaneBand.fullScreen : _band;
    notifyListeners();
  }

  bool get fullScreen => _fullScreen;

  bool _sidebarDefault(PaneBand b) => switch (b) {
        PaneBand.wide || PaneBand.medium => true,
        PaneBand.narrow || PaneBand.fullScreen => false,
      };

  String _sidebarKey(PaneBand b) => 'pane_${b.name}_sidebar';

  bool _expanded(bool sidebar) {
    if (_band == PaneBand.fullScreen) {
      return _fsOverride[sidebar ? PaneBand.wide : PaneBand.narrow] ?? false;
    }
    if (sidebar) return _prefs.getBool(_sidebarKey(_band)) ?? _sidebarDefault(_band);
    return _band == PaneBand.wide ? (_prefs.getBool(infoKey) ?? false) : _infoOverlayOpen;
  }

  bool get sidebarExpanded => _expanded(true);
  bool get infoExpanded => _expanded(false);

  /// Panes shown as overlays above the wall instead of pushing it.
  bool get sidebarOverlay => _band == PaneBand.narrow || _band == PaneBand.fullScreen;
  bool get infoOverlay => _band != PaneBand.wide;

  void toggleSidebar() => _set(true, !sidebarExpanded);
  void toggleInfo() => _set(false, !infoExpanded);

  void collapseOverlays() {
    if (sidebarOverlay && sidebarExpanded) _set(true, false);
    if (infoOverlay && infoExpanded) _set(false, false);
  }

  void _set(bool sidebar, bool value) {
    if (_band == PaneBand.fullScreen) {
      _fsOverride[sidebar ? PaneBand.wide : PaneBand.narrow] = value;
    } else if (sidebar) {
      _prefs.setBool(_sidebarKey(_band), value);
    } else {
      _prefs.setBool(infoKey, value);
      _infoOverlayOpen = value;
    }
    animating.value = true;
    Future.delayed(animation + const Duration(milliseconds: 20), () => animating.value = false);
    notifyListeners();
  }

  @override
  void dispose() {
    animating.dispose();
    super.dispose();
  }
}
