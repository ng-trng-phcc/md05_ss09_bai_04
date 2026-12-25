#!/usr/bin/env python3
"""Display actual source excerpts in a real terminal, never simulated job output."""
from pathlib import Path

root = Path(__file__).resolve().parents[1]
lines = (root / ".gitlab-ci.yml").read_text().splitlines()
print("SS09 Exercise 04 | actual .gitlab-ci.yml excerpts (line numbers preserved)")
print("CONFIGURATION ONLY: no GitLab job executed; not test/build/push success evidence.\n")
ranges = [(1, 18), (49, 88), (93, 100), (125, len(lines))]
selected = []
for start, end in ranges:
    selected.append(f"--- lines {start}-{end} ---")
    selected.extend(f"{i:3}: {lines[i - 1]}" for i in range(start, min(end, len(lines)) + 1))
half = (len(selected) + 1) // 2
left, right = selected[:half], selected[half:]
print("Left/right columns are separate consecutive excerpt segments; long lines clipped for display.\n")
for i, value in enumerate(left):
    print(f"{value[:105]:<105} | {right[i][:105] if i < len(right) else ''}")
