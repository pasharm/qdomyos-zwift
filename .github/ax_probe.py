"""Test only (T-1109): the map page of QZ over the debugger of its WebView (adb forward tcp:9444).
ax_probe.py eval <file.js>  - the value of the expression in the file
ax_probe.py tree            - what Blink itself has for the metrics panel (Accessibility.getFullAXTree)"""
import json
import sys
import urllib.request

from headless_cdp import Page


def main(argv):
    pages = json.load(urllib.request.urlopen("http://127.0.0.1:9444/json/list", timeout=10))
    maps = [p for p in pages if "maps2d/maps.htm" in p["url"]]
    if len(maps) != 1:
        print(f"PROBE FAILED: {len(maps)} map pages of {[p['url'] for p in pages]}")
        return 1
    page = Page(maps[0]["webSocketDebuggerUrl"])
    if argv[0] == "eval":
        with open(argv[1], encoding="utf-8") as f:
            print("value:", page.evaluate(f.read()))
    else:
        nodes = page.call("Accessibility.getFullAXTree")["nodes"]
        named = [n for n in nodes if "Cadence" in str(n.get("name", {}).get("value", ""))]
        print(f"blink: {len(nodes)} nodes, with Cadence {len(named)}: "
              + "; ".join(f"{n.get('role', {}).get('value')} ignored={n.get('ignored')}" for n in named))
    page.close()
    return 0


sys.exit(main(sys.argv[1:]))
