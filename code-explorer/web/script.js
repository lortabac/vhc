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
// YCHR variable has no name site until X4, so it joins nothing here — nothing is
// special-cased for it, and it groups the day it has one.
function occurrences(items) {
  const groups = [];
  const byKey = new Map();
  for (const item of items) {
    if (!item || !item.local) continue;
    const key = JSON.stringify([item.href, item.name]);
    let group = byKey.get(key);
    if (!group) {
      group = [];
      byKey.set(key, group);
      groups.push(group);
    }
    group.push(item);
  }
  for (const group of groups) {
    const binder = group.findIndex(function (item) { return item.href === item.row; });
    if (binder > 0) group.unshift(group.splice(binder, 1)[0]);
  }
  return groups;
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

// The group of links a local link belongs to, or null (spec §9, D32). The page's
// `a.use.local` anchors are projected into the items the pure part wants — the row
// each goes to, the name it spells, and the row it stands in, which is its own when
// it is the binder — with a map back to the elements, since a group is marked
// through its links. Built once: the markup does not change under the script, and a
// page of three thousand locals is no place for a pass per hover.
let linkGroups = null;

function groupOf(link) {
  if (!linkGroups) {
    const items = [];
    const links = new Map();
    for (const el of document.querySelectorAll('a.use.local')) {
      const row = el.closest('.line');
      const item = {
        href: el.getAttribute('href') || '',
        name: el.textContent,
        local: true,
        row: row && row.id ? '#' + row.id : '',
      };
      items.push(item);
      links.set(item, el);
    }
    linkGroups = new Map();
    for (const group of occurrences(items)) {
      const groupLinks = group.map(function (item) { return links.get(item); });
      for (const el of groupLinks) linkGroups.set(el, groupLinks);
    }
  }
  return linkGroups.get(link) || null;
}

// The mark on the group of a local (spec §9): its binder and every use of the same
// name take `occ`, so a reader sees how far a local reaches without reading the
// code twice. One group at a time, and leaving the link takes the mark away.
let marked = [];

function markGroup(link) {
  clearMark();
  const group = groupOf(link);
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

// The card in place for a link (spec §9): its own box and the box of the row it
// goes to, measured as the browser lays them out, since only the browser knows
// where a line of code ended up.
function placeCard(link, element) {
  const id = (link.getAttribute('href') || '').slice(1);
  const target = id === '' ? null : document.getElementById(id);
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

// The link an event is about (spec §9): a local, which the mark follows, or a link
// with a title, which the card shows. A local carries a title today, and the
// selector names it all the same, so the mark never depends on that staying true.
function namedLinkOf(node) {
  if (!node || !node.closest) return null;
  return node.closest('a.use.local, a[title]');
}

// What entering a link does (spec §9): a local's group takes the mark and a titled
// link gets the card. A use that is no local takes the mark away, so a mark never
// outlives the link that asked for it.
function enterLink(link) {
  if (link.matches('a.use.local')) markGroup(link);
  else clearMark();
  showCard(link);
}

function leaveLink() {
  clearMark();
  hideCard();
}

// The listeners (spec §9): one on the document rather than one per link, since a
// page of three thousand locals is no place for three thousand listeners. A tree
// page holds neither a local nor a titled link, so nothing it does finds one.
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
    const link = namedLinkOf(event.target);
    if (link && link.matches('a.use.local')) markGroup(link);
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

// What a page with scripts on runs: the tree marks the page beside it, a file's
// page gains the box, and a link tells what it is. The prefix is read here, once,
// while this script is still the document's currentScript.
function start() {
  markCurrentPage();
  buildBox(scriptPrefix());
  startLinks();
}

// node --test loads this file as a module and takes the pure part; a
// browser has no module, so it runs the glue (spec §9, §12).
if (typeof module !== 'undefined' && module.exports) {
  module.exports = {
    treeState: treeState, score: score, rank: rank, hrefOf: hrefOf,
    occurrences: occurrences, cardPlacement: cardPlacement,
  };
} else {
  start();
}
