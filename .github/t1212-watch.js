(function () {
  // T-1212: counts the messages QZ sends to the page and the longest pause between two of them, and shows the
  // Peloton question (peloton_ask_start of the workout message, as in t1136 ask.js) from window.__askAt until the
  // page answers. The question comes with a message, so a page that does not run does not ask.
  if (window.__n === undefined) {
    window.__n = 0; window.__gap = 0; window.__last = Date.now(); window.__askAt = 0; window.__asked = 0;
    var got = main_ws.onmessage;
    main_ws.onmessage = function (event) {
      var now = Date.now();
      window.__gap = Math.max(window.__gap, now - window.__last); window.__last = now; window.__n++;
      var data = event.data;
      if (window.__askAt && now >= window.__askAt && data.indexOf('peloton_ask_start') >= 0) {
        var o = JSON.parse(data);
        if (o.msg === 'workout') {
          o.content.peloton_ask_start = true; data = JSON.stringify(o);
          if (!window.__asked) window.__asked = now;
        }
      }
      got.call(main_ws, { data: data });
    };
    var send = main_ws.send.bind(main_ws);
    main_ws.send = function (text) {
      if (text.indexOf('peloton_start_workout') >= 0 || text.indexOf('peloton_abort_workout') >= 0) window.__askAt = 0;
      send(text);
    };
  }
  return 'watching';
})()
