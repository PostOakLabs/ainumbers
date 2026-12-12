// Target: art-376-score-payee-name-match
// Dafny model. Model of compute(pp)'s scoring decision over exact ints
// and seq<char>. NO float types anywhere.
// The driver resolves normalization and both integer Levenshtein distances;
// Dafny takes the higher score, applies the declared band thresholds and
// echoes the versioned algorithm fields.

const ALGORITHM_VERSION: seq<char> := "vop-namematch-1.0.0"

function maxInt(a: int, b: int): int
{
  if a >= b then a else b
}

function bandFor(score: int, matchT: int, closeT: int): seq<char>
{
  if score >= matchT then "MATCH"
  else if score >= closeT then "CLOSE_MATCH"
  else "NO_MATCH"
}

datatype Out = Out(
  score: int,
  band: seq<char>,
  version: seq<char>,
  match_t: int,
  close_t: int,
  norm_account: seq<char>,
  norm_reference: seq<char>,
  suffix_stripped: bool,
  translit: bool
)

lemma ScoreHelpers()
  ensures maxInt(100, 100) == 100
  ensures maxInt(87, 92) == 92
  ensures bandFor(100, 95, 80) == "MATCH"
  ensures bandFor(87, 95, 80) == "CLOSE_MATCH"
  ensures bandFor(40, 95, 80) == "NO_MATCH"
{
}

method TwinCompute(
  plain_score: int, token_score: int, match_t_in: int, close_t_in: int,
  norm_account_in: seq<char>, norm_reference_in: seq<char>, suffix_stripped_in: bool
) returns (o: Out)
  requires 0 <= plain_score <= 100 && 0 <= token_score <= 100
  // SPEC S1
  ensures o.score == maxInt(plain_score, token_score)
  // SPEC S2
  ensures o.band == bandFor(o.score, o.match_t, o.close_t)
  // SPEC S3
  ensures o.version == ALGORITHM_VERSION
  // SPEC S4
  ensures o.match_t == match_t_in
  // SPEC S5
  ensures o.close_t == close_t_in
  // SPEC S6
  ensures o.norm_account == norm_account_in
  // SPEC S7
  ensures o.norm_reference == norm_reference_in
  // SPEC S8
  ensures o.suffix_stripped == suffix_stripped_in
  // SPEC S9
  ensures o.translit == false
  // CANDIDATE S10
  ensures o.score >= plain_score && o.score >= token_score
  // CANDIDATE S11
  ensures o.band == "MATCH" ==> o.score >= o.match_t
{
  var sc := maxInt(plain_score, token_score);
  ScoreHelpers();
  o := Out(sc, bandFor(sc, match_t_in, close_t_in), ALGORITHM_VERSION,
           match_t_in, close_t_in, norm_account_in, norm_reference_in,
           suffix_stripped_in, false);
}

method AssertSpec(
  plain_score: int, token_score: int, match_t_in: int, close_t_in: int,
  norm_account_in: seq<char>, norm_reference_in: seq<char>, suffix_stripped_in: bool
)
  requires 0 <= plain_score <= 100 && 0 <= token_score <= 100
{
  var o := TwinCompute(plain_score, token_score, match_t_in, close_t_in,
                       norm_account_in, norm_reference_in, suffix_stripped_in);
  assert o.score == maxInt(plain_score, token_score);
  assert o.band == bandFor(o.score, o.match_t, o.close_t);
  assert o.version == ALGORITHM_VERSION;
  assert o.match_t == match_t_in;
  assert o.close_t == close_t_in;
  assert o.norm_account == norm_account_in;
  assert o.norm_reference == norm_reference_in;
  assert o.suffix_stripped == suffix_stripped_in;
  assert o.translit == false;
  assert o.score >= plain_score && o.score >= token_score;
  assert o.band == "MATCH" ==> o.score >= o.match_t;
}
