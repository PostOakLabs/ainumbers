# Proven properties

1. The model guarantees `o.queue == idsOf(sortRecs(mkRecs(ids, offs, qtys, ords)))`. Pins queue: due offset ascending, then qty ascending, then id ascending, then declared index ascending.
2. The model guarantees `o.urgent == urgentIds(sortRecs(mkRecs(ids, offs, qtys, ords)))`. Pins urgent: ids with offset 0 or 1, kept in queue order.
3. The model guarantees `o.urgent_offs == urgentOffs(sortRecs(mkRecs(ids, offs, qtys, ords)))`. Pins the day offsets that drive the trace clauses.
4. The model guarantees `o.overall == "QUEUE_RANKED"`. Pins overall on the success path.
5. The model guarantees `|o.queue| == |ids|`. Pins that ranking preserves every declared recall once.
6. The model guarantees `|o.urgent| <= |o.queue|`. Urgent is a sublist of the ranked queue.
