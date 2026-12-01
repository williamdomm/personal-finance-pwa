import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../data/repositories/inbox_repository.dart';
import '../../../data/repositories/ledger_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/sync_repository.dart';
import '../../../domain/models/ledger.dart';
import '../../../utils/dates.dart';
import '../../core/view_model.dart';

enum ActivityView { list, calendar }

enum InsightsView { reports, budgets }

/// App-wide UI state: selected month (shared by Home, Activity, Insights – FR-045),
/// sub-views, sync status and the floating bubble.
class ShellViewModel extends DerivedViewModel {
  ShellViewModel(this._ledger, this._settings, this._sync, this._inbox) : super([_ledger, _settings, _sync, _inbox]);

  final LedgerRepository _ledger;
  final SettingsRepository _settings;
  final SyncRepository _sync;
  final InboxRepository _inbox;

  String _month = thisMonth();
  ActivityView _activityView = ActivityView.list;
  InsightsView _insightsView = InsightsView.reports;
  String _selectedDay = todayIso();
  EntryType _reportType = EntryType.expense;

  Ledger get ledger => _ledger.ledger;
  bool get loaded => _ledger.loaded;
  String get month => _month;
  ActivityView get activityView => _activityView;
  InsightsView get insightsView => _insightsView;
  EntryType get reportType => _reportType;
  int get inboxCount => _inbox.items.length;

  /// Selected calendar day, always inside the selected month.
  String get selectedDay {
    if (_selectedDay.startsWith(_month)) return _selectedDay;
    return thisMonth() == _month ? todayIso() : '$_month-01';
  }

  SyncState get syncState => _sync.state;
  int get pending => _sync.pending;
  bool get syncReady => _settings.syncReady;

  bool get bubbleEnabled => _settings.bubbleEnabled;
  BubblePos get bubblePos => _settings.bubblePos;
  Future<void> moveBubble(BubblePos p) => _settings.setBubblePos(p);

  void setMonth(String m) {
    _month = m;
    notifyListeners();
  }

  void shiftMonthBy(int delta) => setMonth(shiftMonth(_month, delta));

  void goToThisMonth() {
    _month = thisMonth();
    _selectedDay = todayIso();
    notifyListeners();
  }

  void setActivityView(ActivityView v) {
    _activityView = v;
    notifyListeners();
  }

  void setInsightsView(InsightsView v) {
    _insightsView = v;
    notifyListeners();
  }

  void selectDay(String day) {
    _selectedDay = day;
    notifyListeners();
  }

  void setReportType(EntryType t) {
    _reportType = t;
    notifyListeners();
  }

  /// Date for "add" while the calendar is shown: the selected day (FR-052).
  String? addDate(bool onCalendar) => onCalendar ? selectedDay : null;

  Future<int> syncNow() => _sync.sync(manual: true);
}
