// The explorer's script: the comfort the pages ask of one plain file (spec
// §4.1, §9). With scripts on, a file's page grows the search box in its
// header and tree.html opens the path of the page beside it. With scripts off
// none of this runs, and no page holds a control that would need it (D15).

'use strict';

// The pure core: what matches, in what order, and where a row points. No
// document, no window, no location, so node --test runs it without a page
// (spec §9, §12), and the tree's filter will ask the same functions (D39).

// What a name is worth for a query (spec §9): 3 for the whole name, 2 for a
// name the query opens, 1 for one the query sits inside, and null for a name it
// does not find. Case is folded both ways, and a query of nothing but spaces is
// no query: a stray space must not list the run.
function score(query, name) {
  if (typeof query !== 'string' || typeof name !== 'string') return null;
  const want = query.trim().toLowerCase();
  if (want === '') return null;
  const whole = name.toLowerCase();
  if (whole === want) return 3;
  if (whole.startsWith(want)) return 2;
  if (whole.includes(want)) return 1;
  return null;
}

// The best `limit` rows for a query (spec §9), best score first; a tie goes to
// the shorter name, then to the name's own order, then to the file's, so one
// query gives one list in every run and in both halves of D39. A row is one
// line of assets/names.js: [name, kind, path, anchor]. No limit asks for every
// hit — the tree's filter (§9, D39) calls this with two arguments, and a
// silent empty list would read as no match. Nothing matching, or a limit of
// none left, is the empty list.
function rank(query, rows, limit) {
  const found = [];
  for (const row of rows) {
    if (!Array.isArray(row)) continue;
    const value = score(query, row[0]);
    if (value !== null) found.push({ row: row, value: value });
  }
  found.sort(function (first, second) {
    if (first.value !== second.value) return second.value - first.value;
    const one = first.row[0];
    const other = second.row[0];
    if (one.length !== other.length) return one.length - other.length;
    if (one !== other) return one < other ? -1 : 1;
    if (first.row[2] !== second.row[2]) return first.row[2] < second.row[2] ? -1 : 1;
    return 0;
  });
  return found.slice(0, limit === undefined ? found.length : Math.max(0, limit))
    .map(function (hit) { return hit.row; });
}

// The href of a row's definition from a page standing at `prefix` (spec §9):
// prefix is what the page's own <script src> gives, so a page three directories
// down links its hits without being told where it is. The anchor is escaped
// already — (code-explorer anchor)'s encode-name writes %20 for a space when the
// anchor is minted, and names.js only escapes \, " and control characters — so
// nothing here may encode it a second time.
function hrefOf(prefix, row) {
  return prefix + 'src/' + row[2] + '.html#' + row[3];
}

// The tree's state for the page it sits next to (spec §4.1), as data:
// which link is the page's, and which directories to open. A directory's
// id is "d:" plus its path, as (code-explorer link) writes it. Pure: no
// document, no location, so node --test runs it without a page (§9, §12).
// null is a page the tree can't mark.
function treeState(current) {
  if (typeof current !== 'string') return null;
  if (current.slice(0, 4) !== 'src/' || current.slice(-5) !== '.html') return null;
  const parts = current.slice(4, -5).split('/');
  for (const part of parts) {
    if (part === '' || part === '.' || part === '..') return null;
  }
  let dir = '';
  const open = [];
  for (const part of parts.slice(0, -1)) {
    dir = dir === '' ? part : dir + '/' + part;
    open.push('d:' + dir);
  }
  return { href: current, open: open };
}

// The page glue: opens the current file's directories, marks its link and
// scrolls the tree to it. Runs only in the frame, never under node.
function markCurrentPage() {
  const state = treeState(new URLSearchParams(window.location.search).get('current') || '');
  if (!state) return;
  for (const id of state.open) {
    const node = document.getElementById(id);
    if (node) node.open = true;      // before measuring: a closed <details> has no layout
  }
  const links = document.querySelectorAll('.tree a[href]');
  for (const link of links) {
    if (link.getAttribute('href') === state.href) {
      link.classList.add('current');
      link.setAttribute('aria-current', 'page');
      link.scrollIntoView({ block: 'center' });
      return;
    }
  }
}

// The prefix the page stands at, taken from the script's own <script src>
// (spec §9): a page at any depth says "…/assets/script.js", which gives "…/".
// Read while the script runs, because document.currentScript is null once it is
// done — so no page has to tell the script where it is.
function scriptPrefix() {
  const script = document.currentScript;
  const src = script && script.getAttribute('src') ? script.getAttribute('src') : '';
  const at = src.lastIndexOf('assets/');
  return at < 0 ? '' : src.slice(0, at);
}

// The one <script> that brings the data, or null before the box's first keystroke
// (spec §9): the box holds it, so a second keystroke waits on the same element
// instead of loading names.js again. A load that fails lets the next keystroke
// ask again.
let namesLoad = null;

// Calls ready() once the data is there, loading it the first time it is asked
// for (spec §9): a page opened off the filesystem cannot fetch (§2), so the data
// arrives as a script that assigns one global.
function whenNames(prefix, ready) {
  if (window.VHC_NAMES) {
    ready();
    return;
  }
  if (namesLoad) {
    namesLoad.addEventListener('load', ready, { once: true });
    return;
  }
  const script = document.createElement('script');
  script.addEventListener('load', ready, { once: true });
  // A load that fails takes its element out of the document, listener and all:
  // a reader who keeps typing leaves no dead <script> behind per keystroke, and
  // the next keystroke asks again.
  script.addEventListener('error', function () {
    script.remove();
    namesLoad = null;
  });
  script.src = prefix + 'assets/names.js';
  namesLoad = script;
  document.head.appendChild(script);
}

// The hits for what the box holds (spec §9): at most twenty rows, each a link to
// the definition and, after it, the kind and the file as plain words.
function showHits(input, hits, prefix) {
  hits.textContent = '';
  for (const row of rank(input.value, window.VHC_NAMES, 20)) {
    const hit = document.createElement('li');
    const link = document.createElement('a');
    link.href = hrefOf(prefix, row);
    link.textContent = row[0];
    const meta = document.createElement('span');
    meta.className = 'kind';
    meta.textContent = row[1] + ' in ' + row[2];
    hit.appendChild(link);
    hit.appendChild(meta);
    hits.appendChild(hit);
  }
}

// The search box, built by the script rather than written in the page (spec §9,
// D15): a page with scripts off holds no control that would not work. It goes
// into the header after the name index's link — the run's other way in — and
// only on a page that has that link: tree.html loads this script too and is no
// file's page. One box to a header: a second script run, or the tree's own box
// (§9, D39), must not add another.
function buildBox(prefix) {
  const head = document.querySelector('header.head');
  if (!head) return;
  const names = head.querySelector('a.index');
  if (!names) return;
  if (head.querySelector('.box')) return;
  const box = document.createElement('div');
  box.className = 'box';
  const input = document.createElement('input');
  input.type = 'search';
  input.placeholder = 'Search names';
  input.setAttribute('aria-label', 'Search names');
  const hits = document.createElement('ul');
  hits.className = 'hits';
  box.appendChild(input);
  box.appendChild(hits);
  head.insertBefore(box, names.nextSibling);
  input.addEventListener('input', function () {
    whenNames(prefix, function () { showHits(input, hits, prefix); });
  });
  // Escape clears the query and the list and keeps the box focused: the reader
  // is done with this search, not with the box.
  input.addEventListener('keydown', function (event) {
    if (event.key !== 'Escape') return;
    input.value = '';
    hits.textContent = '';
  });
}

// What a page with scripts on runs: the tree marks the page beside it, and a
// file's page gains the box. The prefix is read here, once, while this script is
// still the document's currentScript.
function start() {
  markCurrentPage();
  buildBox(scriptPrefix());
}

// node --test loads this file as a module and takes the pure part; a
// browser has no module, so it runs the glue (spec §9, §12).
if (typeof module !== 'undefined' && module.exports) {
  module.exports = { treeState: treeState, score: score, rank: rank, hrefOf: hrefOf };
} else {
  start();
}
