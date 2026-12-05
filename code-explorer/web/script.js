// The explorer's script: the comfort the pages ask of one plain file (spec
// §4.1, §9). With scripts on, a file's page grows the search box in its
// header and tree.html opens the path of the page beside it. With scripts off
// none of this runs, and no page holds a control that would need it (D15).

'use strict';

// The pure core: what matches, in what order, and where a row points. No
// document, no window, no location, so node --test runs it without a page
// (spec §9, §12). The tree's filter is a pure function here too, but it asks
// `score` nothing: filtering a path is another question (D39).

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

// The box's `limit` best rows for a query (spec §9), best score first; a tie
// goes to the shorter name, then to the name's own order, then to the file's, so
// one query gives one list in every run. A row is one line of assets/names.js:
// [name, kind, path, anchor]. The box passes its twenty and is the only caller —
// the tree's filter asks a different question and asks it of `filterTree` (D39) —
// so `limit` is no optional: a second form of the call would be a road nothing
// walks. Nothing matching, or a limit of none left, is the empty list.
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
  return found.slice(0, Math.max(0, limit)).map(function (hit) { return hit.row; });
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

// The items of one group each, keyed by the words `key` gives: one group per key,
// in the order the keys first appear, and each group keeps the order its items
// arrived in. `key` returns null for an item that belongs to no group. The two
// groupings below are this one and nothing else (spec §9).
function groupsBy(items, key) {
  const groups = [];
  const byKey = new Map();
  for (const item of items) {
    const words = key(item);
    if (!words) continue;
    const id = JSON.stringify(words);
    let group = byKey.get(id);
    if (!group) {
      group = [];
      byKey.set(id, group);
      groups.push(group);
    }
    group.push(item);
  }
  return groups;
}

// The groups a page's local names make (spec §9, D32): one group per name in one
// scope, the binder first and its uses after it in document order. An item is one
// `a.use.local` of the page: the row it goes to (`href`), the name it spells, the
// row it stands in (`row`), and whether it is a local at all. A group is keyed by
// the href and the name together — a binder and its uses share both, two locals of
// one name in two scopes share neither, and two names bound on one line differ in
// the name. A top-level use joins nothing: a file's top level is no scope. The
// binder is the item whose href is its own row, since its link goes to the line it
// stands on; a row that holds a binder and a use of it is two such items and the
// first of them takes the place, the group being the same either way; a group with
// no such item keeps document order, none of its items saying which one binds. A
// YCHR variable is no local — it has no link and no binder — and `variableGroups`
// is what groups it.
function occurrences(items) {
  const groups = groupsBy(items, function (item) {
    if (!item || !item.local) return null;
    return [item.href, item.name];
  });
  for (const group of groups) {
    const binder = group.findIndex(function (item) { return item.href === item.row; });
    if (binder > 0) group.unshift(group.splice(binder, 1)[0]);
  }
  return groups;
}

// The groups a page's YCHR variables make (spec §9, §6.3): one group per name in
// one clause. An item is one `span.tok.variable[data-occ]`: the number of the
// clause it stands in and the name the occurrence spells. A group of one is a
// group, since a name a clause writes once still marks on hover. An item whose
// clause is no clause number — a `0`, a missing attribute, a word — is in no
// group: there is nothing to group it by.
function variableGroups(items) {
  return groupsBy(items, function (item) {
    if (!item || !(item.clause >= 1)) return null;
    return [item.clause, item.name];
  });
}

// The directory a crumb's href names (spec §9, D39): `../../../index.html#d:vhc`
// and `index.html#d:vhc/backend` name one, and an href with no `#d:` fragment names
// none — which is every other link on a page, and `null` is what keeps this away
// from them.
function dirOf(href) {
  if (typeof href !== 'string') return null;
  const at = href.indexOf('#d:');
  if (at < 0) return null;
  const dir = href.slice(at + 3);
  return dir === '' ? null : dir;
}

// The ids of the directories above a path, outermost first (spec §9): a file in
// `vhc/backend` opens `d:vhc` and then `d:vhc/backend`, and a directory's own id is
// no ancestor of itself. A path with an empty component has no ids, since the tree
// spells none.
function ancestorIds(path) {
  const parts = path.split('/');
  const ids = [];
  let at = '';
  for (let i = 0; i < parts.length - 1; i += 1) {
    if (parts[i] === '') return [];
    at = at === '' ? parts[i] : at + '/' + parts[i];
    ids.push('d:' + at);
  }
  return ids;
}

// The tree ids to open on the way to a directory, outermost first (spec §9):
// `vhc/backend` opens `d:vhc` and then `d:vhc/backend`, the directory itself
// included, since a reader who followed a crumb wants to see inside it.
function openChain(dir) {
  if (typeof dir !== 'string' || dir === '') return [];
  const ids = [];
  let at = '';
  for (const part of dir.split('/')) {
    if (part === '') return [];
    at = at === '' ? part : at + '/' + part;
    ids.push('d:' + at);
  }
  return ids;
}

// What a query keeps and opens in the tree (spec §9, D39). An item is one entry of
// the tree — `{id, path, isDir}` — and a query keeps the entries whose path holds
// it, case folded, plus every directory on the way to one; those are the directories
// it opens too, so no match is ever inside a closed <details>. An empty query keeps
// everything and opens nothing, and a query that matches nothing keeps nothing. It
// asks `score` nothing: that ranks a name against a query, while a filter asks
// whether a path holds the text, which is a different question with a different
// answer ("vhc/std" is no name at all, and every file under `vhc` holds `vhc`).
function filterTree(items, query) {
  const want = typeof query === 'string' ? query.trim().toLowerCase() : '';
  if (want === '') {
    return { open: [], keep: items.map(function (item) { return item.id; }) };
  }
  const known = new Set();
  for (const item of items) {
    if (item && typeof item.id === 'string') known.add(item.id);
  }
  const kept = new Set();
  const opened = new Set();
  for (const item of items) {
    if (!item || typeof item.path !== 'string') continue;
    if (item.path.toLowerCase().indexOf(want) < 0) continue;
    kept.add(item.id);
    for (const id of ancestorIds(item.path)) {
      if (!known.has(id)) continue;      // no such entry: nothing to keep or to open
      kept.add(id);
      opened.add(id);
    }
  }
  return { open: Array.from(opened), keep: Array.from(kept) };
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
  return { href: current, open: ancestorIds(parts.join('/')) };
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

// The group of nodes a hovered link or variable belongs to, or null (spec §9,
// D32, §6.3). The page's `a.use.local` links and its `span.tok.variable[data-occ]`
// occurrences are projected into the items the pure part wants — a link's row,
// name and row it stands in, which is its own when it is the binder; a variable's
// clause number and name — with a map back to the elements, since a group is
// marked through its nodes. Each projection gives the words it is grouped by, or
// null for the other kind's items. Built once: the markup does not change under
// the script, and a page of three thousand names is no place for a pass per
// hover.
let hoverGroups = null;

function groupOf(node) {
  if (!hoverGroups) {
    const items = [];
    const elements = new Map();
    for (const el of document.querySelectorAll('a.use.local, span.tok.variable[data-occ]')) {
      let item;
      if (el.matches('a.use.local')) {
        const row = el.closest('.line');
        item = {
          href: el.getAttribute('href') || '',
          name: el.textContent,
          local: true,
          row: row && row.id ? '#' + row.id : '',
        };
      } else {
        item = { clause: Number(el.getAttribute('data-occ')), name: el.textContent };
      }
      items.push(item);
      elements.set(item, el);
    }
    const groups = [];
    for (const group of occurrences(items)) groups.push(group);
    for (const group of variableGroups(items)) groups.push(group);
    hoverGroups = new Map();
    for (const group of groups) {
      const nodes = group.map(function (item) { return elements.get(item); });
      for (const el of nodes) hoverGroups.set(el, nodes);
    }
  }
  return hoverGroups.get(node) || null;
}

// The mark on the group of a hovered name (spec §9): a local's binder and every
// use of the same name take `occ`, and so does every occurrence of one variable
// name in one clause, so a reader sees how far a name reaches without reading the
// code twice. One group at a time, and leaving the node takes the mark away.
let marked = [];

function markGroup(node) {
  clearMark();
  const group = groupOf(node);
  if (!group) return;
  for (const el of group) el.classList.add('occ');
  marked = group;
}

function clearMark() {
  for (const el of marked) el.classList.remove('occ');
  marked = [];
}

// The card that stands in for the browser's tooltip (spec §9): one element, made
// when a reader first hovers a link and taken away on leaving it. One card at a
// time: building one hides the one that stands, so no link is left with the empty
// title a card gave it. The link's own `title` is emptied while the card shows, so
// the browser's tooltip cannot race it: empty is no tooltip, and the attribute
// stays, so [title] still finds the link the pointer is on and the text goes back
// when the card goes.
let card = null;
let cardFor = null;

// Where the card goes (spec §9), as numbers: the boxes it must keep clear of —
// the link's own, first, and the row it points at when the page has one — the
// card's own size (`size`), and the window's. It goes above the higher box when the
// window has room there and below the lower one when it has not, and with room on
// neither side it takes the roomier side's edge, the sticky header being no code.
// Both axes are clamped into the window, so a card at an edge is pushed back rather
// than anchored off screen; the cost is that a card with room on neither side, once
// pushed back, may lie over code — the one corner where "clear of the rows" gives
// way, since a card no reader can see is the worse answer.
function cardPlacement(rows, size, view) {
  let top = rows[0].top;
  let bottom = rows[0].bottom;
  let left = rows[0].left;
  for (const row of rows) {
    top = Math.min(top, row.top);
    bottom = Math.max(bottom, row.bottom);
    left = Math.min(left, row.left);
  }
  const room = 4;
  const above = top - size.height - room;
  const below = bottom + room;
  let y = above < room ? below : above;
  if (y >= room && y + size.height + room > view.height) {
    // No room on either side: the roomier edge, inside the window like `x`.
    y = top > view.height - bottom ? room : view.height - size.height - room;
  }
  y = Math.max(y, room);
  const x = Math.min(Math.max(left, room),
    Math.max(room, view.width - size.width - room));
  return { x: x, y: y };
}

// The card in place for a link (spec §9): the link's own box and, when its href
// is a fragment of this document that names an id here, the box of the row it
// points at — measured as the browser lays them out, since only the browser knows
// where a line of code ended up. A link to another page names no row here, and the
// link's box is inside its own row, so clearing the link clears the row it stands
// in: no href is needed to keep the card off the code under the pointer.
function placeCard(link, element) {
  const href = link.getAttribute('href') || '';
  const target = href.charAt(0) === '#' ? document.getElementById(href.slice(1)) : null;
  const rows = [link.getBoundingClientRect()];
  if (target) rows.push(target.getBoundingClientRect());
  const at = cardPlacement(rows,
    { width: element.offsetWidth, height: element.offsetHeight },
    { width: window.innerWidth, height: window.innerHeight });
  element.style.left = at.x + 'px';
  element.style.top = at.y + 'px';
}

function showCard(link) {
  hideCard();
  const title = link.getAttribute('title');
  if (!title) return;
  card = document.createElement('div');
  card.className = 'card';
  card.setAttribute('role', 'tooltip');
  card.textContent = title;
  document.body.appendChild(card);
  link.setAttribute('title', '');
  cardFor = { link: link, title: title };
  placeCard(link, card);
}

function hideCard() {
  if (!cardFor) return;
  cardFor.link.setAttribute('title', cardFor.title);
  cardFor = null;
  if (card) card.remove();
  card = null;
}

// The link or variable an event is about (spec §9): a local, which the mark
// follows, a variable's occurrence, which the mark follows too, or a link with a
// title, which the card shows. A local carries a title today, and the selector
// names it all the same, so the mark never depends on that staying true.
// Both are read inside `main`, a page's own body: `tree.html`'s links carry a
// title too — the path — and a card over the sidebar is noise where the browser's
// own tooltip says the same thing and says it where the pointer already is (D54).
function namedLinkOf(node) {
  if (!node || !node.closest) return null;
  return node.closest('main a.use.local, main a[title],' +
                      ' main span.tok.variable[data-occ]');
}

// What entering a link or a variable does (spec §9, §6.3): a local's or a
// variable's group takes the mark and a titled link gets the card. A variable has
// no `title`, so it takes the mark and `showCard` finds nothing to show. A use
// that is neither takes the mark away, so a mark never outlives the node that
// asked for it.
function enterLink(node) {
  if (node.matches('a.use.local, span.tok.variable[data-occ]')) markGroup(node);
  else clearMark();
  showCard(node);
}

function leaveLink() {
  clearMark();
  hideCard();
}

// The listeners (spec §9): one on the document rather than one per link, since a
// page of three thousand locals is no place for three thousand listeners. A tree
// page loads this script and finds nothing to do here, its links standing in no
// `main` and its box being the filter's (§9, D39).
function startLinks() {
  document.addEventListener('mouseover', function (event) {
    const link = namedLinkOf(event.target);
    if (!link || link.contains(event.relatedTarget)) return;
    enterLink(link);
  });
  document.addEventListener('mouseout', function (event) {
    const link = namedLinkOf(event.target);
    if (!link || link.contains(event.relatedTarget)) return;
    leaveLink();
  });
  // A click marks too (spec §9): a touch screen never hovers, and a press on a
  // local says which group it belongs to before the row it goes to is drawn.
  document.addEventListener('click', function (event) {
    const node = namedLinkOf(event.target);
    if (node) enterLink(node);
  });
  // A page that moves under a card the pointer never left is a card over the wrong
  // code, and a page restored from the browser's cache brings back a card with no
  // pointer on it (spec §9): both take the card away. Hiding is enough; the next
  // link the pointer enters sets a new one. A scroll inside a pane does not reach
  // the document, so the window takes it in the capture phase, where every scroll of
  // the page and of its panes passes.
  window.addEventListener('scroll', hideCard, true);
  window.addEventListener('resize', hideCard);
  window.addEventListener('pageshow', hideCard);
}

// The tree's entries as the filter wants them (spec §9, D39): a directory names
// its own path, since its id is `d:<path>`, and a file's link names its path in the
// `title` link writes beside it. `elements` is the way back from an id to the thing
// to hide, kept here so the pure part never holds a node.
function treeItems(tree) {
  const items = [];
  const elements = new Map();
  for (const dir of tree.querySelectorAll('details[id]')) {
    if (dir.id.slice(0, 2) !== 'd:') continue;
    const item = { id: dir.id, path: dir.id.slice(2), isDir: true };
    items.push(item);
    elements.set(item.id, dir);
  }
  for (const link of tree.querySelectorAll('a[href]')) {
    const item = {
      id: link.getAttribute('href') || '',
      path: link.getAttribute('title') || '',
      isDir: false,
    };
    items.push(item);
    elements.set(item.id, link);
  }
  return { items: items, elements: elements };
}

// The tree as one query leaves it (spec §9, D39): the entries the query keeps stay
// visible and every other one is hidden, and the directories on the way to a match
// open. Hiding a <details> hides what it holds, so one class on the element the
// filter names is enough, and an id the tree no longer holds is skipped rather than
// trusted: the markup and the model are two things.
function applyFilter(items, elements, query) {
  const answer = filterTree(items, query);
  const kept = new Set(answer.keep);
  for (const item of items) {
    const element = elements.get(item.id);
    if (element) element.classList.toggle('hidden', !kept.has(item.id));
  }
  for (const id of answer.open) {
    const node = document.getElementById(id);
    if (node) node.open = true;
  }
}

// A directory the crumbs named (spec §9, D39): its chain opens, the directory takes
// the mark and the frame scrolls to it, while the page the reader is on stays put.
// One mark at a time, since the last directory a reader came to is the one worth
// seeing. A name that spells no directory (`/`, `a//b`, a trailing slash) and an id
// this tree does not hold are both no directory, and neither moves anything.
function showDirectory(tree, dir) {
  const chain = openChain(dir);
  if (chain.length === 0) return;
  const nodes = [];
  for (const id of chain) {
    const node = document.getElementById(id);
    if (!node) return;
    nodes.push(node);
  }
  for (const marked of tree.querySelectorAll('details.reached')) {
    marked.classList.remove('reached');
  }
  for (const node of nodes) node.open = true;
  const last = nodes[nodes.length - 1];
  last.classList.add('reached');
  last.scrollIntoView({ block: 'center' });
}

// The tree document's part (spec §9, D15, D39): a box at the top of the frame that
// filters the paths as the reader types, Ctrl-K to reach it, Escape to clear it, and
// the two things a page asks of it down the frame's one channel. The box is built
// here rather than written in the page: with scripts off the tree is exactly the
// markup link writes.
//
// The filter opens directories to show a match, so the box puts back the open set the
// reader had before its first keystroke: taken once, restored on Escape and on a
// cleared box, so a directory opened by hand survives a search.
function startTree() {
  const tree = document.querySelector('nav.tree');
  if (!tree) return;
  const page = treeItems(tree);
  const head = document.querySelector('header.head');
  if (!head) return;                    // the box lives in the frame's header
  const box = document.createElement('div');
  box.className = 'tree-box';
  const input = document.createElement('input');
  input.type = 'search';
  input.placeholder = 'Filter paths';
  input.setAttribute('aria-label', 'Filter paths');
  box.appendChild(input);
  head.appendChild(box);

  let openBefore = null;

  // The open set as the reader left it: taken before the first query, and taken
  // again only after a restore, so a second search starts from the reader's own set
  // and never from the last search's.
  function rememberOpen() {
    if (openBefore) return;
    openBefore = new Set();
    for (const node of tree.querySelectorAll('details[id]')) {
      if (node.open) openBefore.add(node.id);
    }
  }

  function restoreOpen() {
    if (!openBefore) return;
    for (const node of tree.querySelectorAll('details[id]')) {
      node.open = openBefore.has(node.id);
    }
    openBefore = null;
  }

  function clearFilter() {
    applyFilter(page.items, page.elements, '');
    restoreOpen();
  }

  input.addEventListener('input', function () {
    if (input.value.trim() === '') {
      clearFilter();
      return;
    }
    rememberOpen();
    applyFilter(page.items, page.elements, input.value);
  });

  input.addEventListener('keydown', function (event) {
    if (event.key !== 'Escape') return;
    input.value = '';
    clearFilter();
  });

  // Ctrl-K reaches the box from this document (spec §9, D39). From a page, the key
  // arrives as a message instead, since one document cannot reach into another on
  // file://; the page's copy of this handler sends it.
  document.addEventListener('keydown', function (event) {
    if (!(event.ctrlKey || event.metaKey) || event.altKey) return;
    if (event.key !== 'k' && event.key !== 'K') return;
    event.preventDefault();
    input.focus();
  });

  // What a page asks the frame (spec §9, D39), as plain data and nothing else: open
  // the directory a crumb names, or take the keyboard. Only the page that holds this
  // frame may ask, and a message of any other shape is ignored rather than trusted.
  window.addEventListener('message', function (event) {
    if (event.source && event.source !== window.parent) return;
    const data = event.data;
    if (!data || typeof data !== 'object') return;
    if (typeof data.dir === 'string' && data.dir !== '') {
      // The box comes off before a directory opens (spec §9, D39): the filter would
      // hide what the crumbs reveal, and the restore that a later Escape ran would shut
      // the chain under the mark. Cleared first, the mark lands on an open directory.
      input.value = '';
      clearFilter();
      showDirectory(tree, data.dir);
    }
    if (data.focus === true) input.focus();
  });
}

// One message to the sidebar, and whether it went (spec §9, D39). A page opened over
// file:// and its frame are two documents of opaque origin, so neither can read the
// other and the message is the only road between them. false is a page with no frame
// and a browser that refused the send: the caller then leaves the default alone, and
// the crumb's own href — or the browser's own key — is the road a reader still has.
function askFrame(data) {
  const frame = document.querySelector('iframe.tree-frame');
  const target = frame ? frame.contentWindow : null;
  if (!target) return false;
  try {
    target.postMessage(data, '*');
  } catch (error) {
    return false;
  }
  return true;
}

// A crumb click, on a page (spec §9, D39): the crumb names a directory, so the click
// asks the sidebar to open and mark it, and the page stays where it is. What asks for
// the href instead is a click with a modifier, one that is no width-1 press — a
// double click counts twice, so it is not one — or a press of Enter on a focused
// crumb, which is a click of no width. The default goes only when the message went:
// otherwise the href is what happens, as it does with scripts off.
function startCrumbs() {
  document.addEventListener('click', function (event) {
    if (event.defaultPrevented) return;
    if (event.button !== 0 || event.detail !== 1) return;
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    const from = event.target;
    const link = from && from.closest ? from.closest('.head .crumbs a[href]') : null;
    if (!link) return;
    const dir = dirOf(link.getAttribute('href') || '');
    if (dir === null) return;
    if (askFrame({ dir: dir })) event.preventDefault();
  });

  // Ctrl-K from a page (spec §9, D39) is the frame's key: one document cannot focus
  // another's box, so the key travels as the message the box's own handler reads.
  document.addEventListener('keydown', function (event) {
    if (!(event.ctrlKey || event.metaKey) || event.altKey) return;
    if (event.key !== 'k' && event.key !== 'K') return;
    if (askFrame({ focus: true })) event.preventDefault();
  });
}

// What a page with scripts on runs: the tree marks the page beside it and takes the
// crumbs' messages, a file's page gains the box and its crumbs reach the tree, and a
// link tells what it is. The prefix is read here, once, while this script is still
// the document's currentScript.
function start() {
  markCurrentPage();
  buildBox(scriptPrefix());
  startLinks();
  startTree();
  startCrumbs();
}

// node --test loads this file as a module and takes the pure part; a
// browser has no module, so it runs the glue (spec §9, §12).
if (typeof module !== 'undefined' && module.exports) {
  module.exports = {
    treeState: treeState, score: score, rank: rank, hrefOf: hrefOf,
    occurrences: occurrences, variableGroups: variableGroups,
    cardPlacement: cardPlacement,
    dirOf: dirOf, openChain: openChain, filterTree: filterTree,
  };
} else {
  start();
}
