# Proven properties

1. The model guarantees `o.queue == idsOf(sortRecs(mkRecs(ids, offs, qtys, ords)))`. The model ranks by due offset and quantity, then uses proper-prefix ordering for different IDs and declared index for identical IDs; it does not prove lexical ID ordering.
2. The model guarantees `o.urgent == urgentIds(sortRecs(mkRecs(ids, offs, qtys, ords)))`. Pins urgent: ids with offset 0 or 1, kept in queue order.
3. The model guarantees `o.urgent_offs == urgentOffs(sortRecs(mkRecs(ids, offs, qtys, ords)))`. Pins the day offsets that drive the trace clauses.
4. The model guarantees `o.overall == "QUEUE_RANKED"`. Pins overall on the success path.
5. The model guarantees `|o.queue| == |ids|`. Applies to accepted batches only, not refused requests (see the claim).
6. The model guarantees `|o.urgent| <= |o.queue|`. Urgent is a sublist of the ranked queue.
