// String- and boolean-only Dafny model of
// art-94-eccn-dual-use-classifier.
// Faithful port of compute(pp) in the pinned kernel.
//
// Exact strings, booleans and finite sequences only. No floating point, no
// real, no numbers other than indices, and no verification escapes.
//
// The raw product fields arrive tagged (absent, string or other). The defaults,
// lowercasing,
// keyword matching, the ordered first match in the 12-entry tree, the
// heightened-destination list, the red-flag end-use and end-user lists, licence
// logic, red-flag messages and every output field live in this model.

const DefaultBasis: string := "No controlled item attributes matched — defaulting to EAR99"
const EmergingTechNote: string := "EU Annex I updated 15 Nov 2025 for quantum/semiconductor/AM/peptide controls. BIS emerging-tech rules in force. Verify current ECCN against 15 CFR Part 774 and EU Reg. 2021/821 Annex I."
const OutputNote: string := "SIMPLIFIED DECISION TREE — decision-support draft only. Classification may be incomplete. Consult export counsel and the current EAR (15 CFR Parts 730–774) and EU Reg. 2021/821 Annex I for binding classification."
const EuAnnexUpdate: string := "2025-11-15"
const BisAffiliatesRule: string := "2025-09-29"
const ReferenceVersion: string := "2026-06"

const RedFlagUseMsg: string := "End use flagged as controlled / WMD-related"
const RedFlagUserMsg: string := "End user type is government-restricted or entity-listed"
const RedFlagDestMsg: string := "Destination country under heightened EAR/EU scrutiny"

// ---- keyword and trigger tables ----

const NuclearKws: seq<string> := ["nuclear", "uranium", "plutonium", "reactor", "enrichment"]
const BioKws: seq<string> := ["pathogen", "biological agent", "toxin", "chemical precursor", "nerve agent", "sarin", "vx"]
const PeptideKws: seq<string> := ["peptide synthesizer", "benchtop peptide", "oligonucleotide synthesizer"]
const AdditiveKws: seq<string> := ["additive manufacturing", "3d printing metal", "powder bed fusion", "directed energy deposition"]
const SemiKws: seq<string> := ["advanced semiconductor", "quantum chip", "ai accelerator", "hbm memory", "chip on wafer", "logic chip"]
const SemiEquipKws: seq<string> := ["semiconductor equipment", "lithography", "etch", "deposition", "wafer fab"]
const QuantumKws: seq<string> := ["quantum computer", "qubit", "quantum sensing", "quantum key distribution", "qkd"]
const EncryptionKws: seq<string> := ["encryption", "cryptographic module", "vpn appliance", "hsm"]
const TelecomKws: seq<string> := ["telecom", "satellite", "radio frequency", "radar", "sonar"]
const SensorsKws: seq<string> := ["inertial navigation", "ins", "gyroscope", "accelerometer military", "gps jamming"]
const AerospaceKws: seq<string> := ["missile", "rocket", "propulsion", "unmanned aerial vehicle", "uav", "drone propulsion"]
const SoftwareKws: seq<string> := ["intrusion software", "exploit", "malware", "spyware", "surveillance software"]

const RedFlagEndUses: seq<string> := ["weapons_of_mass_destruction", "military_end_use", "listed_entity", "nuclear_use", "rocket_propulsion"]
const RedFlagEndUsers: seq<string> := ["military", "government_restricted", "entity_list"]
const HeightenedCountries: seq<string> := ["ru", "by", "ir", "kp", "cu", "sy", "cn_military", "ve"]

// ---- data types ----

datatype Classification = Classification(
  eccn: string,
  annex: string,
  regime: string,
  description: string,
  baseLicence: bool
)

datatype Output = Output(
  eccn: string,
  eu_annex_i_category: string,
  controlling_regime: string,
  licence_required: bool,
  red_flags: seq<string>,
  classification_basis: string,
  emerging_tech_note: string,
  eu_dual_use_annex_update: string,
  bis_affiliates_rule: string,
  reference_version: string,
  note: string
)

// ---- string helpers ----

// ASCII lowercasing: kernel String.prototype.toLowerCase on ASCII text.
function LowerChar(c: char): char {
  if c == 'A' then 'a'
  else if c == 'B' then 'b'
  else if c == 'C' then 'c'
  else if c == 'D' then 'd'
  else if c == 'E' then 'e'
  else if c == 'F' then 'f'
  else if c == 'G' then 'g'
  else if c == 'H' then 'h'
  else if c == 'I' then 'i'
  else if c == 'J' then 'j'
  else if c == 'K' then 'k'
  else if c == 'L' then 'l'
  else if c == 'M' then 'm'
  else if c == 'N' then 'n'
  else if c == 'O' then 'o'
  else if c == 'P' then 'p'
  else if c == 'Q' then 'q'
  else if c == 'R' then 'r'
  else if c == 'S' then 's'
  else if c == 'T' then 't'
  else if c == 'U' then 'u'
  else if c == 'V' then 'v'
  else if c == 'W' then 'w'
  else if c == 'X' then 'x'
  else if c == 'Y' then 'y'
  else if c == 'Z' then 'z'
  else c
}

function LowerStr(s: string): string
  decreases |s|
{
  if |s| == 0 then ""
  else [LowerChar(s[0])] + LowerStr(s[1..])
}

// Kernel String.prototype.includes: an empty needle is present everywhere.
function IncludesFrom(hay: string, needle: string, i: nat): bool
  requires i <= |hay|
  decreases |hay| - i
{
  if |needle| == 0 then true
  else if i + |needle| > |hay| then false
  else if hay[i..i + |needle|] == needle then true
  else IncludesFrom(hay, needle, i + 1)
}

function Includes(hay: string, needle: string): bool {
  if |hay| < |needle| then false else IncludesFrom(hay, needle, 0)
}

// Some lowercased attribute includes kw.
function AttrHitFrom(attrs: seq<string>, kw: string, i: nat): bool
  requires i <= |attrs|
  decreases |attrs| - i
{
  if i == |attrs| then false
  else Includes(LowerStr(attrs[i]), kw) || AttrHitFrom(attrs, kw, i + 1)
}

function AttrHit(attrs: seq<string>, kw: string): bool {
  AttrHitFrom(attrs, kw, 0)
}

// Attribute hit OR lowercased end_use hit, as in the kernel walk.
function KwHit(attrs: seq<string>, eu: string, kw: string): bool {
  AttrHit(attrs, kw) || Includes(eu, kw)
}

function KwListHitFrom(kws: seq<string>, attrs: seq<string>, eu: string, i: nat): bool
  requires i <= |kws|
  decreases |kws| - i
{
  if i == |kws| then false
  else KwHit(attrs, eu, kws[i]) || KwListHitFrom(kws, attrs, eu, i + 1)
}

function KwListHit(kws: seq<string>, attrs: seq<string>, eu: string): bool {
  KwListHitFrom(kws, attrs, eu, 0)
}

// Any needle included in a lowercased haystack (red-flag and country lists).
function LowerHitFrom(lo: string, needles: seq<string>, i: nat): bool
  requires i <= |needles|
  decreases |needles| - i
{
  if i == |needles| then false
  else Includes(lo, needles[i]) || LowerHitFrom(lo, needles, i + 1)
}

function LowerHit(lo: string, needles: seq<string>): bool {
  LowerHitFrom(lo, needles, 0)
}

// ---- license trigger predicates ----

function HasRedFlagUse(endUse: string): bool {
  LowerHit(LowerStr(endUse), RedFlagEndUses)
}

function HasRedFlagUser(endUser: string): bool {
  LowerHit(LowerStr(endUser), RedFlagEndUsers)
}

function HasHeightenedDest(dest: string): bool {
  LowerHit(LowerStr(dest), HeightenedCountries)
}

// ---- tree entry constructors ----

function Entry0(): Classification {
  Classification("0A001", "Category 0", "NSG", "Nuclear materials, facilities, and equipment", true)
}

function Entry1(): Classification {
  Classification("1C351", "Category 1", "AG", "Biological and chemical agents / precursors", true)
}

function Entry2(): Classification {
  Classification("2B352", "Category 2", "AG", "Peptide / oligonucleotide synthesizers (2025 emerging-tech control)", true)
}

function Entry3(): Classification {
  Classification("2B001", "Category 2", "Wassenaar", "Controlled additive manufacturing / 3D metal printing (2025 Wassenaar update)", true)
}

function Entry4(): Classification {
  Classification("3A090", "Category 3", "Wassenaar", "Advanced semiconductors / AI accelerators (2025 emerging-tech control)", true)
}

function Entry5(): Classification {
  Classification("3B001", "Category 3", "Wassenaar", "Semiconductor manufacturing equipment", true)
}

function Entry6(): Classification {
  Classification("3A001.a.5", "Category 3", "Wassenaar", "Quantum computing / sensing systems (2025 Wassenaar update)", true)
}

function Entry7(): Classification {
  Classification("5E002", "Category 5 Part 2", "Wassenaar", "Encryption / cryptographic technology", true)
}

function Entry8(): Classification {
  Classification("5A001", "Category 5 Part 1", "Wassenaar", "Telecommunications equipment", false)
}

function Entry9(): Classification {
  Classification("7A001", "Category 7", "Wassenaar", "Inertial navigation systems", true)
}

function Entry10(): Classification {
  Classification("9A012", "Category 9", "MTCR", "Missile / aerospace propulsion systems", true)
}

function Entry11(): Classification {
  Classification("4D004", "Category 4", "Wassenaar", "Intrusion / surveillance software", true)
}

function EntryDefault(): Classification {
  Classification("EAR99", "Not listed", "None", DefaultBasis, false)
}

// ---- ordered classification tree ----

// The kernel tree order is followed.
// The helper is opaque so callers depend on its contract, not on its body.
function {:opaque} Classify(attrs: seq<string>, eu: string): Classification
  ensures KwListHit(NuclearKws, attrs, eu) ==> Classify(attrs, eu).eccn == "0A001"
  ensures !KwListHit(NuclearKws, attrs, eu) && KwListHit(BioKws, attrs, eu) ==> Classify(attrs, eu).eccn == "1C351"
  ensures !KwListHit(NuclearKws, attrs, eu) && !KwListHit(BioKws, attrs, eu) && KwListHit(PeptideKws, attrs, eu) ==> Classify(attrs, eu).eccn == "2B352"
  ensures !KwListHit(NuclearKws, attrs, eu) && !KwListHit(BioKws, attrs, eu) && !KwListHit(PeptideKws, attrs, eu) && KwListHit(AdditiveKws, attrs, eu) ==> Classify(attrs, eu).eccn == "2B001"
  ensures !KwListHit(NuclearKws, attrs, eu) && !KwListHit(BioKws, attrs, eu) && !KwListHit(PeptideKws, attrs, eu) && !KwListHit(AdditiveKws, attrs, eu) && KwListHit(SemiKws, attrs, eu) ==> Classify(attrs, eu).eccn == "3A090"
  ensures !KwListHit(NuclearKws, attrs, eu) && !KwListHit(BioKws, attrs, eu) && !KwListHit(PeptideKws, attrs, eu) && !KwListHit(AdditiveKws, attrs, eu) && !KwListHit(SemiKws, attrs, eu) && KwListHit(SemiEquipKws, attrs, eu) ==> Classify(attrs, eu).eccn == "3B001"
  ensures !KwListHit(NuclearKws, attrs, eu) && !KwListHit(BioKws, attrs, eu) && !KwListHit(PeptideKws, attrs, eu) && !KwListHit(AdditiveKws, attrs, eu) && !KwListHit(SemiKws, attrs, eu) && !KwListHit(SemiEquipKws, attrs, eu) && KwListHit(QuantumKws, attrs, eu) ==> Classify(attrs, eu).eccn == "3A001.a.5"
  ensures !KwListHit(NuclearKws, attrs, eu) && !KwListHit(BioKws, attrs, eu) && !KwListHit(PeptideKws, attrs, eu) && !KwListHit(AdditiveKws, attrs, eu) && !KwListHit(SemiKws, attrs, eu) && !KwListHit(SemiEquipKws, attrs, eu) && !KwListHit(QuantumKws, attrs, eu) && KwListHit(EncryptionKws, attrs, eu) ==> Classify(attrs, eu).eccn == "5E002"
  ensures !KwListHit(NuclearKws, attrs, eu) && !KwListHit(BioKws, attrs, eu) && !KwListHit(PeptideKws, attrs, eu) && !KwListHit(AdditiveKws, attrs, eu) && !KwListHit(SemiKws, attrs, eu) && !KwListHit(SemiEquipKws, attrs, eu) && !KwListHit(QuantumKws, attrs, eu) && !KwListHit(EncryptionKws, attrs, eu) && KwListHit(TelecomKws, attrs, eu) ==> Classify(attrs, eu).eccn == "5A001"
  ensures !KwListHit(NuclearKws, attrs, eu) && !KwListHit(BioKws, attrs, eu) && !KwListHit(PeptideKws, attrs, eu) && !KwListHit(AdditiveKws, attrs, eu) && !KwListHit(SemiKws, attrs, eu) && !KwListHit(SemiEquipKws, attrs, eu) && !KwListHit(QuantumKws, attrs, eu) && !KwListHit(EncryptionKws, attrs, eu) && !KwListHit(TelecomKws, attrs, eu) && KwListHit(SensorsKws, attrs, eu) ==> Classify(attrs, eu).eccn == "7A001"
  ensures !KwListHit(NuclearKws, attrs, eu) && !KwListHit(BioKws, attrs, eu) && !KwListHit(PeptideKws, attrs, eu) && !KwListHit(AdditiveKws, attrs, eu) && !KwListHit(SemiKws, attrs, eu) && !KwListHit(SemiEquipKws, attrs, eu) && !KwListHit(QuantumKws, attrs, eu) && !KwListHit(EncryptionKws, attrs, eu) && !KwListHit(TelecomKws, attrs, eu) && !KwListHit(SensorsKws, attrs, eu) && KwListHit(AerospaceKws, attrs, eu) ==> Classify(attrs, eu).eccn == "9A012"
  ensures !KwListHit(NuclearKws, attrs, eu) && !KwListHit(BioKws, attrs, eu) && !KwListHit(PeptideKws, attrs, eu) && !KwListHit(AdditiveKws, attrs, eu) && !KwListHit(SemiKws, attrs, eu) && !KwListHit(SemiEquipKws, attrs, eu) && !KwListHit(QuantumKws, attrs, eu) && !KwListHit(EncryptionKws, attrs, eu) && !KwListHit(TelecomKws, attrs, eu) && !KwListHit(SensorsKws, attrs, eu) && !KwListHit(AerospaceKws, attrs, eu) && KwListHit(SoftwareKws, attrs, eu) ==> Classify(attrs, eu).eccn == "4D004"
  ensures !KwListHit(NuclearKws, attrs, eu) && !KwListHit(BioKws, attrs, eu) && !KwListHit(PeptideKws, attrs, eu) && !KwListHit(AdditiveKws, attrs, eu) && !KwListHit(SemiKws, attrs, eu) && !KwListHit(SemiEquipKws, attrs, eu) && !KwListHit(QuantumKws, attrs, eu) && !KwListHit(EncryptionKws, attrs, eu) && !KwListHit(TelecomKws, attrs, eu) && !KwListHit(SensorsKws, attrs, eu) && !KwListHit(AerospaceKws, attrs, eu) && !KwListHit(SoftwareKws, attrs, eu) ==> Classify(attrs, eu).eccn == "EAR99"
  ensures Classify(attrs, eu).eccn == "0A001" ==> Classify(attrs, eu).annex == "Category 0" && Classify(attrs, eu).regime == "NSG" && Classify(attrs, eu).description == "Nuclear materials, facilities, and equipment"
  ensures Classify(attrs, eu).eccn == "1C351" ==> Classify(attrs, eu).annex == "Category 1" && Classify(attrs, eu).regime == "AG" && Classify(attrs, eu).description == "Biological and chemical agents / precursors"
  ensures Classify(attrs, eu).eccn == "2B352" ==> Classify(attrs, eu).annex == "Category 2" && Classify(attrs, eu).regime == "AG" && Classify(attrs, eu).description == "Peptide / oligonucleotide synthesizers (2025 emerging-tech control)"
  ensures Classify(attrs, eu).eccn == "2B001" ==> Classify(attrs, eu).annex == "Category 2" && Classify(attrs, eu).regime == "Wassenaar" && Classify(attrs, eu).description == "Controlled additive manufacturing / 3D metal printing (2025 Wassenaar update)"
  ensures Classify(attrs, eu).eccn == "3A090" ==> Classify(attrs, eu).annex == "Category 3" && Classify(attrs, eu).regime == "Wassenaar" && Classify(attrs, eu).description == "Advanced semiconductors / AI accelerators (2025 emerging-tech control)"
  ensures Classify(attrs, eu).eccn == "3B001" ==> Classify(attrs, eu).annex == "Category 3" && Classify(attrs, eu).regime == "Wassenaar" && Classify(attrs, eu).description == "Semiconductor manufacturing equipment"
  ensures Classify(attrs, eu).eccn == "3A001.a.5" ==> Classify(attrs, eu).annex == "Category 3" && Classify(attrs, eu).regime == "Wassenaar" && Classify(attrs, eu).description == "Quantum computing / sensing systems (2025 Wassenaar update)"
  ensures Classify(attrs, eu).eccn == "5E002" ==> Classify(attrs, eu).annex == "Category 5 Part 2" && Classify(attrs, eu).regime == "Wassenaar" && Classify(attrs, eu).description == "Encryption / cryptographic technology"
  ensures Classify(attrs, eu).eccn == "5A001" ==> Classify(attrs, eu).annex == "Category 5 Part 1" && Classify(attrs, eu).regime == "Wassenaar" && Classify(attrs, eu).description == "Telecommunications equipment"
  ensures (Classify(attrs, eu).annex == "Category 7" ==> (Classify(attrs, eu).eccn == "7A001" && Classify(attrs, eu).regime == "Wassenaar" && Classify(attrs, eu).description == "Inertial navigation systems")) && (Classify(attrs, eu).eccn == "7A001" ==> (Classify(attrs, eu).annex == "Category 7" && Classify(attrs, eu).regime == "Wassenaar" && Classify(attrs, eu).description == "Inertial navigation systems"))
  ensures Classify(attrs, eu).eccn == "9A012" ==> Classify(attrs, eu).annex == "Category 9" && Classify(attrs, eu).regime == "MTCR" && Classify(attrs, eu).description == "Missile / aerospace propulsion systems"
  ensures (Classify(attrs, eu).annex == "Category 4" ==> (Classify(attrs, eu).eccn == "4D004" && Classify(attrs, eu).regime == "Wassenaar" && Classify(attrs, eu).description == "Intrusion / surveillance software")) && (Classify(attrs, eu).eccn == "4D004" ==> (Classify(attrs, eu).annex == "Category 4" && Classify(attrs, eu).regime == "Wassenaar" && Classify(attrs, eu).description == "Intrusion / surveillance software"))
  ensures Classify(attrs, eu).eccn == "EAR99" ==> Classify(attrs, eu).annex == "Not listed" && Classify(attrs, eu).regime == "None" && Classify(attrs, eu).description == DefaultBasis
  ensures Classify(attrs, eu).baseLicence <==> (Classify(attrs, eu).eccn != "EAR99" && Classify(attrs, eu).eccn != "5A001")
{
  if KwListHit(NuclearKws, attrs, eu) then Entry0()
  else if KwListHit(BioKws, attrs, eu) then Entry1()
  else if KwListHit(PeptideKws, attrs, eu) then Entry2()
  else if KwListHit(AdditiveKws, attrs, eu) then Entry3()
  else if KwListHit(SemiKws, attrs, eu) then Entry4()
  else if KwListHit(SemiEquipKws, attrs, eu) then Entry5()
  else if KwListHit(QuantumKws, attrs, eu) then Entry6()
  else if KwListHit(EncryptionKws, attrs, eu) then Entry7()
  else if KwListHit(TelecomKws, attrs, eu) then Entry8()
  else if KwListHit(SensorsKws, attrs, eu) then Entry9()
  else if KwListHit(AerospaceKws, attrs, eu) then Entry10()
  else if KwListHit(SoftwareKws, attrs, eu) then Entry11()
  else EntryDefault()
}

// ---- scored contract method ----

// TwinCompute takes the four effective input fields and owns the full
// classification, licence, red-flag and fixed-field behaviour. Every ensures
// is a range, branch condition or relation between fields and inputs.
method TwinCompute(attrs: seq<string>, endUse: string, endUser: string, dest: string) returns (o: Output)
  ensures o.eccn == "EAR99" || o.eccn == "0A001" || o.eccn == "1C351" || o.eccn == "2B352" || o.eccn == "2B001" || o.eccn == "3A090" || o.eccn == "3B001" || o.eccn == "3A001.a.5" || o.eccn == "5E002" || o.eccn == "5A001" || o.eccn == "7A001" || o.eccn == "9A012" || o.eccn == "4D004"
  ensures KwListHit(NuclearKws, attrs, LowerStr(endUse)) ==> o.eccn == "0A001"
  ensures !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && KwListHit(BioKws, attrs, LowerStr(endUse)) ==> o.eccn == "1C351"
  ensures !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && KwListHit(PeptideKws, attrs, LowerStr(endUse)) ==> o.eccn == "2B352"
  ensures !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && KwListHit(AdditiveKws, attrs, LowerStr(endUse)) ==> o.eccn == "2B001"
  ensures !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && KwListHit(SemiKws, attrs, LowerStr(endUse)) ==> o.eccn == "3A090"
  ensures !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) ==> o.eccn == "3B001"
  ensures !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && KwListHit(QuantumKws, attrs, LowerStr(endUse)) ==> o.eccn == "3A001.a.5"
  ensures !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && !KwListHit(QuantumKws, attrs, LowerStr(endUse)) && KwListHit(EncryptionKws, attrs, LowerStr(endUse)) ==> o.eccn == "5E002"
  ensures !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && !KwListHit(QuantumKws, attrs, LowerStr(endUse)) && !KwListHit(EncryptionKws, attrs, LowerStr(endUse)) && KwListHit(TelecomKws, attrs, LowerStr(endUse)) ==> o.eccn == "5A001"
  ensures !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && !KwListHit(QuantumKws, attrs, LowerStr(endUse)) && !KwListHit(EncryptionKws, attrs, LowerStr(endUse)) && !KwListHit(TelecomKws, attrs, LowerStr(endUse)) && KwListHit(SensorsKws, attrs, LowerStr(endUse)) ==> o.eccn == "7A001"
  ensures !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && !KwListHit(QuantumKws, attrs, LowerStr(endUse)) && !KwListHit(EncryptionKws, attrs, LowerStr(endUse)) && !KwListHit(TelecomKws, attrs, LowerStr(endUse)) && !KwListHit(SensorsKws, attrs, LowerStr(endUse)) && KwListHit(AerospaceKws, attrs, LowerStr(endUse)) ==> o.eccn == "9A012"
  ensures !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && !KwListHit(QuantumKws, attrs, LowerStr(endUse)) && !KwListHit(EncryptionKws, attrs, LowerStr(endUse)) && !KwListHit(TelecomKws, attrs, LowerStr(endUse)) && !KwListHit(SensorsKws, attrs, LowerStr(endUse)) && !KwListHit(AerospaceKws, attrs, LowerStr(endUse)) && KwListHit(SoftwareKws, attrs, LowerStr(endUse)) ==> o.eccn == "4D004"
  ensures !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && !KwListHit(QuantumKws, attrs, LowerStr(endUse)) && !KwListHit(EncryptionKws, attrs, LowerStr(endUse)) && !KwListHit(TelecomKws, attrs, LowerStr(endUse)) && !KwListHit(SensorsKws, attrs, LowerStr(endUse)) && !KwListHit(AerospaceKws, attrs, LowerStr(endUse)) && !KwListHit(SoftwareKws, attrs, LowerStr(endUse)) ==> o.eccn == "EAR99"
  ensures (o.classification_basis == "Nuclear materials, facilities, and equipment" ==> (o.eccn == "0A001" && o.eu_annex_i_category == "Category 0" && o.controlling_regime == "NSG")) && (o.eccn == "0A001" ==> (o.eu_annex_i_category == "Category 0" && o.controlling_regime == "NSG" && o.classification_basis == "Nuclear materials, facilities, and equipment"))
  ensures (o.classification_basis == "Biological and chemical agents / precursors" ==> (o.eccn == "1C351" && o.eu_annex_i_category == "Category 1" && o.controlling_regime == "AG")) && (o.eccn == "1C351" ==> (o.eu_annex_i_category == "Category 1" && o.controlling_regime == "AG" && o.classification_basis == "Biological and chemical agents / precursors"))
  ensures (o.classification_basis == "Peptide / oligonucleotide synthesizers (2025 emerging-tech control)" ==> (o.eccn == "2B352" && o.eu_annex_i_category == "Category 2" && o.controlling_regime == "AG")) && (o.eccn == "2B352" ==> (o.eu_annex_i_category == "Category 2" && o.controlling_regime == "AG" && o.classification_basis == "Peptide / oligonucleotide synthesizers (2025 emerging-tech control)"))
  ensures (o.classification_basis == "Controlled additive manufacturing / 3D metal printing (2025 Wassenaar update)" ==> (o.eccn == "2B001" && o.eu_annex_i_category == "Category 2" && o.controlling_regime == "Wassenaar")) && (o.eccn == "2B001" ==> (o.eu_annex_i_category == "Category 2" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Controlled additive manufacturing / 3D metal printing (2025 Wassenaar update)"))
  ensures (o.classification_basis == "Advanced semiconductors / AI accelerators (2025 emerging-tech control)" ==> (o.eccn == "3A090" && o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar")) && (o.eccn == "3A090" ==> (o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Advanced semiconductors / AI accelerators (2025 emerging-tech control)"))
  ensures (o.classification_basis == "Semiconductor manufacturing equipment" ==> (o.eccn == "3B001" && o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar")) && (o.eccn == "3B001" ==> (o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Semiconductor manufacturing equipment"))
  ensures (o.classification_basis == "Quantum computing / sensing systems (2025 Wassenaar update)" ==> (o.eccn == "3A001.a.5" && o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar")) && (o.eccn == "3A001.a.5" ==> (o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Quantum computing / sensing systems (2025 Wassenaar update)"))
  ensures (o.eu_annex_i_category == "Category 5 Part 2" ==> (o.eccn == "5E002" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Encryption / cryptographic technology")) && (o.eccn == "5E002" ==> (o.eu_annex_i_category == "Category 5 Part 2" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Encryption / cryptographic technology"))
  ensures (o.eu_annex_i_category == "Category 5 Part 1" ==> (o.eccn == "5A001" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Telecommunications equipment")) && (o.eccn == "5A001" ==> (o.eu_annex_i_category == "Category 5 Part 1" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Telecommunications equipment"))
  ensures (o.eu_annex_i_category == "Category 7" ==> (o.eccn == "7A001" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Inertial navigation systems")) && (o.eccn == "7A001" ==> (o.eu_annex_i_category == "Category 7" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Inertial navigation systems"))
  ensures (o.classification_basis == "Missile / aerospace propulsion systems" ==> (o.eccn == "9A012" && o.eu_annex_i_category == "Category 9" && o.controlling_regime == "MTCR")) && (o.eccn == "9A012" ==> (o.eu_annex_i_category == "Category 9" && o.controlling_regime == "MTCR" && o.classification_basis == "Missile / aerospace propulsion systems"))
  ensures (o.classification_basis == "Intrusion / surveillance software" ==> (o.eccn == "4D004" && o.eu_annex_i_category == "Category 4" && o.controlling_regime == "Wassenaar")) && (o.eccn == "4D004" ==> (o.eu_annex_i_category == "Category 4" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Intrusion / surveillance software"))
  ensures (o.classification_basis == "No controlled item attributes matched — defaulting to EAR99" ==> (o.eccn == "EAR99" && o.eu_annex_i_category == "Not listed" && o.controlling_regime == "None")) && (o.eccn == "EAR99" ==> (o.eu_annex_i_category == "Not listed" && o.controlling_regime == "None" && o.classification_basis == "No controlled item attributes matched — defaulting to EAR99"))
  ensures o.licence_required <==> ((o.eccn != "EAR99" && o.eccn != "5A001") || HasRedFlagUse(endUse) || HasRedFlagUser(endUser) || HasHeightenedDest(dest))
  ensures o.red_flags == (if HasRedFlagUse(endUse) then [RedFlagUseMsg] else []) + (if HasRedFlagUser(endUser) then [RedFlagUserMsg] else []) + (if HasHeightenedDest(dest) then [RedFlagDestMsg] else [])
  ensures o.emerging_tech_note == EmergingTechNote
  ensures o.eu_dual_use_annex_update == "2025-11-15"
  ensures o.bis_affiliates_rule == "2025-09-29"
  ensures o.reference_version == "2026-06"
  ensures o.note == OutputNote
{
  var eu := LowerStr(endUse);
  var c := Classify(attrs, eu);
  var useFlag := HasRedFlagUse(endUse);
  var userFlag := HasRedFlagUser(endUser);
  var destFlag := HasHeightenedDest(dest);
  var redFlags := (if useFlag then [RedFlagUseMsg] else []) + (if userFlag then [RedFlagUserMsg] else []) + (if destFlag then [RedFlagDestMsg] else []);
  var lic := c.baseLicence || useFlag || userFlag || destFlag;
  o := Output(c.eccn, c.annex, c.regime, lic, redFlags, c.description, EmergingTechNote, EuAnnexUpdate, BisAffiliatesRule, ReferenceVersion, OutputNote);
}

// Single-call wrapper: no ensures of its own; TwinCompute carries the contract.
method TwinComputeFull(attrs: seq<string>, endUse: string, endUser: string, dest: string) returns (o: Output)
{
  o := TwinCompute(attrs, endUse, endUser, dest);
}

// ---- raw tagged input ----

datatype Slot = Missing | Text(s: string) | Other
datatype AttrList = NoList | List(items: seq<Slot>)

function textOf(v: Slot): string
{
  if v.Text? then v.s else ""
}

function endUserOf(v: Slot): string
{
  if v.Missing? then "commercial" else textOf(v)
}

function attrsOf(v: AttrList): seq<string>
{
  if v.NoList? then [] else seq(|v.items|, i requires 0 <= i < |v.items| => textOf(v.items[i]))
}

// The model covers a restricted character set.
predicate FoldsIntoAscii(s: string)
{
  exists i :: 0 <= i < |s| && (s[i] as int == 304 || s[i] as int == 8490)
}

predicate Outside(attrs: AttrList, endUse: Slot, endUser: Slot, dest: Slot)
{
  (exists k :: 0 <= k < |attrsOf(attrs)| && FoldsIntoAscii(attrsOf(attrs)[k])) ||
  FoldsIntoAscii(textOf(endUse)) || FoldsIntoAscii(textOf(endUser)) || FoldsIntoAscii(textOf(dest))
}

method TwinComputeRaw(attrs: AttrList, endUse: Slot, endUser: Slot, dest: Slot) returns (o: Output)
{
  o := TwinComputeFull(attrsOf(attrs), textOf(endUse), endUserOf(endUser), textOf(dest));
}

// ---- non-vacuous witness lemmas ----

// Table pinning: every kernel keyword, trigger list, constant and message.
lemma WitnessTables()
  ensures NuclearKws == ["nuclear", "uranium", "plutonium", "reactor", "enrichment"]
  ensures BioKws == ["pathogen", "biological agent", "toxin", "chemical precursor", "nerve agent", "sarin", "vx"]
  ensures PeptideKws == ["peptide synthesizer", "benchtop peptide", "oligonucleotide synthesizer"]
  ensures AdditiveKws == ["additive manufacturing", "3d printing metal", "powder bed fusion", "directed energy deposition"]
  ensures SemiKws == ["advanced semiconductor", "quantum chip", "ai accelerator", "hbm memory", "chip on wafer", "logic chip"]
  ensures SemiEquipKws == ["semiconductor equipment", "lithography", "etch", "deposition", "wafer fab"]
  ensures QuantumKws == ["quantum computer", "qubit", "quantum sensing", "quantum key distribution", "qkd"]
  ensures EncryptionKws == ["encryption", "cryptographic module", "vpn appliance", "hsm"]
  ensures TelecomKws == ["telecom", "satellite", "radio frequency", "radar", "sonar"]
  ensures SensorsKws == ["inertial navigation", "ins", "gyroscope", "accelerometer military", "gps jamming"]
  ensures AerospaceKws == ["missile", "rocket", "propulsion", "unmanned aerial vehicle", "uav", "drone propulsion"]
  ensures SoftwareKws == ["intrusion software", "exploit", "malware", "spyware", "surveillance software"]
  ensures RedFlagEndUses == ["weapons_of_mass_destruction", "military_end_use", "listed_entity", "nuclear_use", "rocket_propulsion"]
  ensures RedFlagEndUsers == ["military", "government_restricted", "entity_list"]
  ensures HeightenedCountries == ["ru", "by", "ir", "kp", "cu", "sy", "cn_military", "ve"]
  ensures RedFlagUseMsg == "End use flagged as controlled / WMD-related"
  ensures RedFlagUserMsg == "End user type is government-restricted or entity-listed"
  ensures RedFlagDestMsg == "Destination country under heightened EAR/EU scrutiny"
  ensures EuAnnexUpdate == "2025-11-15"
  ensures BisAffiliatesRule == "2025-09-29"
  ensures ReferenceVersion == "2026-06"
  ensures DefaultBasis == "No controlled item attributes matched — defaulting to EAR99"
  ensures EmergingTechNote == "EU Annex I updated 15 Nov 2025 for quantum/semiconductor/AM/peptide controls. BIS emerging-tech rules in force. Verify current ECCN against 15 CFR Part 774 and EU Reg. 2021/821 Annex I."
  ensures OutputNote == "SIMPLIFIED DECISION TREE — decision-support draft only. Classification may be incomplete. Consult export counsel and the current EAR (15 CFR Parts 730–774) and EU Reg. 2021/821 Annex I for binding classification."
{
}

// Lowercasing and substring search witnesses.
lemma WitnessLowerAndIncludes()
  ensures LowerChar('A') == 'a'
  ensures LowerChar('B') == 'b'
  ensures LowerChar('C') == 'c'
  ensures LowerChar('D') == 'd'
  ensures LowerChar('E') == 'e'
  ensures LowerChar('F') == 'f'
  ensures LowerChar('G') == 'g'
  ensures LowerChar('H') == 'h'
  ensures LowerChar('I') == 'i'
  ensures LowerChar('J') == 'j'
  ensures LowerChar('K') == 'k'
  ensures LowerChar('L') == 'l'
  ensures LowerChar('M') == 'm'
  ensures LowerChar('N') == 'n'
  ensures LowerChar('O') == 'o'
  ensures LowerChar('P') == 'p'
  ensures LowerChar('Q') == 'q'
  ensures LowerChar('R') == 'r'
  ensures LowerChar('S') == 's'
  ensures LowerChar('T') == 't'
  ensures LowerChar('U') == 'u'
  ensures LowerChar('V') == 'v'
  ensures LowerChar('W') == 'w'
  ensures LowerChar('X') == 'x'
  ensures LowerChar('Y') == 'y'
  ensures LowerChar('Z') == 'z'
  ensures LowerChar('a') == 'a'
  ensures LowerChar('0') == '0'
  ensures LowerChar('_') == '_'
  ensures LowerStr("NUCLEAR") == "nuclear"
  ensures LowerStr("3D") == "3d"
  ensures LowerStr("") == ""
  ensures Includes("nuclear reactor", "nuclear")
  ensures Includes("abc", "")
  ensures Includes("abc", "bc")
  ensures !Includes("telecom", "nuclear")
  ensures !Includes("nuclear", "nuclear reactor")
{
  assert "abc"[0..2] == "ab";
  assert "ab" != "bc";
  assert "abc"[0..2] != "bc";
  assert IncludesFrom("abc", "bc", 0) == IncludesFrom("abc", "bc", 1);
  assert "abc"[1..3] == "bc";
  assert IncludesFrom("abc", "bc", 1);
  assert "telecom" != "nuclear";
  assert "telecom"[0..7] == "telecom";
  assert "telecom"[0..7] != "nuclear";
  assert IncludesFrom("telecom", "nuclear", 0) == IncludesFrom("telecom", "nuclear", 1);
  assert 1 + |"nuclear"| > |"telecom"|;
  assert !IncludesFrom("telecom", "nuclear", 1);
}

// Stepwise reduction of the lowercasing recursion on one trigger needle.
lemma LowerNuclearUse()
  ensures LowerStr("nuclear_use") == "nuclear_use"
{
  assert "nuclear_use"[1..] == "uclear_use";
  assert LowerStr("nuclear_use") == [LowerChar('n')] + LowerStr("uclear_use");
  assert LowerChar('n') == 'n';
  assert "uclear_use"[1..] == "clear_use";
  assert LowerStr("uclear_use") == [LowerChar('u')] + LowerStr("clear_use");
  assert LowerChar('u') == 'u';
  assert "clear_use"[1..] == "lear_use";
  assert LowerStr("clear_use") == [LowerChar('c')] + LowerStr("lear_use");
  assert LowerChar('c') == 'c';
  assert "lear_use"[1..] == "ear_use";
  assert LowerStr("lear_use") == [LowerChar('l')] + LowerStr("ear_use");
  assert LowerChar('l') == 'l';
  assert "ear_use"[1..] == "ar_use";
  assert LowerStr("ear_use") == [LowerChar('e')] + LowerStr("ar_use");
  assert LowerChar('e') == 'e';
  assert "ar_use"[1..] == "r_use";
  assert LowerStr("ar_use") == [LowerChar('a')] + LowerStr("r_use");
  assert LowerChar('a') == 'a';
  assert "r_use"[1..] == "_use";
  assert LowerStr("r_use") == [LowerChar('r')] + LowerStr("_use");
  assert LowerChar('r') == 'r';
  assert "_use"[1..] == "use";
  assert LowerStr("_use") == [LowerChar('_')] + LowerStr("use");
  assert LowerChar('_') == '_';
  assert "use"[1..] == "se";
  assert LowerStr("use") == [LowerChar('u')] + LowerStr("se");
  assert "se"[1..] == "e";
  assert LowerStr("se") == [LowerChar('s')] + LowerStr("e");
  assert LowerChar('s') == 's';
  assert "e"[1..] == "";
  assert LowerStr("e") == [LowerChar('e')] + LowerStr("");
  assert LowerStr("") == "";
}

// Trigger predicate witnesses: true and false cases for each list.
lemma WitnessTriggerFlags()
  ensures HasRedFlagUse("nuclear_use")
  ensures !HasRedFlagUse("")
  ensures HasRedFlagUser("military")
  ensures !HasRedFlagUser("")
  ensures HasHeightenedDest("RU")
  ensures HasHeightenedDest("Peru")
  ensures !HasHeightenedDest("")
{
  LowerNuclearUse();
  assert RedFlagEndUses == ["weapons_of_mass_destruction", "military_end_use", "listed_entity", "nuclear_use", "rocket_propulsion"];
  assert !Includes("nuclear_use", "weapons_of_mass_destruction");
  assert !Includes("nuclear_use", "military_end_use");
  assert !Includes("nuclear_use", "listed_entity");
  assert Includes("nuclear_use", "nuclear_use");
  assert LowerHitFrom("nuclear_use", RedFlagEndUses, 0) == LowerHitFrom("nuclear_use", RedFlagEndUses, 1);
  assert LowerHitFrom("nuclear_use", RedFlagEndUses, 1) == LowerHitFrom("nuclear_use", RedFlagEndUses, 2);
  assert LowerHitFrom("nuclear_use", RedFlagEndUses, 2) == LowerHitFrom("nuclear_use", RedFlagEndUses, 3);
  assert LowerHitFrom("nuclear_use", RedFlagEndUses, 3);
  assert LowerStr("military") == "military";
  assert RedFlagEndUsers == ["military", "government_restricted", "entity_list"];
  assert Includes("military", "military");
  assert LowerHitFrom("military", RedFlagEndUsers, 0);
  assert LowerStr("RU") == "ru";
  assert HeightenedCountries == ["ru", "by", "ir", "kp", "cu", "sy", "cn_military", "ve"];
  assert Includes("ru", "ru");
  assert LowerHitFrom("ru", HeightenedCountries, 0);
  assert LowerStr("Peru") == "peru";
  assert "peru"[0..2] == "pe";
  assert "pe" != "ru";
  assert "peru"[0..2] != "ru";
  assert IncludesFrom("peru", "ru", 0) == IncludesFrom("peru", "ru", 1);
  assert "peru"[1..3] == "er";
  assert "er" != "ru";
  assert "peru"[1..3] != "ru";
  assert IncludesFrom("peru", "ru", 1) == IncludesFrom("peru", "ru", 2);
  assert "peru"[2..4] == "ru";
  assert IncludesFrom("peru", "ru", 2);
}

// Ordered-tree witnesses through the opaque Classify contract: a single hit
// gives its entry, an earlier hit wins over a later hit, and no hit is EAR99.
lemma WitnessClassificationBranches()
  ensures Classify([], "").eccn == "EAR99"
  ensures Classify([], "nuclear").eccn == "0A001"
  ensures Classify([], "nuclear_use").eccn == "0A001"
  ensures Classify([], "vx").eccn == "1C351"
  ensures Classify(["vx"], "").eccn == "1C351"
{
  assert KwListHit(NuclearKws, [], "nuclear");
  assert KwListHit(NuclearKws, [], "nuclear_use");
  assert KwListHit(BioKws, [], "vx");
  assert LowerStr("vx") == "vx";
  assert Includes("vx", "vx");
  assert AttrHit(["vx"], "vx");
  assert KwHit(["vx"], "", "vx");
  assert KwListHit(BioKws, ["vx"], "");
  assert !KwListHit(NuclearKws, ["vx"], "");
  assert !KwListHit(NuclearKws, [], "vx");
  assert !KwListHit(NuclearKws, [], "");
  assert !KwListHit(BioKws, [], "");
  assert !KwListHit(PeptideKws, [], "");
  assert !KwListHit(AdditiveKws, [], "");
  assert !KwListHit(SemiKws, [], "");
  assert !KwListHit(SemiEquipKws, [], "");
  assert !KwListHit(QuantumKws, [], "");
  assert !KwListHit(EncryptionKws, [], "");
  assert !KwListHit(TelecomKws, [], "");
  assert !KwListHit(SensorsKws, [], "");
  assert !KwListHit(AerospaceKws, [], "");
  assert !KwListHit(SoftwareKws, [], "");
}

// ---- assertion consumers ----

// Calls TwinCompute and asserts every contract property from the contract.
method AssertSpec(attrs: seq<string>, endUse: string, endUser: string, dest: string)
{
  var o := TwinCompute(attrs, endUse, endUser, dest);
  assert o.eccn == "EAR99" || o.eccn == "0A001" || o.eccn == "1C351" || o.eccn == "2B352" || o.eccn == "2B001" || o.eccn == "3A090" || o.eccn == "3B001" || o.eccn == "3A001.a.5" || o.eccn == "5E002" || o.eccn == "5A001" || o.eccn == "7A001" || o.eccn == "9A012" || o.eccn == "4D004";
  assert KwListHit(NuclearKws, attrs, LowerStr(endUse)) ==> o.eccn == "0A001";
  assert !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && KwListHit(BioKws, attrs, LowerStr(endUse)) ==> o.eccn == "1C351";
  assert !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && KwListHit(PeptideKws, attrs, LowerStr(endUse)) ==> o.eccn == "2B352";
  assert !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && KwListHit(AdditiveKws, attrs, LowerStr(endUse)) ==> o.eccn == "2B001";
  assert !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && KwListHit(SemiKws, attrs, LowerStr(endUse)) ==> o.eccn == "3A090";
  assert !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) ==> o.eccn == "3B001";
  assert !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && KwListHit(QuantumKws, attrs, LowerStr(endUse)) ==> o.eccn == "3A001.a.5";
  assert !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && !KwListHit(QuantumKws, attrs, LowerStr(endUse)) && KwListHit(EncryptionKws, attrs, LowerStr(endUse)) ==> o.eccn == "5E002";
  assert !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && !KwListHit(QuantumKws, attrs, LowerStr(endUse)) && !KwListHit(EncryptionKws, attrs, LowerStr(endUse)) && KwListHit(TelecomKws, attrs, LowerStr(endUse)) ==> o.eccn == "5A001";
  assert !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && !KwListHit(QuantumKws, attrs, LowerStr(endUse)) && !KwListHit(EncryptionKws, attrs, LowerStr(endUse)) && !KwListHit(TelecomKws, attrs, LowerStr(endUse)) && KwListHit(SensorsKws, attrs, LowerStr(endUse)) ==> o.eccn == "7A001";
  assert !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && !KwListHit(QuantumKws, attrs, LowerStr(endUse)) && !KwListHit(EncryptionKws, attrs, LowerStr(endUse)) && !KwListHit(TelecomKws, attrs, LowerStr(endUse)) && !KwListHit(SensorsKws, attrs, LowerStr(endUse)) && KwListHit(AerospaceKws, attrs, LowerStr(endUse)) ==> o.eccn == "9A012";
  assert !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && !KwListHit(QuantumKws, attrs, LowerStr(endUse)) && !KwListHit(EncryptionKws, attrs, LowerStr(endUse)) && !KwListHit(TelecomKws, attrs, LowerStr(endUse)) && !KwListHit(SensorsKws, attrs, LowerStr(endUse)) && !KwListHit(AerospaceKws, attrs, LowerStr(endUse)) && KwListHit(SoftwareKws, attrs, LowerStr(endUse)) ==> o.eccn == "4D004";
  assert !KwListHit(NuclearKws, attrs, LowerStr(endUse)) && !KwListHit(BioKws, attrs, LowerStr(endUse)) && !KwListHit(PeptideKws, attrs, LowerStr(endUse)) && !KwListHit(AdditiveKws, attrs, LowerStr(endUse)) && !KwListHit(SemiKws, attrs, LowerStr(endUse)) && !KwListHit(SemiEquipKws, attrs, LowerStr(endUse)) && !KwListHit(QuantumKws, attrs, LowerStr(endUse)) && !KwListHit(EncryptionKws, attrs, LowerStr(endUse)) && !KwListHit(TelecomKws, attrs, LowerStr(endUse)) && !KwListHit(SensorsKws, attrs, LowerStr(endUse)) && !KwListHit(AerospaceKws, attrs, LowerStr(endUse)) && !KwListHit(SoftwareKws, attrs, LowerStr(endUse)) ==> o.eccn == "EAR99";
  assert o.eccn == "0A001" ==> o.eu_annex_i_category == "Category 0" && o.controlling_regime == "NSG" && o.classification_basis == "Nuclear materials, facilities, and equipment";
  assert o.eccn == "1C351" ==> o.eu_annex_i_category == "Category 1" && o.controlling_regime == "AG" && o.classification_basis == "Biological and chemical agents / precursors";
  assert o.eccn == "2B352" ==> o.eu_annex_i_category == "Category 2" && o.controlling_regime == "AG" && o.classification_basis == "Peptide / oligonucleotide synthesizers (2025 emerging-tech control)";
  assert o.eccn == "2B001" ==> o.eu_annex_i_category == "Category 2" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Controlled additive manufacturing / 3D metal printing (2025 Wassenaar update)";
  assert o.eccn == "3A090" ==> o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Advanced semiconductors / AI accelerators (2025 emerging-tech control)";
  assert o.eccn == "3B001" ==> o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Semiconductor manufacturing equipment";
  assert o.eccn == "3A001.a.5" ==> o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Quantum computing / sensing systems (2025 Wassenaar update)";
  assert o.eccn == "5E002" ==> o.eu_annex_i_category == "Category 5 Part 2" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Encryption / cryptographic technology";
  assert o.eccn == "5A001" ==> o.eu_annex_i_category == "Category 5 Part 1" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Telecommunications equipment";
  assert o.eccn == "7A001" ==> o.eu_annex_i_category == "Category 7" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Inertial navigation systems";
  assert o.eccn == "9A012" ==> o.eu_annex_i_category == "Category 9" && o.controlling_regime == "MTCR" && o.classification_basis == "Missile / aerospace propulsion systems";
  assert o.eccn == "4D004" ==> o.eu_annex_i_category == "Category 4" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Intrusion / surveillance software";
  assert o.eccn == "EAR99" ==> o.eu_annex_i_category == "Not listed" && o.controlling_regime == "None" && o.classification_basis == "No controlled item attributes matched — defaulting to EAR99";
  assert (o.classification_basis == "Nuclear materials, facilities, and equipment" ==> (o.eccn == "0A001" && o.eu_annex_i_category == "Category 0" && o.controlling_regime == "NSG")) && (o.eccn == "0A001" ==> (o.eu_annex_i_category == "Category 0" && o.controlling_regime == "NSG" && o.classification_basis == "Nuclear materials, facilities, and equipment"));
  assert (o.classification_basis == "Biological and chemical agents / precursors" ==> (o.eccn == "1C351" && o.eu_annex_i_category == "Category 1" && o.controlling_regime == "AG")) && (o.eccn == "1C351" ==> (o.eu_annex_i_category == "Category 1" && o.controlling_regime == "AG" && o.classification_basis == "Biological and chemical agents / precursors"));
  assert (o.classification_basis == "Peptide / oligonucleotide synthesizers (2025 emerging-tech control)" ==> (o.eccn == "2B352" && o.eu_annex_i_category == "Category 2" && o.controlling_regime == "AG")) && (o.eccn == "2B352" ==> (o.eu_annex_i_category == "Category 2" && o.controlling_regime == "AG" && o.classification_basis == "Peptide / oligonucleotide synthesizers (2025 emerging-tech control)"));
  assert (o.classification_basis == "Controlled additive manufacturing / 3D metal printing (2025 Wassenaar update)" ==> (o.eccn == "2B001" && o.eu_annex_i_category == "Category 2" && o.controlling_regime == "Wassenaar")) && (o.eccn == "2B001" ==> (o.eu_annex_i_category == "Category 2" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Controlled additive manufacturing / 3D metal printing (2025 Wassenaar update)"));
  assert (o.classification_basis == "Advanced semiconductors / AI accelerators (2025 emerging-tech control)" ==> (o.eccn == "3A090" && o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar")) && (o.eccn == "3A090" ==> (o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Advanced semiconductors / AI accelerators (2025 emerging-tech control)"));
  assert (o.classification_basis == "Semiconductor manufacturing equipment" ==> (o.eccn == "3B001" && o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar")) && (o.eccn == "3B001" ==> (o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Semiconductor manufacturing equipment"));
  assert (o.classification_basis == "Quantum computing / sensing systems (2025 Wassenaar update)" ==> (o.eccn == "3A001.a.5" && o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar")) && (o.eccn == "3A001.a.5" ==> (o.eu_annex_i_category == "Category 3" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Quantum computing / sensing systems (2025 Wassenaar update)"));
  assert (o.eu_annex_i_category == "Category 5 Part 2" ==> (o.eccn == "5E002" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Encryption / cryptographic technology")) && (o.eccn == "5E002" ==> (o.eu_annex_i_category == "Category 5 Part 2" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Encryption / cryptographic technology"));
  assert (o.eu_annex_i_category == "Category 5 Part 1" ==> (o.eccn == "5A001" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Telecommunications equipment")) && (o.eccn == "5A001" ==> (o.eu_annex_i_category == "Category 5 Part 1" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Telecommunications equipment"));
  assert (o.eu_annex_i_category == "Category 7" ==> (o.eccn == "7A001" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Inertial navigation systems")) && (o.eccn == "7A001" ==> (o.eu_annex_i_category == "Category 7" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Inertial navigation systems"));
  assert (o.classification_basis == "Missile / aerospace propulsion systems" ==> (o.eccn == "9A012" && o.eu_annex_i_category == "Category 9" && o.controlling_regime == "MTCR")) && (o.eccn == "9A012" ==> (o.eu_annex_i_category == "Category 9" && o.controlling_regime == "MTCR" && o.classification_basis == "Missile / aerospace propulsion systems"));
  assert (o.classification_basis == "Intrusion / surveillance software" ==> (o.eccn == "4D004" && o.eu_annex_i_category == "Category 4" && o.controlling_regime == "Wassenaar")) && (o.eccn == "4D004" ==> (o.eu_annex_i_category == "Category 4" && o.controlling_regime == "Wassenaar" && o.classification_basis == "Intrusion / surveillance software"));
  assert (o.classification_basis == "No controlled item attributes matched — defaulting to EAR99" ==> (o.eccn == "EAR99" && o.eu_annex_i_category == "Not listed" && o.controlling_regime == "None")) && (o.eccn == "EAR99" ==> (o.eu_annex_i_category == "Not listed" && o.controlling_regime == "None" && o.classification_basis == "No controlled item attributes matched — defaulting to EAR99"));
  assert o.licence_required <==> ((o.eccn != "EAR99" && o.eccn != "5A001") || HasRedFlagUse(endUse) || HasRedFlagUser(endUser) || HasHeightenedDest(dest));
  assert o.red_flags == (if HasRedFlagUse(endUse) then [RedFlagUseMsg] else []) + (if HasRedFlagUser(endUser) then [RedFlagUserMsg] else []) + (if HasHeightenedDest(dest) then [RedFlagDestMsg] else []);
  assert o.emerging_tech_note == EmergingTechNote;
  assert o.eu_dual_use_annex_update == "2025-11-15";
  assert o.bis_affiliates_rule == "2025-09-29";
  assert o.reference_version == "2026-06";
  assert o.note == OutputNote;
}
