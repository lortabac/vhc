'use strict';
// The tree's filter and the crumbs behind it, without a page (spec §9, D39): the
// directory a crumb names, the ids to open on the way to it, and what one query
// keeps and opens in the tree. node's own runner, no packages, no browser, no DOM.

const test = require('node:test');
const assert = require('node:assert/strict');

const { dirOf, openChain, filterTree } = require('../script.js');

// Four entries of tree.html as the glue projects them: two directories and the
// files beside them, one of the files at the root where no directory holds it.
const items = [
  { id: 'd:vhc', path: 'vhc', isDir: true },
  { id: 'd:vhc/backend', path: 'vhc/backend', isDir: true },
  { id: 'src/vhc/backend/lower.sls.html', path: 'vhc/backend/lower.sls', isDir: false },
  { id: 'src/vhc/backend/rep.sls.html', path: 'vhc/backend/rep.sls', isDir: false },
  { id: 'src/Makefile.html', path: 'Makefile', isDir: false },
];

test('a crumb names a directory, at any depth', () => {
  // The href a page at depth 3 writes, the same one at depth 1, and the two links
  // that name no directory at all: the home link and a line anchor (§4.1, §8).
  assert.equal(dirOf('../../../index.html#d:vhc/backend'), 'vhc/backend');
  assert.equal(dirOf('index.html#d:vhc'), 'vhc');
  assert.equal(dirOf('index.html'), null);
  assert.equal(dirOf('../src/vhc/std.sls.html#L12'), null);
  assert.equal(dirOf('index.html#d:'), null);
});

test('the chain to a directory is outermost first', () => {
  assert.deepEqual(openChain('vhc/backend'), ['d:vhc', 'd:vhc/backend']);
  assert.deepEqual(openChain('vhc'), ['d:vhc']);
  assert.deepEqual(openChain(''), []);
});

test('a query keeps a match and the directories above it, and opens them', () => {
  const answer = filterTree(items, 'lower');
  assert.deepEqual(answer.keep.slice().sort(),
    ['d:vhc', 'd:vhc/backend', 'src/vhc/backend/lower.sls.html'].sort());
  assert.deepEqual(answer.open, ['d:vhc', 'd:vhc/backend']);
});

test('a file at the root needs no directory opened', () => {
  const answer = filterTree(items, 'Makefile');
  assert.deepEqual(answer.keep, ['src/Makefile.html']);
  assert.deepEqual(answer.open, []);
});

test('a query matching nothing keeps nothing', () => {
  const answer = filterTree(items, 'zzz');
  assert.deepEqual(answer.keep, []);
  assert.deepEqual(answer.open, []);
});

test('an empty query keeps everything and opens nothing', () => {
  const answer = filterTree(items, '');
  assert.equal(answer.keep.length, items.length);
  assert.deepEqual(answer.open, []);
  assert.deepEqual(filterTree(items, '   ').keep.length, items.length);
});

test('case is folded on both sides', () => {
  // The path as the tree spells it, the query as a reader types it.
  assert.deepEqual(filterTree(items, 'LOWER').keep.slice().sort(),
    filterTree(items, 'lower').keep.slice().sort());
  const upper = filterTree(
    [{ id: 'src/a/B.sls.html', path: 'a/B.sls', isDir: false }], 'b.sls');
  assert.deepEqual(upper.keep, ['src/a/B.sls.html']);
});

test('after a filter, the cleared tree keeps every entry a crumb opens', () => {
  // The sequence a crumb click runs while the box holds text (spec §9, D39): the
  // query comes off first, so nothing the chain opens is hidden when it opens, and
  // the mark never lands on a directory the filter is keeping out of sight.
  assert.equal(filterTree(items, 'lower').keep.indexOf('d:vhc/backend') >= 0, true);
  const cleared = filterTree(items, '');
  for (const id of openChain('vhc/backend')) {
    assert.equal(cleared.keep.indexOf(id) >= 0, true);
  }
});

test('a query opens only the directories on the way to its match', () => {
  // Two sibling directories, one match in each second one: the other directory is
  // neither kept nor opened, so a search shows one branch of the tree and no more.
  const wide = [
    { id: 'd:vhc', path: 'vhc', isDir: true },
    { id: 'd:vhc/backend', path: 'vhc/backend', isDir: true },
    { id: 'src/vhc/backend/lower.sls.html', path: 'vhc/backend/lower.sls', isDir: false },
    { id: 'd:vhc/chr', path: 'vhc/chr', isDir: true },
    { id: 'src/vhc/chr/core.chr.html', path: 'vhc/chr/core.chr', isDir: false },
  ];
  const answer = filterTree(wide, 'core');
  assert.deepEqual(answer.keep.slice().sort(),
    ['d:vhc', 'd:vhc/chr', 'src/vhc/chr/core.chr.html'].sort());
  assert.deepEqual(answer.open, ['d:vhc', 'd:vhc/chr']);
});
