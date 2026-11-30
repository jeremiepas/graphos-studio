(function () {
  "use strict";
  var app = document.getElementById("app");
  Elm.Mnemo.Main.init({ node: app, flags: window.location.origin || "" });
})();
