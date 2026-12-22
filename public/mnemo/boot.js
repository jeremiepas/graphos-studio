(function () {
  "use strict";
  var THEME_KEY = "graphos-studio:theme";
  var app = document.getElementById("app");

  // The theme the graph Studio stores, read under the same key. Storage can be
  // unavailable (private mode, denied cookies); the page then falls back to the
  // system preference instead of failing.
  function readStoredTheme() {
    try {
      var raw = localStorage.getItem(THEME_KEY);
      if (typeof raw !== "string") {
        return null;
      }
      var parsed = JSON.parse(raw);
      return typeof parsed === "string" ? parsed : null;
    } catch (_e) {
      return null;
    }
  }

  function prefersDark() {
    try {
      return !!(
        window.matchMedia &&
        window.matchMedia("(prefers-color-scheme: dark)").matches
      );
    } catch (_e) {
      return false;
    }
  }

  var elm = Elm.Mnemo.Main.init({
    node: app,
    flags: {
      storedTheme: readStoredTheme(),
      prefersDark: prefersDark(),
      origin: window.location.origin || "",
    },
  });

  // Store the theme the person chose, under the key the graph Studio reads.
  elm.ports.saveTheme.subscribe(function (theme) {
    try {
      localStorage.setItem(THEME_KEY, JSON.stringify(theme));
    } catch (_e) {
      /* quota/private mode: the choice still applies for this page */
    }
  });

  // The run row's copy action. Clipboard access is best-effort.
  elm.ports.copyString.subscribe(function (value) {
    try {
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(value);
      }
    } catch (_e) {
      /* denied clipboard: nothing to do */
    }
  });

  // The chat of a space (mnemo-space-chat): a POST whose answer is a stream
  // of Server-Sent Events, which Elm's Http cannot read as it arrives.
  // chat-stream.js posts it with the session cookie and the CSRF header and
  // hands each frame to Elm as data; one request per turn, abortable.
  var chatRequests = {};
  elm.ports.startChat.subscribe(function (request) {
    var stream = window.MnemoChatStream;
    if (!stream) {
      elm.ports.chatEvents.send({
        turn: request.turn,
        kind: "failed",
        message: "chat-stream.js did not load",
      });
      return;
    }
    chatRequests[request.turn] = stream.start(
      {
        fetch: window.fetch.bind(window),
        TextDecoder: window.TextDecoder,
        AbortController: window.AbortController,
      },
      request,
      function (message) {
        if (message.kind !== "frame") {
          delete chatRequests[request.turn];
        }
        elm.ports.chatEvents.send(message);
      }
    );
  });
  elm.ports.abortChat.subscribe(function (turn) {
    var running = chatRequests[turn];
    if (running) {
      running.abort();
      delete chatRequests[turn];
    }
  });
})();
