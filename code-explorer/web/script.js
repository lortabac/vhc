// The sidebar's part of the explorer: the script that tree.html loads
// (spec §4.1, §9). With scripts on it opens the path of the page in the
// frame, marks that page's link and scrolls the tree to it. With scripts
// off the tree is plain markup and needs none of this.

'use strict';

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

// node --test loads this file as a module and takes the pure part; a
// browser has no module, so it runs the glue (spec §9, §12).
if (typeof module !== 'undefined' && module.exports) {
  module.exports = { treeState: treeState };
} else {
  markCurrentPage();
}
