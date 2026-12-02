import 'package:flutter_test/flutter_test.dart';
import 'package:stress_free/presenters/journal_search_presenter.dart';

void main() {
  late JournalSearchPresenter presenter;

  setUp(() {
    presenter = JournalSearchPresenter();
    presenter.updateEntries({
      '2026-01-02': 'A calm reflection',
      '2027-01-01': 'The newest calm moment',
      '2025-12-31': 'The oldest calm moment',
      '2026-05-10': 'A busy day',
    });
  });

  tearDown(() => presenter.dispose());

  test('default newest first follows journal dates across years', () {
    expect(presenter.sortOrder, JournalSortOrder.newestFirst);
    expect(presenter.visibleDates, [
      '2027-01-01',
      '2026-05-10',
      '2026-01-02',
      '2025-12-31',
    ]);
  });

  test(
    'switching sort order reverses date order without changing saved entries',
    () {
      final saved = Map<String, String>.from(presenter.entries);
      presenter.setSortOrder(JournalSortOrder.oldestFirst);
      expect(presenter.visibleDates, [
        '2025-12-31',
        '2026-01-02',
        '2026-05-10',
        '2027-01-01',
      ]);
      presenter.setSortOrder(JournalSortOrder.newestFirst);
      expect(presenter.visibleDates, [
        '2027-01-01',
        '2026-05-10',
        '2026-01-02',
        '2025-12-31',
      ]);
      expect(presenter.entries, saved);
    },
  );

  test('keyword changes and clearing keep the selected sort order', () {
    presenter.setSortOrder(JournalSortOrder.oldestFirst);
    presenter.search(' CaLm ');
    expect(presenter.visibleDates, ['2025-12-31', '2026-01-02', '2027-01-01']);
    presenter.search('calm moment');
    expect(presenter.visibleDates, ['2025-12-31', '2027-01-01']);
    presenter.search('');
    expect(presenter.visibleDates, [
      '2025-12-31',
      '2026-01-02',
      '2026-05-10',
      '2027-01-01',
    ]);
    expect(presenter.sortOrder, JournalSortOrder.oldestFirst);
  });

  test('refreshing after edits keeps sorting and reapplies the query', () {
    presenter.setSortOrder(JournalSortOrder.oldestFirst);
    presenter.search('calm');
    presenter.updateEntries({
      '2026-01-02': 'Changed to busy',
      '2027-01-01': 'Still calm',
      '2025-12-31': 'Still calm too',
      '2024-06-01': 'An older calm reflection',
    });
    expect(presenter.visibleDates, ['2024-06-01', '2025-12-31', '2027-01-01']);
    expect(presenter.sortOrder, JournalSortOrder.oldestFirst);
    expect(presenter.searching, isTrue);
  });

  test(
    'sorting considers all twelve dates and supports an empty collection',
    () {
      presenter.updateEntries({
        for (var day = 1; day <= 12; day++)
          '2026-11-${day.toString().padLeft(2, '0')}': 'Reflection $day',
      });
      presenter.setSortOrder(JournalSortOrder.oldestFirst);
      expect(presenter.visibleDates, hasLength(12));
      expect(presenter.visibleDates.first, '2026-11-01');
      expect(presenter.visibleDates.last, '2026-11-12');
      presenter.updateEntries({});
      expect(presenter.visibleDates, isEmpty);
      expect(presenter.sortOrder, JournalSortOrder.oldestFirst);
    },
  );

  test('unexpected legacy keys remain accessible after valid dates in either order', () {
    presenter.updateEntries({
      'legacy': 'Keep me',
      '2026-11-02': 'Newer',
      '2026-11-01': 'Older',
    });
    expect(presenter.visibleDates, ['2026-11-02', '2026-11-01', 'legacy']);
    presenter.setSortOrder(JournalSortOrder.oldestFirst);
    expect(presenter.visibleDates, ['2026-11-01', '2026-11-02', 'legacy']);
  });
}
