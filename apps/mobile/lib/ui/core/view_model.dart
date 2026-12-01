import 'package:flutter/foundation.dart';

/// Base for view models that re-expose state derived from repositories:
/// rebuilds its listeners whenever any source changes.
abstract class DerivedViewModel extends ChangeNotifier {
  DerivedViewModel(this._sources) {
    for (final s in _sources) {
      s.addListener(notifyListeners);
    }
  }

  final List<Listenable> _sources;

  @override
  void dispose() {
    for (final s in _sources) {
      s.removeListener(notifyListeners);
    }
    super.dispose();
  }
}
