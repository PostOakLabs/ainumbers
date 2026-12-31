// Model of compute(pp) for the model-risk lineage-pack compiler: trimming,
// required-field checks, the five optional stage references, the flag ladder
// and constant texts. The model receives the policy parameters as a tagged JSON
// value. Flagged out of domain: an array or object given where the tool reads
// text (model_id, as_of_date, execution_hash, tool_id).

datatype Json =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JNum(nonzero: bool, lit: string)
  | JStr(s: string)
  | JArr(items: seq<Json>)
  | JObj(fields: seq<Field>)

datatype Field = Field(key: string, value: Json)

datatype Cov = Missing | Has(v: string)
datatype RefIn = RefIn(hash: Cov, tool: Cov)
datatype Receipt = Receipt(stage: string, lbl: string, tool_id: string,
                           execution_hash: string)

datatype Out = Out(
  model_id: Cov,
  as_of_date: Cov,
  structural_error: Cov,
  cited_receipts: seq<Receipt>,
  stages_present: seq<string>,
  stages_absent: seq<string>,
  stage_count_present: int,
  stage_count_total: int,
  compliance_flags: seq<string>,
  not_proven_items: seq<NotProvenEntry>,
  fence: string,
  regulatory_framework: string,
  outOfDomain: bool
)

datatype NotProvenEntry = NotProvenEntry(item: string, detail: string)

// The characters String.prototype.trim removes.
function IsWs(c: char): bool
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}

function TrimRight(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else
  if IsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function TrimLeft(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else
  if IsWs(s[0]) then TrimLeft(s[1..]) else s
}

function Trim(s: string): string
{
  TrimLeft(TrimRight(s))
}

function Norm(c: Cov): Cov
{
  match c
  case Missing => Missing
  case Has(v) =>
    var t := Trim(v);
    if |t| == 0 then Missing else Has(t)
}

function Supplied(r: RefIn): bool
{
  match Norm(r.hash)
  case Missing => false
  case Has(v) => true
}

function HashOf(r: RefIn): string
{
  match Norm(r.hash)
  case Missing => ""
  case Has(v) => v
}

function ToolOf(r: RefIn, canon: string): string
{
  match Norm(r.tool)
  case Missing => canon
  case Has(v) => v
}

function Stage(i: int): string
{
  if i == 0 then "inventory"
  else if i == 1 then "outcome_analysis"
  else if i == 2 then "validation_status"
  else if i == 3 then "replication"
  else "test_battery"
}

function Label(i: int): string
{
  if i == 0 then "Model Inventory Entry"
  else if i == 1 then "Model Outcome Analysis"
  else if i == 2 then "Model Validation Status"
  else if i == 3 then "Model Replication Diff"
  else "Model Test Battery"
}

function Canon(i: int): string
{
  if i == 0 then "art-450-model-inventory-entry"
  else if i == 1 then "art-451-model-outcome-analysis"
  else if i == 2 then "art-453-model-validation-status"
  else if i == 3 then "art-488-model-replication-diff"
  else "art-489-model-test-battery"
}

function Receipts(refs: seq<RefIn>, i: int): seq<Receipt>
  requires 0 <= i <= |refs|
  decreases |refs| - i
{
  if i == |refs| then [] else
  (if Supplied(refs[i]) then
     [Receipt(Stage(i), Label(i), ToolOf(refs[i], Canon(i)), HashOf(refs[i]))]
   else []) + Receipts(refs, i + 1)
}

function Present(refs: seq<RefIn>, i: int): seq<string>
  requires 0 <= i <= |refs|
  decreases |refs| - i
{
  if i == |refs| then [] else
  (if Supplied(refs[i]) then [Stage(i)] else []) + Present(refs, i + 1)
}

function Absent(refs: seq<RefIn>, i: int): seq<string>
  requires 0 <= i <= |refs|
  decreases |refs| - i
{
  if i == |refs| then [] else
  (if Supplied(refs[i]) then [] else [Stage(i)]) + Absent(refs, i + 1)
}

function Count(refs: seq<RefIn>, i: int): int
  requires 0 <= i <= |refs|
  decreases |refs| - i
{
  if i == |refs| then 0
  else (if Supplied(refs[i]) then 1 else 0) + Count(refs, i + 1)
}

function ErrOf(mid: Cov, date: Cov): Cov
{
  match mid
  case Missing => Has("model_id is required.")
  case Has(v) =>
    match date
    case Missing => Has("as_of_date is required.")
    case Has(d) => Missing
}

function Flags(err: Cov, count: int): seq<string>
{
  match err
  case Has(msg) => ["MRM_PACK_STRUCTURAL_ERROR"]
  case Missing =>
    ["MRM_PACK_COMPILED"] +
    (if count == 0 then ["MRM_PACK_ZERO_STAGES_CITED"]
     else if count == 5 then ["MRM_PACK_ALL_STAGES_CITED"]
     else ["MRM_PACK_PARTIAL_STAGES_CITED"])
}

function NotProven(): seq<NotProvenEntry>
{
  [
    NotProvenEntry("Model-run recomputation", "This pack cites the execution_hash of each stage artifact; it never re-runs the model, never re-derives the outcome analysis or replication diff, and never re-scores the test battery."),
    NotProvenEntry("Validation sufficiency", "This pack takes no position on whether the underlying model is fit for use. Any validation opinion belongs to the cited art-453/art-489 artifacts themselves, never to this bundle."),
    NotProvenEntry("Referenced-artifact authenticity", "Each stage reference is a caller-supplied {tool_id, execution_hash} pair, asserted and digested into this receipt. This node performs no lookup against a live artifact store and does not itself verify that a cited hash corresponds to a real, still-valid upstream artifact."),
    NotProvenEntry("BCBS 239 / RDARR compliance", "This pack is a citation bundle over receipts that already exist. It has no bearing on whether the underlying model is fit for use and does not itself satisfy BCBS 239 or RDARR -- those are firm-level governance obligations this document evidences pieces of, never fulfills.")
  ]
}

function Fence(): string
{
  "This pack cites the referenced model-passport-lifecycle and model-validation-cycle receipts by execution_hash; it does not re-run the model, re-derive the outcome analysis, or itself opine on validation sufficiency. Zero-stages-cited is a legitimate empty state, never an error. Never a coverage percentage, never a stripped citation."
}

function Framework(): string
{
  "SR 26-2 (Revised Guidance on Model Risk Management, effective 2026-04-17, superseding SR 11-7) scopes this pack to conventional quantitative models only; BCBS 239 §II and RDARR Guide §3.4 references are informative context only, and this pack makes no compliance claim under any of the three."
}

lemma PartitionLen(refs: seq<RefIn>, i: int)
  requires 0 <= i <= |refs|
  ensures |Present(refs, i)| + |Absent(refs, i)| == |refs| - i
  decreases |refs| - i
{
  if i < |refs| { PartitionLen(refs, i + 1); }
}

lemma ReceiptsCount(refs: seq<RefIn>, i: int)
  requires 0 <= i <= |refs|
  ensures |Receipts(refs, i)| == Count(refs, i)
  ensures |Present(refs, i)| == Count(refs, i)
  decreases |refs| - i
{
  if i < |refs| { ReceiptsCount(refs, i + 1); }
}

lemma TrimM3()
  ensures Trim(" M3 ") == "M3"
  ensures Trim(" 2026-01-02 ") == "2026-01-02"
{
  assert TrimRight(" M3 ") == " M3";
  assert TrimLeft(" M3") == "M3";
  assert TrimRight(" 2026-01-02 ") == " 2026-01-02";
  assert TrimLeft(" 2026-01-02") == "2026-01-02";
}

function Lookup(fields: seq<Field>, key: string): Json
  decreases |fields|
{
  if |fields| == 0 then JUndef
  else if fields[0].key == key then fields[0].value
  else Lookup(fields[1..], key)
}

function Get(v: Json, key: string): Json { if v.JObj? then Lookup(v.fields, key) else JUndef }

// String(v), with undefined and null giving no text.
function TextOf(v: Json): Cov
{
  match v
  case JBool(b) => Has(if b then "true" else "false")
  case JNum(_, lit) => Has(lit)
  case JStr(t) => Has(t)
  case _ => Missing
}

predicate NotText(v: Json) { v.JArr? || v.JObj? }

function ModelId(pp: Json): Cov { TextOf(Get(pp, "model_id")) }
function AsOfDate(pp: Json): Cov { TextOf(Get(pp, "as_of_date")) }
function RefOf(r: Json): RefIn { RefIn(TextOf(Get(r, "execution_hash")), TextOf(Get(r, "tool_id"))) }
function RefKeys(): seq<string> { ["inventory_ref", "outcome_ref", "validation_status_ref", "replication_ref", "test_battery_ref"] }
function Refs(pp: Json): seq<RefIn>
  ensures |Refs(pp)| == 5
{
  [RefOf(Get(pp, "inventory_ref")), RefOf(Get(pp, "outcome_ref")), RefOf(Get(pp, "validation_status_ref")),
   RefOf(Get(pp, "replication_ref")), RefOf(Get(pp, "test_battery_ref"))]
}

predicate Outside(pp: Json)
{
  NotText(Get(pp, "model_id")) || NotText(Get(pp, "as_of_date")) ||
  exists i | 0 <= i < |RefKeys()| ::
    NotText(Get(Get(pp, RefKeys()[i]), "execution_hash")) || NotText(Get(Get(pp, RefKeys()[i]), "tool_id"))
}

method TwinCompute(pp: Json) returns (o: Out)
  ensures o.model_id == Norm(ModelId(pp))
  ensures o.as_of_date == Norm(AsOfDate(pp))
  ensures o.structural_error == ErrOf(Norm(ModelId(pp)), Norm(AsOfDate(pp)))
  ensures o.stage_count_total == 5
  ensures o.stage_count_present == Count(Refs(pp), 0)
  ensures o.cited_receipts == Receipts(Refs(pp), 0)
  ensures o.stages_present == Present(Refs(pp), 0)
  ensures o.stages_absent == Absent(Refs(pp), 0)
  ensures o.compliance_flags == Flags(ErrOf(Norm(ModelId(pp)), Norm(AsOfDate(pp))), Count(Refs(pp), 0))
  ensures o.not_proven_items == NotProven()
  ensures o.fence == Fence()
  ensures o.regulatory_framework == Framework()
  ensures |o.stages_present| + |o.stages_absent| == |Refs(pp)|
  ensures |o.cited_receipts| == o.stage_count_present == |o.stages_present|
{
  var refs := Refs(pp);
  var mid, date := Norm(ModelId(pp)), Norm(AsOfDate(pp));
  PartitionLen(refs, 0);
  ReceiptsCount(refs, 0);
  o := Out(mid, date,
           ErrOf(mid, date),
           Receipts(refs, 0), Present(refs, 0), Absent(refs, 0),
           Count(refs, 0), 5,
           Flags(ErrOf(mid, date), Count(refs, 0)),
           NotProven(), Fence(), Framework(), Outside(pp));
}

// ---- non-vacuous witness lemmas (concrete fixture-shaped cases) ----

lemma WitnessAllStagesCited()
{
  var refs := [RefIn(Has("h1"), Missing),
               RefIn(Has("h2"), Has("t2")),
               RefIn(Has("h3"), Missing),
               RefIn(Has("h4"), Has("t4")),
               RefIn(Has("h5"), Has("t5"))];
  assert Norm(Has("MODEL-CREDIT-PD-01")) == Has("MODEL-CREDIT-PD-01");
  assert Norm(Has("2026-08-05")) == Has("2026-08-05");
  assert ErrOf(Norm(Has("MODEL-CREDIT-PD-01")), Norm(Has("2026-08-05"))) == Missing;
  assert Count(refs, 0) == 5;
  assert Present(refs, 0) == ["inventory", "outcome_analysis", "validation_status",
                              "replication", "test_battery"];
  assert Absent(refs, 0) == [];
  assert |Receipts(refs, 0)| == 5;
  assert Receipts(refs, 0)[0] == Receipt("inventory", "Model Inventory Entry",
                                         "art-450-model-inventory-entry", "h1");
  assert Receipts(refs, 0)[1] == Receipt("outcome_analysis", "Model Outcome Analysis",
                                         "t2", "h2");
  assert Flags(Missing, Count(refs, 0)) ==
         ["MRM_PACK_COMPILED", "MRM_PACK_ALL_STAGES_CITED"];
}

lemma WitnessStructuralErrorEmptyScan()
{
  assert Norm(Missing) == Missing;
  assert Norm(Has("2026-08-05")) == Has("2026-08-05");
  assert ErrOf(Norm(Missing), Norm(Has("2026-08-05"))) == Has("model_id is required.");
  assert Count([], 0) == 0;
  assert Receipts([], 0) == [];
  assert Present([], 0) == [];
  assert Absent([], 0) == [];
  assert Count([], 0) == 0;
  assert Flags(Has("model_id is required."), 0) == ["MRM_PACK_STRUCTURAL_ERROR"];
}

method TwinComputeFull(pp: Json) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Json)
{
  var o := TwinCompute(pp);
  assert o.model_id == Norm(ModelId(pp));
  assert o.as_of_date == Norm(AsOfDate(pp));
  assert o.structural_error == ErrOf(Norm(ModelId(pp)), Norm(AsOfDate(pp)));
  assert o.stage_count_total == 5;
  assert o.stage_count_present == Count(Refs(pp), 0);
  assert o.cited_receipts == Receipts(Refs(pp), 0);
  assert o.stages_present == Present(Refs(pp), 0);
  assert o.stages_absent == Absent(Refs(pp), 0);
  assert o.compliance_flags == Flags(ErrOf(Norm(ModelId(pp)), Norm(AsOfDate(pp))), Count(Refs(pp), 0));
  assert o.not_proven_items == NotProven();
  assert o.fence == Fence();
  assert o.regulatory_framework == Framework();
  assert |o.stages_present| + |o.stages_absent| == |Refs(pp)|;
  assert |o.cited_receipts| == o.stage_count_present == |o.stages_present|;
}
