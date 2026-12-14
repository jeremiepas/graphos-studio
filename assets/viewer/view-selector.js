/* Graphos view selector (json-graph-web-view, capability html-view-selector).
   Lists the view files `graphos serve` found in <dir>/views/ (GET api/views)
   and renders the chosen one (GET api/view?id=) on the existing viewer through
   window.graphosViewer.loadPayload. Inert on file://, without the API, or when
   no view exists: the embedded graph then behaves exactly as without this file.
   Loaded after viewer.js; it never delays the first render.
*/
(function (root) {
  'use strict';

  var PIPELINE_VALUE = '';
  var PIPELINE_TEXT = 'Pipeline graph (graph.json)';

  /** Only an http(s) document can reach the serve API. */
  function canQueryCatalog(location) {
    return !!location && (location.protocol === 'http:' || location.protocol === 'https:');
  }

  /** A catalog document as answered by GET /api/views. */
  function isCatalog(x) {
    return !!x && typeof x === 'object' && Array.isArray(x.views);
  }

  /** Options to show: the pipeline graph first, then one per catalog entry. */
  function selectorEntries(catalog) {
    var entries = [{ value: PIPELINE_VALUE, text: PIPELINE_TEXT, disabled: false, title: '' }];
    (catalog.views || []).forEach(function (v) {
      if (!v || typeof v.id !== 'string') return;
      var title = typeof v.title === 'string' && v.title.length ? v.title : v.id;
      if (v.valid === false) {
        entries.push({ value: v.id, text: title + ' (invalid)', disabled: true,
                       title: typeof v.error === 'string' ? v.error : 'invalid view' });
      } else {
        var counts = typeof v.nodes === 'number' && typeof v.edges === 'number'
          ? ' (' + v.nodes + ' nodes, ' + v.edges + ' edges)' : '';
        entries.push({ value: v.id, text: title + counts,
                       disabled: false, title: typeof v.source === 'string' ? v.source : '' });
      }
    });
    return entries;
  }

  /** Index of a string in an interning table, adding it when new. */
  function intern(table, index, s) {
    if (!(s in index)) {
      index[s] = table.length;
      table.push(s);
    }
    return index[s];
  }

  /**
   * Convert a canonical view ({id, title, nodes:[{id,label,group?,kind?,
   * source_file?,title?}], edges:[{from,to,relation}]}) into the interned
   * payload viewer.js expands. Aggregates are empty: the viewer renders flat.
   * A node's group is shown as its kind.
   */
  function viewToPayload(view) {
    var nodes = (view && view.nodes) || [];
    var edges = (view && view.edges) || [];
    var strings = [];
    // Prototype-free indexes: ids such as "constructor" or "__proto__" are plain keys.
    var files = [''], fileIdx = Object.create(null);
    var kinds = [''], kindIdx = Object.create(null);
    var relations = [], relIdx = Object.create(null);
    var idIdx = Object.create(null);
    var degree = Object.create(null);
    var edgeLabels = [];
    fileIdx[''] = 0;
    kindIdx[''] = 0;

    nodes.forEach(function (n, i) { idIdx[n.id] = i; strings.push(n.id); degree[n.id] = 0; });
    var outEdges = [];
    edges.forEach(function (e) {
      if (!(e.from in idIdx) || !(e.to in idIdx)) return; // the server never sends these
      degree[e.from] += 1;
      degree[e.to] += 1;
      outEdges.push([idIdx[e.from], idIdx[e.to], intern(relations, relIdx, e.relation || 'related')]);
      edgeLabels.push(typeof e.label === 'string' ? e.label : null);
    });
    var outNodes = nodes.map(function (n) {
      var kind = n.group != null ? String(n.group) : (n.kind != null ? String(n.kind) : '');
      return {
        label: n.label != null ? String(n.label) : n.id,
        file_idx: intern(files, fileIdx, n.source_file != null ? String(n.source_file) : ''),
        line: 0,
        community_id: -1,
        degree: degree[n.id],
        is_bridge: false,
        kind_idx: intern(kinds, kindIdx, kind),
        file_type: 0,
        source: null,
        title: typeof n.title === 'string' ? n.title : undefined
      };
    });
    return { nodes: outNodes, edges: outEdges, strings: strings, files: files,
             kinds: kinds, relations: relations, edge_labels: edgeLabels, aggregates: [] };
  }

  /** Header statistics line for a view. */
  function viewStats(view) {
    return (view.nodes || []).length + ' nodes, ' + (view.edges || []).length + ' edges (view '
      + view.id + ')';
  }

  var api = {
    canQueryCatalog: canQueryCatalog,
    isCatalog: isCatalog,
    selectorEntries: selectorEntries,
    viewToPayload: viewToPayload,
    viewStats: viewStats
  };

  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  if (!root || typeof root.document === 'undefined') return;
  root.graphosViewSelector = api;

  // -------------------------------------------------------------------------
  // Browser wiring
  // -------------------------------------------------------------------------

  function setError(el, msg) { if (el) el.textContent = msg || ''; }

  function fillSelect(select, entries) {
    while (select.firstChild) select.removeChild(select.firstChild);
    entries.forEach(function (e) {
      var opt = root.document.createElement('option');
      opt.value = e.value;
      opt.textContent = e.text;   // text only: titles never become markup
      opt.disabled = e.disabled;
      if (e.title) opt.title = e.title;
      select.appendChild(opt);
    });
    select.value = PIPELINE_VALUE;
  }

  function init() {
    var doc = root.document;
    var container = doc.getElementById('viewSelector');
    var select = doc.getElementById('viewSelect');
    var errorEl = doc.getElementById('viewSelectError');
    var viewer = root.graphosViewer;
    if (!container || !select || !viewer || typeof root.fetch !== 'function') return;
    if (!canQueryCatalog(root.location)) return;

    var titleEl = doc.getElementById('headerTitle');
    var statsEl = doc.querySelector('header .stats');
    var pipelineMeta = {
      title: titleEl ? titleEl.textContent : undefined,
      stats: statsEl ? statsEl.textContent : undefined,
      external: false
    };
    var current = PIPELINE_VALUE;
    var ticket = 0;

    root.fetch('api/views', { headers: { Accept: 'application/json' } })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (catalog) {
        if (!isCatalog(catalog) || catalog.views.length === 0) return;
        fillSelect(select, selectorEntries(catalog));
        container.hidden = false;
      })
      .catch(function () { /* no API: stay hidden */ });

    select.addEventListener('change', function () {
      var chosen = select.value;
      var mine = ++ticket;
      setError(errorEl, '');
      if (chosen === PIPELINE_VALUE) {
        current = chosen;
        viewer.loadPayload(viewer.embeddedPayload(), pipelineMeta);
        return;
      }
      root.fetch('api/view?id=' + encodeURIComponent(chosen), { headers: { Accept: 'application/json' } })
        .then(function (r) {
          return r.json().then(function (body) { return { ok: r.ok, status: r.status, body: body }; },
                               function () { return { ok: false, status: r.status, body: null }; });
        })
        .then(function (res) {
          if (mine !== ticket) return;
          if (!res.ok || !res.body || !Array.isArray(res.body.nodes)) {
            var msg = res.body && typeof res.body.error === 'string' ? res.body.error : ('HTTP ' + res.status);
            throw new Error(msg);
          }
          var view = res.body;
          viewer.loadPayload(viewToPayload(view), {
            title: typeof view.title === 'string' ? view.title : chosen,
            stats: viewStats(view),
            external: true
          });
          current = chosen;
        })
        .catch(function (err) {
          if (mine !== ticket) return;
          setError(errorEl, 'Cannot open view "' + chosen + '": ' + (err && err.message ? err.message : 'request failed'));
          select.value = current;
        });
    });
  }

  if (root.document.readyState === 'loading') {
    root.document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})(typeof window !== 'undefined' ? window : undefined);
