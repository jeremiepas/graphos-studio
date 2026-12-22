/* The reading of `POST /api/chat` for the Mnemo page (mnemo-space-chat).

   Elm's Http cannot read a body while it arrives, so this file posts the
   request with fetch() and cuts the Server-Sent Events stream into frames. It
   parses nothing else: every frame goes to the Elm program as
   {turn, kind: "frame", event, data} with `data` still the JSON text the
   console wrote, and Elm decodes it. The other messages are
   {turn, kind: "refused", status, message} (the console answered 4xx/5xx before
   a stream), {turn, kind: "failed", message} (the network or the stream broke)
   and {turn, kind: "end"} (the body ended).

   The request carries the session cookie (same-origin) and the session's
   X-CSRF-Token. Nothing here builds HTML or evaluates text: a frame is data.
*/
(function (root) {
  "use strict";

  /** An incremental SSE parser: push() text chunks, onFrame gets each frame. */
  function createParser(onFrame) {
    var raw = ""; // text not yet normalised (may end with a lone "\r")
    var buffer = ""; // normalised text, "\n" line ends, not yet a whole frame

    function frameOf(block) {
      var event = "message";
      var data = [];
      var seen = false;
      block.split("\n").forEach(function (line) {
        if (line === "" || line.charAt(0) === ":") {
          return;
        }
        var colon = line.indexOf(":");
        var name = colon === -1 ? line : line.slice(0, colon);
        var value = colon === -1 ? "" : line.slice(colon + 1);
        if (value.charAt(0) === " ") {
          value = value.slice(1);
        }
        if (name === "event") {
          event = value;
          seen = true;
        } else if (name === "data") {
          data.push(value);
          seen = true;
        }
      });
      return seen ? { event: event, data: data.join("\n") } : null;
    }

    return {
      push: function (text) {
        raw += text;
        var hold = "";
        if (raw.slice(-1) === "\r") {
          hold = "\r";
          raw = raw.slice(0, -1);
        }
        buffer += raw.replace(/\r\n?/g, "\n");
        raw = hold;
        var cut = buffer.indexOf("\n\n");
        while (cut !== -1) {
          var frame = frameOf(buffer.slice(0, cut));
          buffer = buffer.slice(cut + 2);
          if (frame) {
            onFrame(frame);
          }
          cut = buffer.indexOf("\n\n");
        }
      },
    };
  }

  /** The message of a refusal: the console's {"error": "..."} or its text. */
  function refusalMessage(status, text) {
    try {
      var parsed = JSON.parse(text);
      if (parsed && typeof parsed.error === "string") {
        return parsed.error;
      }
    } catch (_e) {
      /* not JSON: the console answers some refusals in plain text */
    }
    var plain = String(text || "").trim();
    return plain === "" ? "HTTP " + status : plain.slice(0, 300);
  }

  /**
   * Post one chat request and report to `emit`. `env` carries fetch,
   * TextDecoder and AbortController (the page's own, or a test's).
   * Returns {abort}: after it, nothing more is emitted.
   */
  function start(env, request, emit) {
    var controller = env.AbortController ? new env.AbortController() : null;
    var closed = false;

    function send(message) {
      if (!closed) {
        message.turn = request.turn;
        emit(message);
      }
    }

    function close(message) {
      send(message);
      closed = true;
    }

    var parser = createParser(function (frame) {
      send({ kind: "frame", event: frame.event, data: frame.data });
    });

    function pump(reader, decoder) {
      return reader.read().then(function (step) {
        if (closed) {
          return null;
        }
        if (step.done) {
          parser.push(decoder.decode());
          close({ kind: "end" });
          return null;
        }
        parser.push(decoder.decode(step.value, { stream: true }));
        return pump(reader, decoder);
      });
    }

    env
      .fetch(request.url, {
        method: "POST",
        credentials: "same-origin",
        headers: {
          "Content-Type": "application/json",
          Accept: "text/event-stream",
          "X-CSRF-Token": request.csrf,
        },
        body: request.body,
        signal: controller ? controller.signal : undefined,
      })
      .then(function (response) {
        if (!response.ok) {
          return response.text().then(function (text) {
            close({
              kind: "refused",
              status: response.status,
              message: refusalMessage(response.status, text),
            });
          });
        }
        if (!response.body || !response.body.getReader) {
          close({ kind: "failed", message: "this browser cannot read a streamed answer" });
          return null;
        }
        return pump(response.body.getReader(), new env.TextDecoder("utf-8"));
      })
      .catch(function (err) {
        close({
          kind: "failed",
          message: err && err.message ? String(err.message) : "the connection failed",
        });
      });

    return {
      abort: function () {
        closed = true;
        if (controller) {
          controller.abort();
        }
      },
    };
  }

  var api = { createParser: createParser, refusalMessage: refusalMessage, start: start };
  if (typeof module !== "undefined" && module.exports) {
    module.exports = api;
  }
  if (root) {
    root.MnemoChatStream = api;
  }
})(typeof window !== "undefined" ? window : undefined);
