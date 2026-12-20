// Target: art-164-vida-compliance-readiness-diagnostic
// Exact-rational twin of compute(). See SPEC.md for input classification.

datatype Obligation = Obligation(date: seq<char>, scope: seq<char>)

function TimelineTwin(): seq<Obligation>
{
  [
    Obligation("2028-07-01", "Platform deemed-supplier rule + Single VAT Registration extended to all B2C / stock transfers"),
    Obligation("2030-07-01", "Mandatory DRR for intra-EU B2B cross-border + EN 16931 structured e-invoice mandatory"),
    Obligation("2035-01-01", "Pre-2024 domestic reporting regimes must harmonize to EU DRR standard")
  ]
}

datatype Out = Out(
  readiness_score: real,
  fully_ready: bool,
  dimensions_met: int,
  dimensions_total: int,
  gaps: seq<seq<char>>,
  timeline_obligations: seq<Obligation>,
  flags: seq<seq<char>>
)

method TwinCompute(einvoice: bool, drr: bool, platform: bool, oss: bool) returns (o: Out)
  // R1
  ensures o.dimensions_met == (if einvoice then 1 else 0) + (if drr then 1 else 0) + (if platform then 1 else 0) + (if oss then 1 else 0)
  // R2
  ensures o.dimensions_total == 4
  // R3
  ensures o.readiness_score == (o.dimensions_met as real) * 25.0
  // R4
  ensures o.gaps == (if einvoice then [] else ["einvoice"]) + (if drr then [] else ["drr"]) + (if platform then [] else ["platform"]) + (if oss then [] else ["oss"])
  // R5
  ensures o.fully_ready == (o.dimensions_met == 4)
  // R6
  ensures o.timeline_obligations == TimelineTwin()
  // R7
  ensures o.flags == ["VIDA_READINESS_ASSESSED"] + (if o.fully_ready then ["VIDA_FULLY_READY"] else if o.readiness_score >= 50.0 then ["VIDA_PARTIALLY_READY"] else ["VIDA_NOT_READY"])
  // R8
  ensures o.readiness_score == 0.0 || o.readiness_score == 25.0 || o.readiness_score == 50.0 || o.readiness_score == 75.0 || o.readiness_score == 100.0
{
  var met: int := (if einvoice then 1 else 0) + (if drr then 1 else 0) + (if platform then 1 else 0) + (if oss then 1 else 0);
  var score: real := (met as real) * 25.0;
  var gaps: seq<seq<char>> := [];
  if !einvoice { gaps := gaps + ["einvoice"]; }
  if !drr { gaps := gaps + ["drr"]; }
  if !platform { gaps := gaps + ["platform"]; }
  if !oss { gaps := gaps + ["oss"]; }
  var fl: seq<seq<char>> := ["VIDA_READINESS_ASSESSED"];
  if met == 4 { fl := fl + ["VIDA_FULLY_READY"]; }
  else if score >= 50.0 { fl := fl + ["VIDA_PARTIALLY_READY"]; }
  else { fl := fl + ["VIDA_NOT_READY"]; }
  o := Out(score, met == 4, met, 4, gaps, TimelineTwin(), fl);
}

method TwinPostconditionConsumer(einvoice: bool, drr: bool, platform: bool, oss: bool)
{
  var o := TwinCompute(einvoice, drr, platform, oss);
  assert o.dimensions_met == (if einvoice then 1 else 0) + (if drr then 1 else 0) + (if platform then 1 else 0) + (if oss then 1 else 0);
  assert o.dimensions_total == 4;
  assert o.readiness_score == (o.dimensions_met as real) * 25.0;
  assert o.gaps == (if einvoice then [] else ["einvoice"]) + (if drr then [] else ["drr"]) + (if platform then [] else ["platform"]) + (if oss then [] else ["oss"]);
  assert o.fully_ready == (o.dimensions_met == 4);
  assert o.timeline_obligations == TimelineTwin();
  assert o.flags == ["VIDA_READINESS_ASSESSED"] + (if o.fully_ready then ["VIDA_FULLY_READY"] else if o.readiness_score >= 50.0 then ["VIDA_PARTIALLY_READY"] else ["VIDA_NOT_READY"]);
  assert o.readiness_score == 0.0 || o.readiness_score == 25.0 || o.readiness_score == 50.0 || o.readiness_score == 75.0 || o.readiness_score == 100.0;
}

method ConcreteConsumer()
{
  var a := TwinCompute(true, true, true, true);
  assert a.dimensions_met == 4 && a.readiness_score == 100.0;
  assert a.fully_ready && a.gaps == [];
  assert a.flags == ["VIDA_READINESS_ASSESSED", "VIDA_FULLY_READY"];
  assert |a.timeline_obligations| == 3;
  assert a.timeline_obligations[0].date == "2028-07-01";

  var b := TwinCompute(true, true, false, false);
  assert b.dimensions_met == 2 && b.readiness_score == 50.0;
  assert !b.fully_ready && b.gaps == ["platform", "oss"];
  assert b.flags == ["VIDA_READINESS_ASSESSED", "VIDA_PARTIALLY_READY"];

  var c := TwinCompute(false, false, false, false);
  assert c.dimensions_met == 0 && c.readiness_score == 0.0;
  assert c.gaps == ["einvoice", "drr", "platform", "oss"];
  assert c.flags == ["VIDA_READINESS_ASSESSED", "VIDA_NOT_READY"];
}

// Every new declaration below is additive. RawBool carries the JSON value and
// its type. NoBool is the kernel's non-boolean case, so the strict === true
// test lives in rawTrue and the two derived flags live in the OR helpers.
datatype RawBool = NoBool | SomeBool(b: bool)

function rawTrue(r: RawBool): bool
{
  if r.SomeBool? then r.b else false
}

function platformFlag(assessed: RawBool, notApplicable: RawBool): bool
{
  rawTrue(assessed) || rawTrue(notApplicable)
}

function ossFlag(configured: RawBool, notApplicable: RawBool): bool
{
  rawTrue(configured) || rawTrue(notApplicable)
}

function dimsMetOf(einvoice: bool, drr: bool, platform: bool, oss: bool): int
{
  (if einvoice then 1 else 0) + (if drr then 1 else 0) + (if platform then 1 else 0) + (if oss then 1 else 0)
}

function gapsOf(einvoice: bool, drr: bool, platform: bool, oss: bool): seq<seq<char>>
{
  (if einvoice then [] else ["einvoice"]) + (if drr then [] else ["drr"]) + (if platform then [] else ["platform"]) + (if oss then [] else ["oss"])
}

function flagsOf(fullyReady: bool, score: real): seq<seq<char>>
{
  ["VIDA_READINESS_ASSESSED"] + (if fullyReady then ["VIDA_FULLY_READY"] else if score >= 50.0 then ["VIDA_PARTIALLY_READY"] else ["VIDA_NOT_READY"])
}

lemma RawFlagOrBridge(assessed: RawBool, notApplicable: RawBool, configured: RawBool, ossNotApplicable: RawBool)
  requires true
  ensures platformFlag(assessed, notApplicable) == ((assessed.SomeBool? && assessed.b) || (notApplicable.SomeBool? && notApplicable.b))
  ensures ossFlag(configured, ossNotApplicable) == ((configured.SomeBool? && configured.b) || (ossNotApplicable.SomeBool? && ossNotApplicable.b))
{
}

method RawFlagOrBridgeConsumer(assessed: RawBool, notApplicable: RawBool, configured: RawBool, ossNotApplicable: RawBool)
{
  RawFlagOrBridge(assessed, notApplicable, configured, ossNotApplicable);
  assert platformFlag(assessed, notApplicable) == ((assessed.SomeBool? && assessed.b) || (notApplicable.SomeBool? && notApplicable.b));
  assert ossFlag(configured, ossNotApplicable) == ((configured.SomeBool? && configured.b) || (ossNotApplicable.SomeBool? && ossNotApplicable.b));
}

method TwinComputeRaw(
  rawEinvoiceReady: RawBool,
  rawDrrReady: RawBool,
  rawPlatformAssessed: RawBool,
  rawPlatformNotApplicable: RawBool,
  rawOssConfigured: RawBool,
  rawOssNotApplicable: RawBool) returns (o: Out)
  // SPEC R1
  ensures o.dimensions_met == dimsMetOf(rawTrue(rawEinvoiceReady), rawTrue(rawDrrReady), platformFlag(rawPlatformAssessed, rawPlatformNotApplicable), ossFlag(rawOssConfigured, rawOssNotApplicable))
  // SPEC R2
  ensures o.dimensions_total == 4
  // SPEC R3
  ensures o.readiness_score == (o.dimensions_met as real) * 25.0
  // SPEC R4
  ensures o.gaps == gapsOf(rawTrue(rawEinvoiceReady), rawTrue(rawDrrReady), platformFlag(rawPlatformAssessed, rawPlatformNotApplicable), ossFlag(rawOssConfigured, rawOssNotApplicable))
  // SPEC R5
  ensures o.fully_ready == (o.dimensions_met == 4)
  // SPEC R6
  ensures o.timeline_obligations == TimelineTwin()
  // SPEC R7
  ensures o.flags == flagsOf(o.fully_ready, o.readiness_score)
  // SPEC R8
  ensures o.readiness_score == 0.0 || o.readiness_score == 25.0 || o.readiness_score == 50.0 || o.readiness_score == 75.0 || o.readiness_score == 100.0
{
  var einvoice := rawTrue(rawEinvoiceReady);
  var drr := rawTrue(rawDrrReady);
  var platform := platformFlag(rawPlatformAssessed, rawPlatformNotApplicable);
  var oss := ossFlag(rawOssConfigured, rawOssNotApplicable);
  RawFlagOrBridge(rawPlatformAssessed, rawPlatformNotApplicable, rawOssConfigured, rawOssNotApplicable);
  o := TwinCompute(einvoice, drr, platform, oss);
}

method RawPostconditionConsumer(
  rawEinvoiceReady: RawBool,
  rawDrrReady: RawBool,
  rawPlatformAssessed: RawBool,
  rawPlatformNotApplicable: RawBool,
  rawOssConfigured: RawBool,
  rawOssNotApplicable: RawBool)
{
  var o := TwinComputeRaw(rawEinvoiceReady, rawDrrReady, rawPlatformAssessed, rawPlatformNotApplicable, rawOssConfigured, rawOssNotApplicable);
  assert o.dimensions_met == dimsMetOf(rawTrue(rawEinvoiceReady), rawTrue(rawDrrReady), platformFlag(rawPlatformAssessed, rawPlatformNotApplicable), ossFlag(rawOssConfigured, rawOssNotApplicable));
  assert o.dimensions_total == 4;
  assert o.readiness_score == (o.dimensions_met as real) * 25.0;
  assert o.gaps == gapsOf(rawTrue(rawEinvoiceReady), rawTrue(rawDrrReady), platformFlag(rawPlatformAssessed, rawPlatformNotApplicable), ossFlag(rawOssConfigured, rawOssNotApplicable));
  assert o.fully_ready == (o.dimensions_met == 4);
  assert o.timeline_obligations == TimelineTwin();
  assert o.flags == flagsOf(o.fully_ready, o.readiness_score);
  assert o.readiness_score == 0.0 || o.readiness_score == 25.0 || o.readiness_score == 50.0 || o.readiness_score == 75.0 || o.readiness_score == 100.0;
}

method ConcreteRawConsumer()
{
  var a := TwinComputeRaw(SomeBool(true), SomeBool(true), SomeBool(true), NoBool, SomeBool(false), SomeBool(true));
  assert a.dimensions_met == 4 && a.readiness_score == 100.0;
  assert a.gaps == [];

  var b := TwinComputeRaw(SomeBool(true), SomeBool(true), NoBool, NoBool, NoBool, NoBool);
  assert b.dimensions_met == 2 && b.readiness_score == 50.0;
  assert b.gaps == ["platform", "oss"];

  var c := TwinComputeRaw(NoBool, NoBool, SomeBool(false), SomeBool(true), NoBool, SomeBool(false));
  assert c.dimensions_met == 1 && c.readiness_score == 25.0;
  assert c.gaps == ["einvoice", "drr", "oss"];

  var d := TwinComputeRaw(SomeBool(false), SomeBool(false), SomeBool(true), NoBool, SomeBool(true), SomeBool(false));
  assert d.dimensions_met == 2 && d.flags == ["VIDA_READINESS_ASSESSED", "VIDA_PARTIALLY_READY"];
}
