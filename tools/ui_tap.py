"""Print the centre "x y" of the first UI node whose text / content-desc / resource-id matches (uiautomator dump)."""
import re, sys, xml.etree.ElementTree as ET
xml, want = sys.argv[1], sys.argv[2].lower()
nodes = list(ET.parse(xml).iter("node"))
def val(n): return [n.get("text", ""), n.get("content-desc", ""), n.get("resource-id", "")]
for exact in (True, False):
    for n in nodes:
        vs = [v.lower() for v in val(n)]
        if any((v == want) if exact else (want in v) for v in vs if v):
            a = list(map(int, re.findall(r"\d+", n.get("bounds", ""))))
            if len(a) == 4:
                print((a[0] + a[2]) // 2, (a[1] + a[3]) // 2); sys.exit(0)
sys.exit(1)
