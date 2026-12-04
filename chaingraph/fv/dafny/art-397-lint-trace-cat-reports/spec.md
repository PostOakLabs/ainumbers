# Proven properties

1. The model guarantees `o.validTimestamps`.
2. The model guarantees `o.windowMin == windowMin && o.windowMin >= 0`.
3. The model guarantees `IsTradingDay(executionMin / 1440, weekendDays, holidays) && executionMin % 1440 >= startMin && executionMin % 1440 <= endMin && executionMin % 1440 + windowMin <= endMin ==> o.deadlineMin == executionMin + windowMin`.
4. The model guarantees `IsTradingDay(executionMin / 1440, weekendDays, holidays) && executionMin % 1440 >= startMin && executionMin % 1440 <= endMin && executionMin % 1440 + windowMin > endMin ==> o.deadlineMin == DeadlineFromNext(NextTradingDayStart(executionMin / 1440, weekendDays, holidays, startMin, 0), windowMin)`.
5. The model guarantees `!(IsTradingDay(executionMin / 1440, weekendDays, holidays) && executionMin % 1440 >= startMin && executionMin % 1440 <= endMin) ==> o.deadlineMin == DeadlineFromNext(NextTradingDayStart(executionMin / 1440, weekendDays, holidays, startMin, 0), windowMin)`.
6. The model guarantees `o.deadlineMin >= 0 ==> o.timely == (reportMin <= o.deadlineMin)`.
7. The model guarantees `o.deadlineMin >= 0 ==> o.lateByMinutes == Max0(reportMin - o.deadlineMin)`.
8. The model guarantees `o.lateByMinutes >= 0`.
9. The model guarantees `o.catChecked == |events|`.
10. The model guarantees `o.catValid == CountValid(events, 0)`.
11. The model guarantees `o.catInvalid == |events| - o.catValid`.
12. The model guarantees `|o.eventResults| == |events|`.
13. The model guarantees `forall i :: 0 <= i < |events| ==> o.eventResults[i].isOption == events[i].isOption`.
14. The model guarantees `forall i :: 0 <= i < |events| ==> o.eventResults[i].structurallyValid == StructValid(events[i])`.
15. The model guarantees `o.calendarVersion == calendarVersion`.
