'use strict';
// The search box's logic without a page (spec §9, §12): what a query matches,
// what order the hits come in, and where a row points. node's own runner, no
// packages, no browser, no DOM.

const test = require('node:test');
const assert = require('node:assert/strict');

const { score, rank, hrefOf } = require('../script.js');

// Three rows of assets/names.js whose names answer one query three ways: the
// whole name, a name it opens, and a name it sits inside (spec §9).
const near = [
  ['lower-vcore', 'definition', 'vhc/backend/lower.sls', 'def:lower-vcore'],
  ['vcore-of', 'definition', 'vhc/backend/lower.sls', 'def:vcore-of'],
  ['vcore', 'definition', 'vhc/backend/codegen.sls', 'def:vcore'],
];

// The names rank gives, in order, for a query over rows.
function names(query, rows, limit) {
  return rank(query, rows, limit).map((row) => row[0]);
}

test('an exact name beats a name it opens, which beats one it sits inside', () => {
  assert.equal(score('vcore', 'vcore'), 3);
  assert.equal(score('vcore', 'vcore-of'), 2);
  assert.equal(score('vcore', 'lower-vcore'), 1);
  assert.deepEqual(names('vcore', near, 20), ['vcore', 'vcore-of', 'lower-vcore']);
});

test('a tie goes to the shorter name, then to the name itself', () => {
  const equal = [
    ['abcde', 'definition', 'a/b.sls', 'def:abcde'],
    ['abcfg', 'definition', 'a/c.sls', 'def:abcfg'],
    ['abcd', 'definition', 'a/d.sls', 'def:abcd'],
  ];
  // Three prefixes of one query: the shorter name first, and two of a length in
  // the name's own order, whatever order the rows arrive in.
  assert.deepEqual(names('abc', equal, 20), ['abcd', 'abcde', 'abcfg']);
  assert.deepEqual(names('abc', equal.slice().reverse(), 20), ['abcd', 'abcde', 'abcfg']);
});

test('one name in two files goes by the file', () => {
  const same = [
    ['dup', 'definition', 'vhc/b.sls', 'def:dup'],
    ['dup', 'definition', 'vhc/a.sls', 'def:dup'],
  ];
  const paths = (rows) => rank('dup', rows, 20).map((row) => row[2]);
  assert.deepEqual(paths(same), ['vhc/a.sls', 'vhc/b.sls']);
  assert.deepEqual(paths(same.slice().reverse()), ['vhc/a.sls', 'vhc/b.sls']);
});

test('case is folded both ways', () => {
  const rows = [
    ['LOWER-vcore', 'definition', 'vhc/backend/lower.sls', 'def:LOWER-vcore'],
  ];
  assert.deepEqual(names('lower', rows, 20), ['LOWER-vcore']);
  assert.deepEqual(names('LOWER', rows, 20), ['LOWER-vcore']);
  assert.equal(score('VcOrE', 'vcore'), 3);
});

test('an empty query gives no hits', () => {
  for (const query of ['', '   ', ' \t ']) {
    assert.deepEqual(rank(query, near, 20), [], 'query: ' + JSON.stringify(query));
    assert.equal(score(query, 'vcore'), null, 'query: ' + JSON.stringify(query));
  }
});

test('a query that matches no name gives no hits', () => {
  assert.deepEqual(rank('zzz', near, 20), []);
  assert.equal(score('zzz', 'vcore'), null);
});

test('the limit is honoured, and the best of them kept', () => {
  assert.deepEqual(names('vcore', near, 2), ['vcore', 'vcore-of']);
  assert.deepEqual(names('vcore', near, 0), []);
  assert.deepEqual(names('vcore', near, 20), ['vcore', 'vcore-of', 'lower-vcore']);
});

test('no limit asks for every hit', () => {
  // The tree's filter (§9, D39) ranks with two arguments: an empty list there
  // would read as no match, so no limit means all of them, and the order is the
  // same as a limit past the count.
  assert.deepEqual(rank('vcore', near).map((row) => row[0]),
    ['vcore', 'vcore-of', 'lower-vcore']);
  assert.deepEqual(rank('vcore', near, 99), rank('vcore', near));
  assert.deepEqual(rank('zzz', near), []);
});

test("a row's href is built from the page's own prefix", () => {
  const row = ['lower-vcore', 'definition', 'vhc/backend/lower.sls', 'def:lower-vcore'];
  assert.equal(hrefOf('../../../', row),
    '../../../src/vhc/backend/lower.sls.html#def:lower-vcore');
  assert.equal(hrefOf('', row), 'src/vhc/backend/lower.sls.html#def:lower-vcore');
});

test('an anchor already escaped stays as it is', () => {
  // The data holds the anchor escaped — (code-explorer anchor) mints it with
  // encode-name, which writes %20 for a space — so the href must not encode it
  // a second time (spec §9).
  const row = ['A Note', 'note', 'nested/decl.chr', 'def:A%20Note'];
  assert.equal(hrefOf('../../', row), '../../src/nested/decl.chr.html#def:A%20Note');
});
