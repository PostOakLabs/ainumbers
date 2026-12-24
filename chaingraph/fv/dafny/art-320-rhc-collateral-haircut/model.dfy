// Model of the collateral haircut for tokenised stock: extra haircut for a stale price feed, a
// sequencer outage inside or outside its grace period, and a halted underlying market, added to
// the supplied base haircut and held between 0 and 1. Numbers are exact rationals.

datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JNaN | JInf(neg: bool) | JS(s: seq<char>) | JA | JO

// A number as the tool sees it: finite, not a number, or infinite.
datatype Ext = Fin(v: real) | Nan | PInf | NInf

function AsExt(j: J): Ext
{
  if j.JNum? then Fin(j.x) else if j.JInf? then (if j.neg then NInf else PInf) else Nan
}

predicate IsNum(j: J) { j.JNum? || j.JNaN? || j.JInf? }

function Sub(a: real, b: Ext): Ext
{
  match b
  case Fin(v) => Fin(a - v)
  case Nan => Nan
  case PInf => NInf
  case NInf => PInf
}

predicate Gt(a: Ext, b: Ext)
{
  match a
  case Fin(x) => (b.Fin? && x > b.v) || b.NInf?
  case Nan => false
  case PInf => b.Fin? || b.NInf?
  case NInf => false
}

predicate Le(a: Ext, b: Ext)
{
  !a.Nan? && !b.Nan? && !Gt(a, b)
}

datatype Out =
  | Invalid(verdict: seq<char>, liquidation_risk: seq<char>)
  | Full(verdict: seq<char>, feed_stale: bool, sequencer_down_within_grace: bool,
      sequencer_down_grace_expired: bool, underlying_halted: bool, base_haircut: real,
      extra_haircut: real, final_haircut: real, adjusted_collateral_value: real, liquidation_risk: seq<char>)

lemma ExpiredNeverWithin(a: Ext, b: Ext)
  ensures !(Gt(a, b) && Le(a, b))
{
}

method TwinCompute(position: J, base: J, now: J, feedTime: J, heartbeat: J, since: J, grace: J, isUp: J, halted: J) returns (o: Out)
  ensures o.Invalid? <==> !(position.JNum? && base.JNum? && now.JNum?)
  ensures o.Invalid? ==> o.verdict == "INVALID_INPUT"
  ensures o.Invalid? ==> o.liquidation_risk == "unknown"
  ensures o.Full? ==> o.feed_stale == (!(IsNum(feedTime) && IsNum(heartbeat)) || Gt(Sub(now.x, AsExt(feedTime)), AsExt(heartbeat)))
  ensures o.Full? ==> o.sequencer_down_within_grace == (isUp == JB(false) && IsNum(since) && Le(Sub(now.x, AsExt(since)), if IsNum(grace) then AsExt(grace) else Fin(0.0)))
  ensures o.Full? ==> o.sequencer_down_grace_expired == (isUp == JB(false) && IsNum(since) && Gt(Sub(now.x, AsExt(since)), if IsNum(grace) then AsExt(grace) else Fin(0.0)))
  ensures o.Full? ==> o.underlying_halted == (halted == JB(true))
  ensures o.Full? ==> o.base_haircut == base.x
  ensures o.Full? ==> o.extra_haircut == (if o.feed_stale then 0.1 else 0.0) + (if o.sequencer_down_within_grace then 0.05 else 0.0) + (if o.sequencer_down_grace_expired || o.underlying_halted then 0.15 else 0.0)
  ensures o.Full? ==> o.final_haircut == (if base.x + o.extra_haircut < 0.0 then 0.0 else if base.x + o.extra_haircut > 1.0 then 1.0 else base.x + o.extra_haircut)
  ensures o.Full? ==> o.adjusted_collateral_value == position.x * (1.0 - o.final_haircut)
  ensures o.Full? ==> o.liquidation_risk == (if o.sequencer_down_grace_expired || o.underlying_halted then "blocked" else if o.feed_stale || o.sequencer_down_within_grace then "elevated" else "normal")
  ensures o.Full? ==> o.verdict == (if o.sequencer_down_grace_expired || o.underlying_halted then "LIQUIDATION_BLOCKED" else "HAIRCUT_COMPUTED")
{
  if !position.JNum? || !base.JNum? || !now.JNum? {
    return Invalid("INVALID_INPUT", "unknown");
  }
  var stale := true;
  if IsNum(feedTime) && IsNum(heartbeat) {
    stale := Gt(Sub(now.x, AsExt(feedTime)), AsExt(heartbeat));
  }
  var limit := Fin(0.0);
  if IsNum(grace) {
    limit := AsExt(grace);
  }
  var down := isUp == JB(false);
  var within := down && IsNum(since) && Le(Sub(now.x, AsExt(since)), limit);
  var expired := down && IsNum(since) && Gt(Sub(now.x, AsExt(since)), limit);
  var stopped := halted == JB(true);
  var extra := 0.0;
  if stale {
    extra := extra + 0.1;
  }
  if within {
    extra := extra + 0.05;
  }
  var blocked := expired || stopped;
  if blocked {
    extra := extra + 0.15;
  }
  var total := base.x + extra;
  var final := if total < 0.0 then 0.0 else if total > 1.0 then 1.0 else total;
  var risk := "normal";
  if blocked {
    risk := "blocked";
  } else if stale || within {
    risk := "elevated";
  }
  o := Full(if blocked then "LIQUIDATION_BLOCKED" else "HAIRCUT_COMPUTED", stale, within, expired, stopped, base.x, extra, final, position.x * (1.0 - final), risk);
}

method TwinComputeFull(position: J, base: J, now: J, feedTime: J, heartbeat: J, since: J, grace: J, isUp: J, halted: J) returns (o: Out)
{
  o := TwinCompute(position, base, now, feedTime, heartbeat, since, grace, isUp, halted);
}

method AssertSpec(position: J, base: J, now: J, feedTime: J, heartbeat: J, since: J, grace: J, isUp: J, halted: J)
{
  var o := TwinCompute(position, base, now, feedTime, heartbeat, since, grace, isUp, halted);
  assert o.Invalid? <==> !(position.JNum? && base.JNum? && now.JNum?);
  assert o.Invalid? ==> o.verdict == "INVALID_INPUT";
  assert o.Invalid? ==> o.liquidation_risk == "unknown";
  assert o.Full? ==> o.feed_stale == (!(IsNum(feedTime) && IsNum(heartbeat)) || Gt(Sub(now.x, AsExt(feedTime)), AsExt(heartbeat)));
  assert o.Full? ==> o.sequencer_down_within_grace == (isUp == JB(false) && IsNum(since) && Le(Sub(now.x, AsExt(since)), if IsNum(grace) then AsExt(grace) else Fin(0.0)));
  assert o.Full? ==> o.sequencer_down_grace_expired == (isUp == JB(false) && IsNum(since) && Gt(Sub(now.x, AsExt(since)), if IsNum(grace) then AsExt(grace) else Fin(0.0)));
  assert o.Full? ==> o.underlying_halted == (halted == JB(true));
  assert o.Full? ==> o.base_haircut == base.x;
  assert o.Full? ==> o.extra_haircut == (if o.feed_stale then 0.1 else 0.0) + (if o.sequencer_down_within_grace then 0.05 else 0.0) + (if o.sequencer_down_grace_expired || o.underlying_halted then 0.15 else 0.0);
  assert o.Full? ==> o.final_haircut == (if base.x + o.extra_haircut < 0.0 then 0.0 else if base.x + o.extra_haircut > 1.0 then 1.0 else base.x + o.extra_haircut);
  assert o.Full? ==> o.adjusted_collateral_value == position.x * (1.0 - o.final_haircut);
  assert o.Full? ==> o.liquidation_risk == (if o.sequencer_down_grace_expired || o.underlying_halted then "blocked" else if o.feed_stale || o.sequencer_down_within_grace then "elevated" else "normal");
  assert o.Full? ==> o.verdict == (if o.sequencer_down_grace_expired || o.underlying_halted then "LIQUIDATION_BLOCKED" else "HAIRCUT_COMPUTED");
}
