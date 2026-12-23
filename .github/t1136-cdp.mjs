// T-830: evaluate an expression in a WebView page of QZ on the phone over CDP (adb forward first).
// Usage: node cdp_eval.mjs <webSocketDebuggerUrl> "<expression>"
const [url, expr] = process.argv.slice(2);
const ws = new WebSocket(url);
const timer = setTimeout(() => { console.error("timeout"); process.exit(2); }, 5000);
ws.onopen = () => ws.send(JSON.stringify({ id: 1, method: "Runtime.evaluate", params: { expression: expr, returnByValue: true } }));
ws.onmessage = (m) => {
  const d = JSON.parse(m.data);
  if (d.id !== 1) return;
  clearTimeout(timer);
  console.log(JSON.stringify(d.result?.result?.value ?? d.result ?? d.error));
  ws.close();
  process.exit(0);
};
ws.onerror = (e) => { console.error("ws error", e.message); process.exit(1); };
