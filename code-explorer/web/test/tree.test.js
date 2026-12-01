'use strict';
// The tree's logic without a page (spec §9, §12). node's own runner, no
// packages, no browser.

const test = require('node:test');
const assert = require('node:assert/strict');

const { treeState } = require('../script.js');

// What a page the tree can't mark gives: no href, nothing open.
const none = null;

// A path deep enough to need several directories open.
const deep = 'src/bench/b/b-aeson-generic/types/b-aeson-generic-types.cabal.html';

test('a file two directories down opens both', () => {
  assert.deepEqual(treeState('src/vhc/backend/lower.sls.html'), {
    href: 'src/vhc/backend/lower.sls.html',
    open: ['d:vhc', 'd:vhc/backend'],
  });
});

test('a file at the root opens nothing', () => {
  assert.deepEqual(treeState('src/Makefile.html'), {
    href: 'src/Makefile.html',
    open: [],
  });
});

test('a file one directory down opens that directory', () => {
  assert.deepEqual(treeState('src/vhc/std.sls.html'), {
    href: 'src/vhc/std.sls.html',
    open: ['d:vhc'],
  });
});

test('no page name is the empty state', () => {
  for (const current of ['', undefined, null, 42]) {
    assert.deepEqual(treeState(current), none, 'current: ' + String(current));
  }
});

test('a name that is not a page name is the empty state', () => {
  const names = [
    'vhc/std.sls',
    'tree.html',
    'srcx/a.html',
    'src/a.sls.htm',
    'src/../index.html',
    'src/a//b.html',
  ];
  for (const current of names) {
    assert.deepEqual(treeState(current), none, 'current: ' + current);
  }
});

test('a deep file opens every directory above it, in order', () => {
  const state = treeState(deep);
  assert.deepEqual(state.open, [
    'd:bench',
    'd:bench/b',
    'd:bench/b/b-aeson-generic',
    'd:bench/b/b-aeson-generic/types',
  ]);
  assert.equal(state.href, deep);
});
