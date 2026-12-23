// T-1136: evaluate an expression in the page of the floating window of QZ over CDP (adb forward first).
// Usage: node t1136-cdp.mjs <webSocketDebuggerUrl> "<expression>"
const [url, expr] = process.argv.slice(2);
const ws = new WebSocket(url);
const timer = setTimeout(() => { console.error("timeout"); process.exit(2); }, 20000);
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
