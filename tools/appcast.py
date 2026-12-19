#!/usr/bin/env python3
"""Adds a release to website/appcast.xml, the update feed Parallel checks (via Sparkle).

Usage: tools/appcast.py <version> <dmg-url> '<sign_update output>' [notes.html]

<sign_update output> is what Sparkle's sign_update prints for the disk image:
    sparkle:edSignature="..." length="..."
The newest release goes first. Publishing the website publishes the feed, so do that
only after the release's files are on GitHub.
"""
import email.utils
import pathlib
import re
import sys

version, url, signed = sys.argv[1:4]
notes = pathlib.Path(sys.argv[4]).read_text().strip() if len(sys.argv) > 4 else ""
if not re.fullmatch(r'sparkle:edSignature="[^"]+" length="\d+"', signed.strip()):
    sys.exit(f"unexpected sign_update output: {signed!r}")

feed = pathlib.Path(__file__).resolve().parent.parent / "website" / "appcast.xml"
if not feed.exists():
    feed.write_text("""<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Parallel</title>
    <link>https://alitorbati.github.io/parallel/appcast.xml</link>
  </channel>
</rss>
""")

text = feed.read_text()
if f"<sparkle:version>{version}</sparkle:version>" in text:
    sys.exit(f"{version} is already in {feed}")

description = f"\n      <description><![CDATA[{notes}]]></description>" if notes else ""
item = f"""    <item>
      <title>Parallel {version}</title>
      <pubDate>{email.utils.formatdate(usegmt=True)}</pubDate>
      <sparkle:version>{version}</sparkle:version>
      <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>{description}
      <enclosure url="{url}" type="application/octet-stream" {signed.strip()}/>
    </item>
"""
marker = "  </channel>" if "<item>" not in text else "    <item>"
i = text.index(marker)
feed.write_text(text[:i] + item + text[i:])
print(f"added {version} to {feed}")
