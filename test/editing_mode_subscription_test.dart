import 'package:flutter/material.dart';
import 'package:flutter_swipe_action_cell/flutter_swipe_action_cell.dart';
import 'package:flutter_test/flutter_test.dart';

const _rowKey = ValueKey('item-1');

Widget _buildList(
  SwipeActionController? controller, {
  VoidCallback? beforeBuildingList,
  VoidCallback? onTap,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Builder(builder: (context) {
        beforeBuildingList?.call();
        return ListView(children: [
          if (controller != null)
            SwipeActionCell(
              key: _rowKey,
              controller: controller,
              index: 0,
              trailingActions: [
                SwipeAction(onTap: (_) {}, title: 'Action'),
              ],
              child: GestureDetector(
                onTap: onTap,
                child: const ListTile(title: Text('Item 1')),
              ),
            ),
        ]);
      }),
    ),
  );
}

void main() {
  testWidgets('A replacement controller drives the edit animation once.',
      (tester) async {
    final first = SwipeActionController();
    final replacement = SwipeActionController();
    addTearDown(first.dispose);
    addTearDown(replacement.dispose);

    await tester.pumpWidget(_buildList(first));
    final row = tester.state<SwipeActionCellState>(find.byKey(_rowKey));
    await tester.pumpWidget(_buildList(replacement));
    expect(tester.state(find.byKey(_rowKey)), same(row));

    final statuses = <AnimationStatus>[];
    row.editController.addStatusListener(statuses.add);

    first.startEditingMode();
    await tester.pumpAndSettle();
    expect(statuses, isEmpty);

    replacement.startEditingMode();
    await tester.pumpAndSettle();
    expect(statuses, [AnimationStatus.forward, AnimationStatus.completed]);
  });

  for (final duringReplacement in [true, false]) {
    final timing = duringReplacement ? 'during' : 'before';

    testWidgets(
        'An open row switches to a controller editing $timing the swap.',
        (tester) async {
      final first = SwipeActionController();
      final replacement = SwipeActionController();
      addTearDown(first.dispose);
      addTearDown(replacement.dispose);

      await tester.pumpWidget(_buildList(first));
      final row = tester.state<SwipeActionCellState>(find.byKey(_rowKey));
      first.openCellAt(index: 0, trailing: true, animated: false);
      await tester.pumpAndSettle();
      expect(first.hasAnyOpenCell, isTrue);

      if (!duringReplacement) {
        replacement.startEditingMode();
        await tester.pumpAndSettle();
      }
      final statuses = <AnimationStatus>[];
      row.editController.addStatusListener(statuses.add);

      await tester.pumpWidget(_buildList(replacement,
          beforeBuildingList:
              duringReplacement ? replacement.startEditingMode : null));
      await tester.pumpAndSettle();

      expect(row.editing, isTrue);
      expect(find.text('Action'), findsNothing);
      expect(replacement.hasAnyOpenCell, isFalse);
      expect(statuses.where((status) => status == AnimationStatus.forward),
          hasLength(duringReplacement ? 1 : 0));
    });

    testWidgets(
        'An edited row clears its offset when editing stops $timing the swap.',
        (tester) async {
      final first = SwipeActionController();
      final replacement = SwipeActionController();
      addTearDown(first.dispose);
      addTearDown(replacement.dispose);

      await tester.pumpWidget(_buildList(first));
      final item = find.text('Item 1');
      final normalPosition = tester.getTopLeft(item);
      final row = tester.state<SwipeActionCellState>(find.byKey(_rowKey));
      first.startEditingMode();
      replacement.startEditingMode();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(item).dx, greaterThan(normalPosition.dx));

      if (!duringReplacement) {
        replacement.stopEditingMode();
        await tester.pumpAndSettle();
      }
      final statuses = <AnimationStatus>[];
      row.editController.addStatusListener(statuses.add);

      await tester.pumpWidget(_buildList(replacement,
          beforeBuildingList:
              duringReplacement ? replacement.stopEditingMode : null));
      final swapPosition = tester.getTopLeft(item);
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.getTopLeft(item).dx, lessThanOrEqualTo(swapPosition.dx));
      await tester.pumpAndSettle();

      expect(row.editing, isFalse);
      expect(tester.getTopLeft(item), normalPosition);
      expect(statuses.where((status) => status == AnimationStatus.forward),
          hasLength(duringReplacement ? 1 : 0));
    });
  }

  testWidgets('A pending slide cannot block the first tap after a swap.',
      (tester) async {
    final first = SwipeActionController();
    final replacement = SwipeActionController();
    addTearDown(first.dispose);
    addTearDown(replacement.dispose);

    await tester.pumpWidget(_buildList(first));
    final item = find.text('Item 1');
    final normalPosition = tester.getTopLeft(item);
    first.openCellAt(index: 0, trailing: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 64));
    first.startEditingMode();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    first.stopEditingMode();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));

    var taps = 0;
    await tester.pumpWidget(_buildList(replacement, onTap: () => taps++));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(item), normalPosition);
    expect(replacement.hasAnyOpenCell, isFalse);
    await tester.tap(item);
    expect(taps, 1);
  });

  testWidgets('A queued edit event is ignored after the row is disposed.',
      (tester) async {
    final first = SwipeActionController();
    final replacement = SwipeActionController();
    addTearDown(first.dispose);
    addTearDown(replacement.dispose);

    await tester.pumpWidget(_buildList(first));
    await tester.pumpWidget(_buildList(replacement));
    final row = tester.state<SwipeActionCellState>(find.byKey(_rowKey));

    await tester.pumpWidget(_buildList(null, beforeBuildingList: () {
      // Queue the event during the frame that removes the row.
      expect(row.mounted, isTrue);
      replacement.startEditingMode();
    }));
    await tester.pumpAndSettle();

    expect(row.mounted, isFalse);
    expect(tester.takeException(), isNull);
  });
}
