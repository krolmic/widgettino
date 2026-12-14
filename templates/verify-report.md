# Verify report: <screen_id>

<!-- Written by verify-screen, which compares each state's design export with its golden side by side. One section per state, in the order of .widgettino/design-map.yaml; scripts/check-verify-report.sh checks them. Every verdict is self-reviewed: the agent that implemented the screen also judged it. -->

Design: <design file>, frames <node ids in state order> (hash <pen-hash.py over them>)
Goldens: test/goldens/<screen_id>/

## <state>

Verdict: match (self-reviewed)
Compared: <what was compared, such as type, spacing, colors, copy, icons>
Image: <state>.side-by-side.png

## <state>

Verdict: mismatch (self-reviewed)
Differences:
- <element>: <what the design shows>; <what the implementation shows>
Image: <state>.side-by-side.png

## <state>

Verdict: unverified (self-reviewed)
Reason: <why no verdict could be given>
