/* Graphos Studio port glue (studio-app-shell).
 *
 * All application state lives in the Elm Model; this file holds ONLY the
 * vis-network handle and its datasets (renderer state, not app state), plus
 * the localStorage bridge. Rendering commands arrive on `toRenderer`;
 * interaction events go back on `fromRenderer`.
 */
(function () {
  "use strict";

  var STORAGE_PREFIX = "graphos-studio:";

  // ── Flags: localStorage snapshot + OS theme preference ──────────────────
  var stored = {};
  try {
    for (var i = 0; i < localStorage.length; i++) {
      var key = localStorage.key(i);
      if (key && key.indexOf(STORAGE_PREFIX) === 0) {
        try {
          stored[key] = JSON.parse(localStorage.getItem(key));
        } catch (_e) {
          /* unparseable entry: skip */
        }
      }
    }
  } catch (_e) {
    /* storage unavailable (private mode): boot with empty snapshot */
  }

  var app = Elm.Main.init({
    node: document.getElementById("app"),
    flags: {
      stored: stored,
      now: Date.now(),
      osDark:
        window.matchMedia &&
        window.matchMedia("(prefers-color-scheme: dark)").matches,
    },
  });

  // ── Persistence port ─────────────────────────────────────────────────────
  // A failed write (quota, private mode) reports what storage really holds
  // for the key, so the Elm view of storage never claims an unsaved value.
  function storedValue(key) {
    try {
      var raw = localStorage.getItem(key);
      return raw === null ? null : JSON.parse(raw);
    } catch (_e) {
      return null;
    }
  }

  app.ports.persist.subscribe(function (msg) {
    try {
      localStorage.setItem(msg.key, JSON.stringify(msg.value));
    } catch (_e) {
      app.ports.storageChanged.send({
        key: msg.key,
        value: storedValue(msg.key),
        failed: true,
      });
    }
  });

  // Another tab changed a Studio key: keep the Elm view of storage in step.
  window.addEventListener("storage", function (e) {
    if (e.key && e.key.indexOf(STORAGE_PREFIX) === 0) {
      var value = null;
      try {
        value = e.newValue === null ? null : JSON.parse(e.newValue);
      } catch (_e) {
        return;
      }
      app.ports.storageChanged.send({ key: e.key, value: value });
    }
  });

  // ── Renderer port ────────────────────────────────────────────────────────
  var network = null; // the ONLY state here: the renderer handle
  var nodesDataset = null;
  var edgesDataset = null;
  // Renderer mode from the last tuning: keep simulating instead of freezing
  // after stabilisation (live-render-tuning "physics on").
  var livePhysics = false;
  // True between the start of a stabilisation and its end: a tweak that moves
  // no physics parameter must not freeze a layout that is still settling.
  var stabilizing = false;

  function freezeUnlessLive() {
    stabilizing = false;
    if (!livePhysics && network) {
      network.setOptions({ physics: { enabled: false } });
    }
  }

  function ensureNetwork(canvasTokens) {
    var container = document.getElementById("graph-canvas");
    if (!container) {
      return null;
    }
    if (network) {
      return network;
    }
    nodesDataset = new vis.DataSet([]);
    edgesDataset = new vis.DataSet([]);
    network = new vis.Network(
      container,
      { nodes: nodesDataset, edges: edgesDataset },
      {
        physics: {
          solver: "forceAtlas2Based",
          stabilization: { iterations: 150 },
        },
        interaction: {
          hover: true,
          tooltipDelay: 200,
          hideEdgesOnDrag: true,
        },
        nodes: {
          scaling: { min: 8, max: 42 },
          font: { color: canvasTokens.label, size: 12 },
        },
        edges: {
          color: { color: canvasTokens.edge },
          smooth: false,
          arrows: {},
        },
      }
    );
    network.on("click", function (params) {
      if (params.nodes.length > 0) {
        app.ports.fromRenderer.send({ tag: "click", id: String(params.nodes[0]) });
      } else {
        app.ports.fromRenderer.send({ tag: "clickBackground" });
      }
    });
    network.once("stabilizationIterationsDone", freezeUnlessLive);
    // a settled simulation is no longer stabilising (a data swap does not
    // always end with stabilizationIterationsDone)
    network.on("stabilized", function () {
      stabilizing = false;
    });
    return network;
  }

  // Live tuning (live-render-tuning): options on the running network and an
  // in-place restyle of the rendered nodes. No clear, no re-add, no re-mount,
  // so positions and the selection survive.
  function applyTuning(msg) {
    if (!network) {
      return;
    }
    livePhysics = !!msg.livePhysics;
    network.setOptions(msg.options);
    if (msg.nodes && msg.nodes.length) {
      nodesDataset.update(msg.nodes);
    }
    if (msg.freeze) {
      // live physics turned off: positions freeze now, whatever is running
      stabilizing = false;
      network.setOptions({ physics: { enabled: false } });
    } else if (livePhysics) {
      network.setOptions({ physics: { enabled: true } });
    } else if (msg.restabilize) {
      // a physics parameter moved: let the layout adjust, then freeze again
      // as after any stabilisation
      network.setOptions({ physics: { enabled: true } });
      if (!stabilizing) {
        stabilizing = true;
        network.once("stabilizationIterationsDone", freezeUnlessLive);
        network.stabilize(150);
      }
    } else if (!stabilizing) {
      // physics turned off, or a visual change on a settled layout
      network.setOptions({ physics: { enabled: false } });
    }
    // otherwise the stabilisation under way ends with its own freeze
  }

  app.ports.toRenderer.subscribe(function (msg) {
    // The canvas div is rendered by Elm; wait one frame so it exists.
    requestAnimationFrame(function () {
      if (msg.tag === "tune") {
        applyTuning(msg);
        return;
      }
      if (msg.tag !== "render") {
        return;
      }
      var net = ensureNetwork(msg.canvas);
      if (!net) {
        return;
      }
      var container = document.getElementById("graph-canvas");
      container.style.background = msg.canvas.bg;
      livePhysics = !!msg.livePhysics;
      if (msg.options) {
        net.setOptions(msg.options);
      }
      stabilizing = true;
      net.setOptions({
        physics: { enabled: true, stabilization: { iterations: 150 } },
        nodes: { font: { color: msg.canvas.label } },
        edges: { color: { color: msg.canvas.edge } },
      });
      nodesDataset.clear();
      nodesDataset.add(msg.nodes);
      edgesDataset.clear();
      edgesDataset.add(msg.edges);
      if (msg.selected) {
        try {
          net.selectNodes([msg.selected]);
        } catch (_e) {
          /* selected node filtered out: ignore */
        }
      }
      net.once("stabilizationIterationsDone", function () {
        freezeUnlessLive();
        if (msg.fit) {
          net.fit({ animation: false });
        }
      });
    });
  });

  // ── Focus-trap port ────────────────────────────────────────────────────
  // JS owns native-Tab prevention and focus movement; Elm owns the stop index.
  // openDialog captures the active element (restored on close), moveFocus moves
  // to a CSS selector computed by Studio.DialogFocus, restoreFocus hands focus
  // back. The Elm side only ever *dispatches* the stop; this file performs it.
  var dialogTrap = null;
  var capturedElement = null;

  function dialogRoot() {
    return document.getElementById("studio-dialog");
  }

  function withinDialog(el) {
    return el && el.closest && el.closest("#studio-dialog");
  }

  function detachTabTrap() {
    var root = dialogRoot();
    if (root && dialogTrap) {
      root.removeEventListener("keydown", dialogTrap);
      dialogTrap = null;
    }
  }

  function handleKeydown(e) {
    // Trap Tab / Shift+Tab: never let the browser move focus outside the modal.
    if (e.key === "Tab") {
      e.preventDefault();
      e.stopPropagation();
    }
  }

  function focusBySelector(selector) {
    try {
      var el = document.querySelector(selector);
      if (el && typeof el.focus === "function") {
        el.focus();
      }
    } catch (_e) {
      /* selector matched nothing: leave focus untouched */
    }
  }

  app.ports.openDialog.subscribe(function (msg) {
    // Remember what had focus so restoreFocus can return to it on close.
    capturedElement = document.activeElement;
    detachTabTrap();
    requestAnimationFrame(function () {
      var root = dialogRoot();
      if (!root) {
        return;
      }
      dialogTrap = handleKeydown;
      root.addEventListener("keydown", dialogTrap);
      var sel = msg.stops && msg.stops[msg.index] ? msg.stops[msg.index] : "";
      focusBySelector(sel);
    });
  });

  app.ports.moveFocus.subscribe(function (selector) {
    focusBySelector(selector);
  });

  app.ports.restoreFocus.subscribe(function () {
    detachTabTrap();
    try {
      if (capturedElement && typeof capturedElement.focus === "function") {
        capturedElement.focus();
      }
    } catch (_e) {
      /* restore is best-effort */
    }
    capturedElement = null;
  });
})();
