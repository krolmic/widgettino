# Verify report: habits_list

<!-- Written by verify-screen, which compares each state's design export with its golden side by side. One section per state, in the order of .widgettino/design-map.yaml; scripts/check-verify-report.sh checks them. Every verdict is self-reviewed: the agent that implemented the screen also judged it. -->

Design: design/widgettino_demo.pen, frames OYmuq, Na2YO, sfefD, X1tSZ (hash 83c62acfc7daf6bacf67420409acb2028f159e5261aa8445177402dcbeea69e8)
Goldens: test/goldens/habits_list/

## loading

Verdict: match (self-reviewed)
Compared: spacing, colors, shapes of the skeletons
Image: loading.side-by-side.png

## empty

Verdict: match (self-reviewed)
Compared: type, spacing, colors, copy, icons
Image: empty.side-by-side.png

## filled

Verdict: mismatch (self-reviewed)
Differences:
- Habit icons: the design draws outlined droplet and book icons; the implementation draws Material's filled water_drop and menu_book.
- Date line: the design places it 164 px from the top; the implementation 168 px.
Image: filled.side-by-side.png

## error

Verdict: unverified (self-reviewed)
Reason: Pen.app is not connected, so the frame was not exported.
