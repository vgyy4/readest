// biome-ignore-all lint: written in the old style on purpose, to run in Safari 12 as it is
// Shows an error on the screen as soon as one happens, since an iPad on iOS 12 has no console to
// look at. Put in each page before any other script, so that an error in the polyfills shows too.
(function () {
  var shown = 0;
  function box() {
    var el = document.getElementById('legacy-errors');
    if (el) return el;
    el = document.createElement('div');
    el.id = 'legacy-errors';
    el.setAttribute(
      'style',
      'position:fixed;left:0;right:0;top:0;z-index:2147483647;max-height:60%;overflow:auto;' +
        'background:#fff;color:#b00020;border-bottom:3px solid #b00020;padding:10px;' +
        'font:12px/1.35 Menlo,monospace;white-space:pre-wrap;word-break:break-all',
    );
    el.onclick = function () {
      el.parentNode.removeChild(el);
      shown = 0;
    };
    (document.body || document.documentElement).appendChild(el);
    return el;
  }
  function show(text) {
    if (shown >= 6) return;
    shown++;
    try {
      var el = box();
      el.appendChild(document.createTextNode(shown + '. ' + text + '\n\n'));
    } catch (e) {}
  }
  window.addEventListener('error', function (event) {
    var error = event.error;
    var where = event.filename
      ? ' (' + event.filename.split('/').pop() + ':' + event.lineno + ':' + event.colno + ')'
      : '';
    var stack =
      error && error.stack ? '\n' + String(error.stack).split('\n').slice(0, 4).join('\n') : '';
    show(String(event.message || error) + where + stack);
  });
  window.addEventListener('unhandledrejection', function (event) {
    var reason = event.reason;
    show(
      'Promise: ' +
        String((reason && reason.message) || reason) +
        (reason && reason.stack
          ? '\n' + String(reason.stack).split('\n').slice(0, 4).join('\n')
          : ''),
    );
  });
  // An error the page catches and only logs (React does this for its error boundaries).
  var logged = console.error;
  console.error = function () {
    try {
      var first = arguments[0];
      var text =
        first && first.message
          ? first.message +
            (first.stack ? '\n' + String(first.stack).split('\n').slice(0, 4).join('\n') : '')
          : Array.prototype.join.call(arguments, ' ').slice(0, 600);
      show('console.error: ' + text);
    } catch (e) {}
    return logged.apply(console, arguments);
  };
})();
