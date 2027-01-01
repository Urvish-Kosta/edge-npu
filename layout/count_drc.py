#!/usr/bin/env python3
"""Summarise a KLayout report. Exit code 1 if anything is reported."""
import collections
import sys

import klayout.rdb as rdb

db = rdb.ReportDatabase("")
db.load(sys.argv[1])
n = collections.Counter(db.category_by_id(i.category_id()).path() for i in db.each_item())
rules = sum(1 for _ in db.each_category())
for k, v in n.most_common():
    print(f"  {k}: {v}")
print(f"DRC deck={sys.argv[2]} rules={rules} violations={sum(n.values())}")
sys.exit(bool(n))
