#!/usr/bin/env python3
# Test only (T-858): the point to tap of the first clickable node after the node named "◄" in a uiautomator
# dump - the floating window button of the classic header (it has no name there: Accessible.name is its
# empty text, main.qml toolButtonFloating comes right after the back arrow). Prints "x y", exit 1 - not found.
import re
import sys
import xml.etree.ElementTree as ET

nodes = list(ET.parse(sys.argv[1]).iter("node"))
for i, n in enumerate(nodes):
    if n.get("content-desc") == "◄" or n.get("text") == "◄":
        for m in nodes[i + 1:]:
            if m.get("clickable") == "true":
                x1, y1, x2, y2 = map(int, re.findall(r"\d+", m.get("bounds")))
                print((x1 + x2) // 2, (y1 + y2) // 2)
                sys.exit(0)
sys.exit(1)
