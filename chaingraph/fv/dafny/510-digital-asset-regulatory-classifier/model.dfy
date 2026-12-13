// Target: 510-digital-asset-regulatory-classifier
// Machine-checked model over exact rationals.
//
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// The only numeric input is market_cap_eur, compared to the exact threshold
// 500000000; there is no money arithmetic and no rounding in this kernel.
// asset/jurisdiction/issuer are post-classification int codes supplied by the
// twin driver in manifest enum order; applies/flag are seq<char>, with ""
// representing the kernel's null flag (driver restores JS null).
// Proven properties over exact rationals.

function {:opaque} geniusVerdict(asset: int, jurisdiction: int, transfer_value: bool): seq<char>
{
  if asset == 6 then "EXEMPT"
  else if asset == 1 && jurisdiction == 0 && transfer_value then "APPLIES"
  else "NOT APPLICABLE"
}

function {:opaque} geniusFlagCode(asset: int, jurisdiction: int, transfer_value: bool): seq<char>
{
  if asset == 6 then "CBDC_EXEMPT_GENIUS"
  else if asset == 1 && jurisdiction == 0 && transfer_value then "GENIUS_ACT_APPLIES"
  else ""
}

function mifidApplies(asset: int, issuer: int, economic_rights: bool): bool
{
  asset == 0 && (economic_rights || issuer == 2 || issuer == 3)
}

function {:opaque} mifidVerdict(asset: int, issuer: int, economic_rights: bool): seq<char>
{
  if mifidApplies(asset, issuer, economic_rights) then "APPLIES" else "NOT APPLICABLE"
}

function {:opaque} mifidFlagCode(asset: int, issuer: int, economic_rights: bool): seq<char>
{
  if mifidApplies(asset, issuer, economic_rights) then "MIFID_II_FINANCIAL_INSTRUMENT" else ""
}

function {:opaque} micaVerdict(asset: int, jurisdiction: int, issuer: int, economic_rights: bool, transfer_value: bool): seq<char>
{
  if mifidApplies(asset, issuer, economic_rights) then "NOT APPLICABLE"
  else if asset == 2 && jurisdiction == 1 && transfer_value then "APPLIES"
  else if asset == 3 && jurisdiction == 1 then "NOTE"
  else if asset == 4 && jurisdiction == 1 then "APPLIES"
  else if jurisdiction == 1 then "APPLIES"
  else "NOT APPLICABLE"
}

function {:opaque} micaFlagCode(asset: int, jurisdiction: int, issuer: int, economic_rights: bool, transfer_value: bool): seq<char>
{
  if mifidApplies(asset, issuer, economic_rights) then ""
  else if asset == 2 && jurisdiction == 1 && transfer_value then "MICA_EMT_APPLIES"
  else if asset == 3 && jurisdiction == 1 then "MICA_TITLE_III_NOTE"
  else if asset == 4 && jurisdiction == 1 then "MICA_TITLE_IV_APPLIES"
  else if jurisdiction == 1 then "MICA_TITLE_IV_APPLIES"
  else ""
}

function {:opaque} dltVerdict(asset: int, jurisdiction: int, on_dlt: bool, market_cap_known: bool, market_cap_eur: real): seq<char>
{
  if asset == 0 && on_dlt && jurisdiction == 1 then
    if !market_cap_known then "UNKNOWN"
    else if market_cap_eur <= 500000000.0 then "ELIGIBLE"
    else "NOT ELIGIBLE"
  else "N/A"
}

function {:opaque} dltFlagCode(asset: int, jurisdiction: int, on_dlt: bool, market_cap_known: bool, market_cap_eur: real): seq<char>
{
  if asset == 0 && on_dlt && jurisdiction == 1 then
    if !market_cap_known then ""
    else if market_cap_eur <= 500000000.0 then "DLT_PILOT_ELIGIBLE"
    else "DLT_PILOT_THRESHOLD_EXCEEDED"
  else ""
}

datatype Out = Out(
  genius_applies: seq<char>,
  genius_flag: seq<char>,
  mifid_applies: seq<char>,
  mifid_flag: seq<char>,
  mica_applies: seq<char>,
  mica_flag: seq<char>,
  dlt_applies: seq<char>,
  dlt_flag: seq<char>,
  result_count: int
)

lemma GeniusIffs(asset: int, jurisdiction: int, transfer_value: bool)
  ensures (geniusVerdict(asset, jurisdiction, transfer_value) == "EXEMPT") <==> (asset == 6)
  ensures (geniusVerdict(asset, jurisdiction, transfer_value) == "APPLIES") <==> (asset == 1 && jurisdiction == 0 && transfer_value)
  ensures (geniusVerdict(asset, jurisdiction, transfer_value) == "NOT APPLICABLE") <==> (!(asset == 6) && !(asset == 1 && jurisdiction == 0 && transfer_value))
{
  reveal geniusVerdict();
  if asset == 6 {
    assert geniusVerdict(asset, jurisdiction, transfer_value) == "EXEMPT";
  } else if asset == 1 && jurisdiction == 0 && transfer_value {
    assert geniusVerdict(asset, jurisdiction, transfer_value) == "APPLIES";
  } else {
    assert geniusVerdict(asset, jurisdiction, transfer_value) == "NOT APPLICABLE";
  }
}

lemma MifidIffs(asset: int, issuer: int, economic_rights: bool)
  ensures (mifidVerdict(asset, issuer, economic_rights) == "APPLIES") <==> (asset == 0 && (economic_rights || issuer == 2 || issuer == 3))
  ensures (mifidVerdict(asset, issuer, economic_rights) == "NOT APPLICABLE") <==> (!(asset == 0 && (economic_rights || issuer == 2 || issuer == 3)))
{
  reveal mifidVerdict();
  if asset == 0 && (economic_rights || issuer == 2 || issuer == 3) {
    assert mifidVerdict(asset, issuer, economic_rights) == "APPLIES";
  } else {
    assert mifidVerdict(asset, issuer, economic_rights) == "NOT APPLICABLE";
  }
}

lemma MicaIffs(asset: int, jurisdiction: int, issuer: int, economic_rights: bool, transfer_value: bool)
  ensures (micaVerdict(asset, jurisdiction, issuer, economic_rights, transfer_value) == "NOT APPLICABLE") <==> ((asset == 0 && (economic_rights || issuer == 2 || issuer == 3)) || jurisdiction != 1)
  ensures (micaVerdict(asset, jurisdiction, issuer, economic_rights, transfer_value) == "APPLIES") <==> (!(asset == 0 && (economic_rights || issuer == 2 || issuer == 3)) && jurisdiction == 1 && asset != 3)
  ensures (micaVerdict(asset, jurisdiction, issuer, economic_rights, transfer_value) == "NOTE") <==> (!(asset == 0 && (economic_rights || issuer == 2 || issuer == 3)) && jurisdiction == 1 && asset == 3)
{
  reveal micaVerdict();
  if asset == 0 && (economic_rights || issuer == 2 || issuer == 3) {
    assert micaVerdict(asset, jurisdiction, issuer, economic_rights, transfer_value) == "NOT APPLICABLE";
  } else if jurisdiction == 1 {
    if asset == 3 {
      assert micaVerdict(asset, jurisdiction, issuer, economic_rights, transfer_value) == "NOTE";
    } else {
      assert micaVerdict(asset, jurisdiction, issuer, economic_rights, transfer_value) == "APPLIES";
    }
  } else {
    assert micaVerdict(asset, jurisdiction, issuer, economic_rights, transfer_value) == "NOT APPLICABLE";
  }
}

lemma DltIffs(asset: int, jurisdiction: int, on_dlt: bool, market_cap_known: bool, market_cap_eur: real)
  ensures (dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur) == "ELIGIBLE") <==> (asset == 0 && on_dlt && jurisdiction == 1 && market_cap_known && market_cap_eur <= 500000000.0)
  ensures (dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur) == "NOT ELIGIBLE") <==> (asset == 0 && on_dlt && jurisdiction == 1 && market_cap_known && market_cap_eur > 500000000.0)
  ensures (dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur) == "UNKNOWN") <==> (asset == 0 && on_dlt && jurisdiction == 1 && !market_cap_known)
  ensures (dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur) == "N/A") <==> (!(asset == 0 && on_dlt && jurisdiction == 1))
{
  reveal dltVerdict();
  if asset == 0 && on_dlt && jurisdiction == 1 {
    if !market_cap_known {
      assert dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur) == "UNKNOWN";
    } else if market_cap_eur <= 500000000.0 {
      assert dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur) == "ELIGIBLE";
    } else {
      assert dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur) == "NOT ELIGIBLE";
    }
  } else {
    assert dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur) == "N/A";
  }
}

lemma DltEligibleImplies(asset: int, jurisdiction: int, issuer: int, economic_rights: bool, transfer_value: bool, on_dlt: bool, market_cap_known: bool, market_cap_eur: real)
  ensures (dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur) == "ELIGIBLE") ==> (mifidVerdict(asset, issuer, economic_rights) == "APPLIES" || micaVerdict(asset, jurisdiction, issuer, economic_rights, transfer_value) == "APPLIES")
{
  if dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur) == "ELIGIBLE" {
    DltIffs(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur);
    MifidIffs(asset, issuer, economic_rights);
    MicaIffs(asset, jurisdiction, issuer, economic_rights, transfer_value);
    if asset == 0 && (economic_rights || issuer == 2 || issuer == 3) {
      assert mifidVerdict(asset, issuer, economic_rights) == "APPLIES";
    } else {
      assert micaVerdict(asset, jurisdiction, issuer, economic_rights, transfer_value) == "APPLIES";
    }
  }
}

method TwinCompute(
  asset: int,
  jurisdiction: int,
  issuer: int,
  transfer_value: bool,
  economic_rights: bool,
  on_dlt: bool,
  market_cap_known: bool,
  market_cap_eur: real
) returns (o: Out)
  // SPEC S1
  ensures o.genius_applies == geniusVerdict(asset, jurisdiction, transfer_value)
  // SPEC S2
  ensures (o.genius_applies == "EXEMPT") <==> (asset == 6)
  // SPEC S3
  ensures (o.genius_applies == "APPLIES") <==> (asset == 1 && jurisdiction == 0 && transfer_value)
  // SPEC S4
  ensures (o.genius_applies == "NOT APPLICABLE") <==> (!(asset == 6) && !(asset == 1 && jurisdiction == 0 && transfer_value))
  // SPEC S5
  ensures o.genius_flag == geniusFlagCode(asset, jurisdiction, transfer_value)
  // SPEC S6
  ensures o.mifid_applies == mifidVerdict(asset, issuer, economic_rights)
  // SPEC S7
  ensures (o.mifid_applies == "APPLIES") <==> (asset == 0 && (economic_rights || issuer == 2 || issuer == 3))
  // SPEC S8
  ensures (o.mifid_applies == "NOT APPLICABLE") <==> (!(asset == 0 && (economic_rights || issuer == 2 || issuer == 3)))
  // SPEC S9
  ensures o.mifid_flag == mifidFlagCode(asset, issuer, economic_rights)
  // SPEC S10
  ensures o.mica_applies == micaVerdict(asset, jurisdiction, issuer, economic_rights, transfer_value)
  // SPEC S11
  ensures (o.mica_applies == "NOT APPLICABLE") <==> ((asset == 0 && (economic_rights || issuer == 2 || issuer == 3)) || jurisdiction != 1)
  // SPEC S12
  ensures (o.mica_applies == "APPLIES") <==> (!(asset == 0 && (economic_rights || issuer == 2 || issuer == 3)) && jurisdiction == 1 && asset != 3)
  // SPEC S13
  ensures (o.mica_applies == "NOTE") <==> (!(asset == 0 && (economic_rights || issuer == 2 || issuer == 3)) && jurisdiction == 1 && asset == 3)
  // SPEC S14
  ensures o.mica_flag == micaFlagCode(asset, jurisdiction, issuer, economic_rights, transfer_value)
  // SPEC S15
  ensures o.dlt_applies == dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur)
  // SPEC S16
  ensures (o.dlt_applies == "ELIGIBLE") <==> (asset == 0 && on_dlt && jurisdiction == 1 && market_cap_known && market_cap_eur <= 500000000.0)
  // SPEC S17
  ensures (o.dlt_applies == "NOT ELIGIBLE") <==> (asset == 0 && on_dlt && jurisdiction == 1 && market_cap_known && market_cap_eur > 500000000.0)
  // SPEC S18
  ensures (o.dlt_applies == "UNKNOWN") <==> (asset == 0 && on_dlt && jurisdiction == 1 && !market_cap_known)
  // SPEC S19
  ensures (o.dlt_applies == "N/A") <==> (!(asset == 0 && on_dlt && jurisdiction == 1))
  // SPEC S20
  ensures o.dlt_flag == dltFlagCode(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur)
  // SPEC S21
  ensures o.result_count == 4
  // The combined branch-coverage property is discharged by the domain lemmas
  // below and asserted verbatim by the postcondition consumer.
  //
  //
  // Additional proven property.
  ensures (o.dlt_applies == "ELIGIBLE") ==> (o.mifid_applies == "APPLIES" || o.mica_applies == "APPLIES")
{
  GeniusIffs(asset, jurisdiction, transfer_value);
  MifidIffs(asset, issuer, economic_rights);
  MicaIffs(asset, jurisdiction, issuer, economic_rights, transfer_value);
  DltIffs(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur);
  DltEligibleImplies(asset, jurisdiction, issuer, economic_rights, transfer_value, on_dlt, market_cap_known, market_cap_eur);
  o := Out(
    geniusVerdict(asset, jurisdiction, transfer_value),
    geniusFlagCode(asset, jurisdiction, transfer_value),
    mifidVerdict(asset, issuer, economic_rights),
    mifidFlagCode(asset, issuer, economic_rights),
    micaVerdict(asset, jurisdiction, issuer, economic_rights, transfer_value),
    micaFlagCode(asset, jurisdiction, issuer, economic_rights, transfer_value),
    dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur),
    dltFlagCode(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur),
    4
  );
}

// Postcondition consumer: re-asserts every reconciled property from TwinCompute.
//
method TwinPostconditionConsumer(
  asset: int,
  jurisdiction: int,
  issuer: int,
  transfer_value: bool,
  economic_rights: bool,
  on_dlt: bool,
  market_cap_known: bool,
  market_cap_eur: real
)
{
  var o := TwinCompute(asset, jurisdiction, issuer, transfer_value, economic_rights, on_dlt, market_cap_known, market_cap_eur);
  assert o.genius_applies == geniusVerdict(asset, jurisdiction, transfer_value);
  assert (o.genius_applies == "EXEMPT") <==> (asset == 6);
  assert (o.genius_applies == "APPLIES") <==> (asset == 1 && jurisdiction == 0 && transfer_value);
  assert (o.genius_applies == "NOT APPLICABLE") <==> (!(asset == 6) && !(asset == 1 && jurisdiction == 0 && transfer_value));
  assert o.genius_flag == geniusFlagCode(asset, jurisdiction, transfer_value);
  assert o.mifid_applies == mifidVerdict(asset, issuer, economic_rights);
  assert (o.mifid_applies == "APPLIES") <==> (asset == 0 && (economic_rights || issuer == 2 || issuer == 3));
  assert (o.mifid_applies == "NOT APPLICABLE") <==> (!(asset == 0 && (economic_rights || issuer == 2 || issuer == 3)));
  assert o.mifid_flag == mifidFlagCode(asset, issuer, economic_rights);
  assert o.mica_applies == micaVerdict(asset, jurisdiction, issuer, economic_rights, transfer_value);
  assert (o.mica_applies == "NOT APPLICABLE") <==> ((asset == 0 && (economic_rights || issuer == 2 || issuer == 3)) || jurisdiction != 1);
  assert (o.mica_applies == "APPLIES") <==> (!(asset == 0 && (economic_rights || issuer == 2 || issuer == 3)) && jurisdiction == 1 && asset != 3);
  assert (o.mica_applies == "NOTE") <==> (!(asset == 0 && (economic_rights || issuer == 2 || issuer == 3)) && jurisdiction == 1 && asset == 3);
  assert o.mica_flag == micaFlagCode(asset, jurisdiction, issuer, economic_rights, transfer_value);
  assert o.dlt_applies == dltVerdict(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur);
  assert (o.dlt_applies == "ELIGIBLE") <==> (asset == 0 && on_dlt && jurisdiction == 1 && market_cap_known && market_cap_eur <= 500000000.0);
  assert (o.dlt_applies == "NOT ELIGIBLE") <==> (asset == 0 && on_dlt && jurisdiction == 1 && market_cap_known && market_cap_eur > 500000000.0);
  assert (o.dlt_applies == "UNKNOWN") <==> (asset == 0 && on_dlt && jurisdiction == 1 && !market_cap_known);
  assert (o.dlt_applies == "N/A") <==> (!(asset == 0 && on_dlt && jurisdiction == 1));
  assert o.dlt_flag == dltFlagCode(asset, jurisdiction, on_dlt, market_cap_known, market_cap_eur);
  assert o.result_count == 4;
  assert (o.genius_applies == "EXEMPT" || o.genius_applies == "APPLIES" || o.genius_applies == "NOT APPLICABLE") && (o.mifid_applies == "APPLIES" || o.mifid_applies == "NOT APPLICABLE") && (o.mica_applies == "APPLIES" || o.mica_applies == "NOTE" || o.mica_applies == "NOT APPLICABLE") && (o.dlt_applies == "ELIGIBLE" || o.dlt_applies == "NOT ELIGIBLE" || o.dlt_applies == "UNKNOWN" || o.dlt_applies == "N/A");
  assert (o.dlt_applies == "ELIGIBLE") ==> (o.mifid_applies == "APPLIES" || o.mica_applies == "APPLIES");
}
