'use strict';
// The hover work, without a page (spec §9, §12): which local links make one group
// and which of them binds, which occurrences of a YCHR variable make one (spec
// §6.3), and where a link's card goes so that it covers none of the code it speaks
// of. node's own runner, no packages, no browser, no DOM.

const test = require('node:test');
const assert = require('node:assert/strict');

const { occurrences, variableGroups, cardPlacement } = require('../script.js');

// A box as the browser lays one out, in the four numbers the placement reads.
function box(top, bottom, left) {
  return { top: top, bottom: bottom, left: left };
}

// The window and the card, the same in every case below: a card of 200 by 20 in a
// window of 1000 by 800.
const view = { width: 1000, height: 800 };
const card = { width: 200, height: 20 };

// True when a card of `size`, placed at `at`, lies clear of every box it was given.
function clearOf(rows, at, size) {
  return rows.every(function (row) {
    return at.y + size.height <= row.top || at.y >= row.bottom;
  });
}

// One item as the glue projects it from an `a.use.local`: the row it goes to, the
// name it spells, and the row it stands in — its own when it is the binder.
function localItem(name, href, row) {
  return { href: href, name: name, local: true, row: row };
}

// The groups as the mark would show them, in the function's order: every item's
// name and the row it stands in, so a wrong binder or a wrong order shows up.
function groupsOf(items) {
  return occurrences(items).map(function (group) {
    return group.map(function (item) { return item.name + ' ' + item.row; });
  });
}

// One item as the glue projects it from a `span.tok.variable[data-occ]`: the
// clause's number and the name the occurrence spells.
function variableItem(name, clause) {
  return { clause: clause, name: name };
}

// The variable groups as the hover would mark them, in the function's order: every
// item's name and clause, so a wrong clause or a wrong order shows up.
function variableGroupsOf(items) {
  return variableGroups(items).map(function (group) {
    return group.map(function (item) { return item.name + ' ' + item.clause; });
  });
}

test('a binder and its uses make one group', () => {
  const items = [
    localItem('v', '#L527', '#L527'),      // the binder, on its own row
    localItem('v', '#L527', '#L540'),
    localItem('v', '#L527', '#L541'),
  ];
  assert.deepEqual(groupsOf(items), [['v #L527', 'v #L540', 'v #L541']]);
});

test('one name in two scopes is two groups', () => {
  const items = [
    localItem('v', '#L527', '#L527'),
    localItem('v', '#L540', '#L540'),
    localItem('v', '#L527', '#L545'),
  ];
  assert.deepEqual(groupsOf(items), [['v #L527', 'v #L545'], ['v #L540']]);
});

test('one row binding two names keeps them apart', () => {
  // `(define (f v imports) ...)` binds both on one row, so both go to #L527 and
  // only the name tells them apart (spec §4.4, D32).
  const items = [
    localItem('v', '#L527', '#L527'),
    localItem('imports', '#L527', '#L527'),
    localItem('v', '#L527', '#L530'),
    localItem('imports', '#L527', '#L531'),
  ];
  assert.deepEqual(groupsOf(items),
    [['v #L527', 'v #L530'], ['imports #L527', 'imports #L531']]);
});

test('a top-level use joins nothing', () => {
  const items = [
    localItem('v', '#L527', '#L527'),
    { href: '#L527', name: 'v', local: false, row: '#L560' },
    { href: '#L527', name: 'v', local: false, row: '#L561' },
    localItem('v', '#L527', '#L562'),
  ];
  assert.deepEqual(groupsOf(items), [['v #L527', 'v #L562']]);
});

test("a group's first item is the binder, wherever the items arrive", () => {
  const items = [
    localItem('v', '#L527', '#L540'),      // a use first, so the rule is what sorts
    localItem('v', '#L527', '#L541'),
    localItem('v', '#L527', '#L527'),
  ];
  assert.deepEqual(groupsOf(items), [['v #L527', 'v #L540', 'v #L541']]);
});

test('a row that binds and uses one name keeps the binder first', () => {
  // `(lambda (x) (f x))` on one row gives two items whose href is their own row:
  // both stand where the binder does, so the first of them takes its place and
  // the group is the same either way. A page of this repo holds 139 such groups.
  const items = [
    localItem('x', '#L700', '#L700'),      // the parameter, written first
    localItem('x', '#L700', '#L700'),      // its use, on the same row
    localItem('x', '#L700', '#L712'),
  ];
  assert.deepEqual(groupsOf(items), [['x #L700', 'x #L700', 'x #L712']]);
});

test('a name used three times is one group of four', () => {
  const items = [
    localItem('env', '#L533', '#L533'),
    localItem('env', '#L533', '#L540'),
    localItem('env', '#L533', '#L548'),
    localItem('env', '#L533', '#L556'),
  ];
  const groups = occurrences(items);
  assert.equal(groups.length, 1);
  assert.equal(groups[0].length, 4);
  assert.deepEqual(groups[0].map(function (item) { return item.row; }),
    ['#L533', '#L540', '#L548', '#L556']);
});

test('one name in one clause is one group', () => {
  // Three occurrences of `C`, all of clause 3: one group of three, in the order the
  // page writes them (spec §6.3, §9).
  const items = [
    variableItem('C', 3),
    variableItem('C', 3),
    variableItem('C', 3),
  ];
  assert.deepEqual(variableGroupsOf(items), [['C 3', 'C 3', 'C 3']]);
});

test('one name in two clauses is two groups', () => {
  // A variable is the clause's, not the file's, and a group of one is a group.
  const items = [variableItem('C', 1), variableItem('C', 2)];
  assert.deepEqual(variableGroupsOf(items), [['C 1'], ['C 2']]);
});

test('the variable groups keep document order', () => {
  // In the order the page writes them, not sorted: `B` of the second clause comes
  // before `A` of the first, because that is where the page writes them.
  const items = [
    variableItem('B', 2),
    variableItem('A', 1),
    variableItem('B', 2),
    variableItem('A', 1),
  ];
  assert.deepEqual(variableGroupsOf(items),
    [['B 2', 'B 2'], ['A 1', 'A 1']]);
});

test('a run with no clause number is in no group', () => {
  // A `_` has no `data-occ`, so the glue never projects it. An item whose number is
  // no clause number — a `0`, an empty attribute, a word — is in no group either.
  assert.deepEqual(variableGroups([]), []);
  assert.deepEqual(variableGroupsOf([variableItem('_', 0), variableItem('C', NaN)]),
    []);
  assert.deepEqual(variableGroupsOf([variableItem('C', 1), variableItem('C', NaN)]),
    [['C 1']]);
});

test('the card goes above the rows it points at, and covers neither', () => {
  // A local use on line 540 that points at the binder on line 527: the card goes
  // above the binder, so the reader keeps both rows in view (spec §9).
  const rows = [box(600, 620, 40), box(400, 420, 40)];
  const at = cardPlacement(rows, card, view);
  assert.equal(at.y, 400 - 20 - 4);
  assert.equal(clearOf(rows, at, card), true);
});

test('with no room above, the card goes below the lower row', () => {
  const rows = [box(6, 26, 40), box(30, 50, 40)];
  const at = cardPlacement(rows, card, view);
  assert.equal(at.y, 54);
  assert.equal(clearOf(rows, at, card), true);
});

test('a card with room on neither side is pushed back, and may cover code', () => {
  // The one corner the placement cannot win: a card taller than the room above the
  // rows and below them. It takes the roomier side's edge and is clamped into the
  // window like `x` is, so it can lie over a row — never off screen, which no reader
  // could read at all (spec §9).
  const rows = [box(300, 320, 40), box(480, 500, 40)];
  const tall = { width: 200, height: 700 };
  const roomier = cardPlacement(rows, tall, view);
  assert.equal(roomier.y, 800 - 700 - 4);   // 300 above and 300 below: the lower edge
  assert.equal(clearOf(rows, roomier, tall), false);
  const huge = { width: 200, height: 900 };
  const pushed = cardPlacement(rows, huge, view);
  assert.equal(pushed.y, 4);                // 800 - 900 - 4 would be off screen
  assert.equal(clearOf(rows, pushed, huge), false);
});

test('the card stays inside the window on both axes', () => {
  // A card wider than the window is pinned to the left margin, and one near the
  // right edge is pushed back by its own width.
  const right = cardPlacement([box(400, 420, 900)], { width: 400, height: 20 }, view);
  assert.equal(right.x, 1000 - 400 - 4);
  assert.equal(right.y, 400 - 20 - 4);
  const wide = cardPlacement([box(400, 420, 0)], { width: 1200, height: 20 }, view);
  assert.equal(wide.x, 4);
  // A link at the very top has no room above it, so its card goes below it.
  const top = cardPlacement([box(2, 22, 0)], card, view);
  assert.equal(top.y, 26);
  assert.equal(clearOf([box(2, 22, 0)], top, card), true);
});
