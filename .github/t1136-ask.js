(function () {
  if (window.__ask === undefined) {
    var got = main_ws.onmessage;
    main_ws.onmessage = function (event) {
      var data = event.data;
      if (window.__ask && data.indexOf('peloton_ask_start') >= 0) {
        var o = JSON.parse(data);
        if (o.msg === 'workout') { o.content.peloton_ask_start = true; data = JSON.stringify(o); }
      }
      got.call(main_ws, { data: data });
    };
    var send = main_ws.send.bind(main_ws);
    main_ws.send = function (text) {
      if (text.indexOf('peloton_start_workout') >= 0 || text.indexOf('peloton_abort_workout') >= 0) window.__ask = false;
      send(text);
    };
  }
  window.__ask = true;
  return 'asking';
})()
