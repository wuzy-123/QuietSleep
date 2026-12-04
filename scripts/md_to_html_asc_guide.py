# -*- coding: utf-8 -*-
"""Markdown -> HTML for the ASC setup guide."""
import html
import re
from pathlib import Path

CSS = """body{font-family:-apple-system,'Segoe UI',sans-serif;max-width:860px;margin:0 auto;padding:32px 20px;color:#1a1a1a;line-height:1.7}
h1{font-size:22px;border-bottom:2px solid #378ADD;padding-bottom:8px}
h2{font-size:17px;margin-top:28px;color:#0C447C}
h3{font-size:15px;color:#185FA5}
table{border-collapse:collapse;width:100%;margin:12px 0;font-size:13px}
th,td{border:1px solid #D3D1C7;padding:6px 10px;text-align:left;vertical-align:top}
th{background:#E6F1FB}
code{background:#F1EFE8;padding:1px 5px;border-radius:4px;font-size:12px}
hr{border:none;border-top:1px solid #D3D1C7;margin:20px 0}
pre{background:#F1EFE8;padding:12px;overflow:auto}"""


def inline(s):
    s = html.escape(s, quote=False)
    s = re.sub(r"`([^`]+)`", r"<code>\1</code>", s)
    s = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", s)
    return s


src = Path("docs/asc-account-setup-guide.md")
lines = src.read_text(encoding="utf-8").splitlines()
out = []
i = 0
n = len(lines)
while i < n:
    line = lines[i]
    if line.strip().startswith("```"):
        i += 1
        buf = []
        while i < n and not lines[i].strip().startswith("```"):
            buf.append(html.escape(lines[i]))
            i += 1
        i += 1
        out.append("<pre><code>" + "\n".join(buf) + "</code></pre>")
        continue
    m = re.match(r"^(#{1,6})\s+(.*)$", line)
    if m:
        lvl = len(m.group(1))
        out.append("<h%d>%s</h%d>" % (lvl, inline(m.group(2)), lvl))
        i += 1
        continue
    if re.match(r"^\s*---+\s*$", line):
        out.append("<hr>")
        i += 1
        continue
    if line.strip().startswith("|") and i + 1 < n and re.match(r"^\s*\|[\s:\-|]+\|\s*$", lines[i + 1]):
        header = [c.strip() for c in line.strip().strip("|").split("|")]
        i += 2
        rows = []
        while i < n and lines[i].strip().startswith("|"):
            rows.append([c.strip() for c in lines[i].strip().strip("|").split("|")])
            i += 1
        t = ["<table><thead><tr>"]
        t.extend("<th>%s</th>" % inline(c) for c in header)
        t.append("</tr></thead><tbody>")
        for r in rows:
            t.append("<tr>")
            t.extend("<td>%s</td>" % inline(c) for c in r)
            t.append("</tr>")
        t.append("</tbody></table>")
        out.append("".join(t))
        continue
    if not line.strip():
        i += 1
        continue
    out.append("<p>%s</p>" % inline(line))
    i += 1

doc = ("<!DOCTYPE html><html lang='zh-CN'><head><meta charset='utf-8'><title>提审前账号配置指南</title>"
       "<style>%s</style></head><body>%s</body></html>") % (CSS, "".join(out))
Path("docs/asc-account-setup-guide.html").write_text(doc, encoding="utf-8")
print("ok", len(doc))
