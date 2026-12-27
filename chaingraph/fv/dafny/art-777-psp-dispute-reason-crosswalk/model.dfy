// art-777-psp-dispute-reason-crosswalk -- Dafny model of compute() output_payload.
// Dispute reason-code crosswalk across PayPal, Stripe, Adyen (Visa codes) and Square.

datatype Val =
  VNum(r: real, txt: string) | VNaN(txt: string) | VInf(txt: string) | VNegInf(txt: string) |
  VMissing(txt: string) | VNull(txt: string) | VStr(s: string, txt: string) |
  VBool(b: bool, txt: string) | VArr(txt: string) | VObj(txt: string)

datatype OptStr = OSNone | OSSome(s: string)
datatype OptStrs = ESNone | ESSome(xs: seq<string>)
datatype CellValue = CVNone | CVStr(s: string) | CVArr(xs: seq<string>)
datatype Clause = Clause(id: string, quote: string, url: string)
datatype Cell = Cell(psp: string, cval: CellValue, matchGrade: string, basis: string, evCats: OptStrs, clauses: seq<Clause>)
datatype NetworkItem = NetworkItem(code: string, lbl: OptStr, basis: string, clauses: seq<Clause>)
datatype NetworkCodes = NetworkCodes(visa: seq<NetworkItem>, mastercard: seq<NetworkItem>)
datatype NetNote = NetNote(square: string, clauses: seq<Clause>, visa: OptStr)
datatype PerPspMatch = PerPspMatch(paypal: string, stripe: string, adyen: string, square: string)
datatype Crosswalk = Crosswalk(paypal: Cell, stripe: Cell, adyen: Cell, square: Cell)
datatype InputEcho = ReasonEcho(psp: string, reason: string) | NetworkEcho(network: string, code: string)
datatype NetworkInput = NetworkInput(network: string, code: string, lbl: OptStr, basis: string)
datatype OptNI = ONINone | ONISome(ni: NetworkInput)
datatype DomainErr = DomainErr(code: string)
datatype Inputs = Inputs(psp: Val, reason: Val, netRaw: Val, netNetwork: Val, netCode: Val)
datatype Result = Result(
  isRefused: bool,
  refused: OptStr,
  detail: OptStr,
  input: InputEcho,
  concept: OptStr,
  conceptLabel: OptStr,
  matchGrade: string,
  perPspMatch: PerPspMatch,
  crosswalk: Crosswalk,
  networkCodes: NetworkCodes,
  networkCodesNote: NetNote,
  citedClauses: seq<Clause>,
  domainErrors: seq<DomainErr>,
  refusalReason: OptStr,
  networkInput: OptNI
)

function StrVal(v: Val): string { if v.VStr? then v.s else "" }

function IsNetName(s: string): bool { s == "visa" || s == "mastercard" }

function IsPsp(s: string): bool { s == "paypal" || s == "stripe" || s == "adyen" || s == "square" }

function PspAt(i: int): string {
  if i == 0 then "paypal" else if i == 1 then "stripe" else if i == 2 then "adyen" else "square"
}

function IsJsWs(c: char): bool {
  var x := c as int;
  x == 32 || x == 9 || x == 10 || x == 13 || x == 11 || x == 12 || x == 160 || x == 5760 ||
    (x >= 8192 && x <= 8202) || x == 8232 || x == 8233 || x == 8239 || x == 8287 ||
    x == 12288 || x == 65279
}

function TrimL(s: string): string {
  if |s| > 0 && IsJsWs(s[0]) then TrimL(s[1..]) else s
}

function TrimR(s: string): string {
  if |s| > 0 && IsJsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s
}

function TrimJ(s: string): string { TrimR(TrimL(s)) }

function StartsWith(s: string, pre: string): bool { |s| >= |pre| && s[..|pre|] == pre }

function InStr(s: string, xs: seq<string>): bool
  decreases |xs|
{
  if |xs| == 0 then false
  else if xs[0] == s then true
  else InStr(s, xs[1..])
}

function JoinWith(xs: seq<string>, sep: string): string {
  if |xs| == 0 then "" else if |xs| == 1 then xs[0] else xs[0] + sep + JoinWith(xs[1..], sep)
}

function EmptyCell(): Cell { Cell("", CVNone, "none", "", ESNone, []) }

function NoneCell(psp: string, basis: string): Cell { Cell(psp, CVNone, "none", basis, ESNone, []) }

function ClauseByKey(key: string): Clause {
  if key == "pp_enum" then Clause("S5", "The reason for the item-level dispute.", "https://developer.paypal.com/api/customer-disputes/v1/schema.json")
  else if key == "pp_inr" then Clause("S3", "The buyer did not receive the merchandise or service.", "https://developer.paypal.com/disputes/reasons-evidence")
  else if key == "pp_snad" then Clause("S3", "The buyer reports that the merchandise or service was not as described.", "https://developer.paypal.com/disputes/reasons-evidence")
  else if key == "pp_unauth" then Clause("S3", "The buyer did not authorize purchase of the merchandise or service.", "https://developer.paypal.com/disputes/reasons-evidence")
  else if key == "pp_credit" then Clause("S3", "The refund or credit transaction was not processed for the buyer.", "https://developer.paypal.com/disputes/reasons-evidence")
  else if key == "pp_dup" then Clause("S3", "The transaction was a duplicate.", "https://developer.paypal.com/disputes/reasons-evidence")
  else if key == "pp_amt" then Clause("S3", "The buyer was charged an incorrect amount.", "https://developer.paypal.com/disputes/reasons-evidence")
  else if key == "pp_pom" then Clause("S3", "The buyer paid for the transaction through other means.", "https://developer.paypal.com/disputes/reasons-evidence")
  else if key == "pp_crb" then Clause("S3", "The buyer was incorrectly charged after canceling the subscription or recurring billing.", "https://developer.paypal.com/disputes/reasons-evidence")
  else if key == "st_reason" then Clause("S2", "Reason given by cardholder for dispute.", "https://docs.stripe.com/api/disputes/object")
  else if key == "st_netmap" then Clause("S5", "The following tables show the Stripe categories for each payment method's dispute reason codes.", "https://docs.stripe.com/disputes/categories")
  else if key == "st_105" then Clause("S5", "Visa disputes with reason code 10.5 are extremely rare and have no recourse to remedy the dispute.", "https://docs.stripe.com/disputes/categories")
  else if key == "st_debit" then Clause("S5", "Every dispute for Instant Bank Payments uses the same dispute reason, debit_not_authorized, with the underlying ACH return code shown as the network reason code.", "https://docs.stripe.com/disputes/categories")
  else if key == "ad_defense" then Clause("A1", "Required: You must and can only supply a single document of this defense document type.", "https://docs.adyen.com/risk-management/disputes-api")
  else if key == "ad_codes" then Clause("A2", "Defense reason codes", "https://docs.adyen.com/risk-management/disputes-api/disputes-api-reference")
  else if key == "sq_amt" then Clause("Q4", "The cardholder claims that they were charged the wrong amount for the purchase.", "https://github.com/square/connect-api-specification")
  else if key == "sq_cancel" then Clause("Q4", "The cardholder claims that they attempted to return the goods or cancel the service.", "https://github.com/square/connect-api-specification")
  else if key == "sq_dup" then Clause("Q4", "The cardholder claims that they were charged twice for the same purchase.", "https://github.com/square/connect-api-specification")
  else if key == "sq_nok" then Clause("Q4", "The cardholder claims that they did not make this purchase nor authorized the charge.", "https://github.com/square/connect-api-specification")
  else if key == "sq_nad" then Clause("Q4", "the quality of the deliverable did not align with the expectations", "https://github.com/square/connect-api-specification")
  else if key == "sq_inr" then Clause("Q4", "The cardholder claims the product or service was not received by the cardholder within the stated time frame.", "https://github.com/square/connect-api-specification")
  else if key == "sq_pom" then Clause("Q4", "The cardholder claims that they previously paid for this purchase.", "https://github.com/square/connect-api-specification")
  else if key == "sq_credit" then Clause("Q4", "The cardholder claims that the purchase was canceled or returned, but they have not yet received the credit.", "https://github.com/square/connect-api-specification")
  else if key == "sq_emv" then Clause("Q4", "A chip-enabled card was not processed through a compliant chip-card reader (for example, it was swiped instead of dipped into a chip-card reader).", "https://github.com/square/connect-api-specification")
  else if key == "sq_ev_note" then Clause("Q2", "These suggestions are based on card network rules to help the seller make their best case when challenging a dispute.", "https://developer.squareup.com/docs/disputes-api/process-disputes")
  else if key == "sq_no_netmap" then Clause("Q4", "The ID of the dispute in the card brand system, generated by the card brand.", "https://github.com/square/connect-api-specification")
  else Clause("", "", "")
}

function CptKeys(): seq<string> {
  ["merchandise_or_service_not_received", "merchandise_or_service_not_as_described", "unauthorized_or_fraud", "unrecognized_transaction", "credit_not_processed", "duplicate_charge", "incorrect_amount", "paid_by_other_means", "canceled_recurring_billing", "emv_liability_shift"]
}

function CptLabel(key: string): string {
  if key == "merchandise_or_service_not_received" then "Buyer did not receive the merchandise or service"
  else if key == "merchandise_or_service_not_as_described" then "Merchandise or service not as described / defective"
  else if key == "unauthorized_or_fraud" then "Buyer did not authorize the purchase / card fraud"
  else if key == "unrecognized_transaction" then "Cardholder does not recognize the transaction"
  else if key == "credit_not_processed" then "Refund or credit not processed"
  else if key == "duplicate_charge" then "Duplicate charge"
  else if key == "incorrect_amount" then "Buyer charged an incorrect amount"
  else if key == "paid_by_other_means" then "Buyer paid by other means"
  else if key == "canceled_recurring_billing" then "Charged after canceling subscription or recurring billing"
  else if key == "emv_liability_shift" then "EMV liability shift (non-compliant chip-card read)"
  else ""
}

function CptCell(key: string, psp: string): Cell {
  if key == "merchandise_or_service_not_received" then
    (if psp == "paypal" then Cell("paypal", CVStr("MERCHANDISE_OR_SERVICE_NOT_RECEIVED"), "exact", "PayPal dispute_reason enum value (S5) with S3 naming the buyer condition verbatim.", ESSome(["PROOF_OF_FULFILLMENT (S3)", "PROOF_OF_REFUND (S3)", "notes/documents (S3)"]), [ClauseByKey("pp_inr"), ClauseByKey("pp_enum")])
     else if psp == "stripe" then Cell("stripe", CVStr("product_not_received"), "exact", "Stripe reason enum value (S2); S5 category \"Product not received\" carries Visa 13.1 and 13.9.", ESSome(["S5 category: Product not received"]), [ClauseByKey("st_reason"), ClauseByKey("st_netmap")])
     else if psp == "adyen" then Cell("adyen", CVArr(["13.1"]), "exact", "Adyen reason codes are scheme codes; A4's Visa consumer-disputes table lists 13.1 Merchandise/Services Not Received.", ESSome(["defense reason codes via retrieveApplicableDefenseReasons (A1)", "defense document types via supplyDefenseDocument (A1)"]), [ClauseByKey("ad_defense"), ClauseByKey("ad_codes")])
     else if psp == "square" then Cell("square", CVStr("NOT_RECEIVED"), "exact", "Square DisputeReason value (Q4); Q4 sentence names the not-received condition verbatim.", ESSome(["AUTHORIZATION_DOCUMENTATION (Q2)", "ONLINE_OR_APP_ACCESS_LOG (Q2)", "RELATED_TRANSACTION_DOCUMENTATION (Q2)"]), [ClauseByKey("sq_inr"), ClauseByKey("sq_ev_note")])
     else EmptyCell())
  else if key == "merchandise_or_service_not_as_described" then
    (if psp == "paypal" then Cell("paypal", CVStr("MERCHANDISE_OR_SERVICE_NOT_AS_DESCRIBED"), "exact", "PayPal dispute_reason enum value (S5) with S3 naming the buyer condition verbatim.", ESSome(["OTHER (S3)", "PROOF_OF_REFUND (S3)"]), [ClauseByKey("pp_snad"), ClauseByKey("pp_enum")])
     else if psp == "stripe" then Cell("stripe", CVStr("product_unacceptable"), "exact", "Stripe reason enum value (S2); S5 category \"Product unacceptable\" carries Visa 13.3, 13.4, 13.5.", ESSome(["S5 category: Product unacceptable"]), [ClauseByKey("st_reason"), ClauseByKey("st_netmap")])
     else if psp == "adyen" then Cell("adyen", CVArr(["13.3", "13.4", "13.5"]), "exact", "A4's Visa consumer-disputes table lists 13.3 Not as Described or Defective Merchandise/Services, 13.4 Counterfeit Merchandise, 13.5 Misrepresentation.", ESSome(["defense reason codes via retrieveApplicableDefenseReasons (A1)", "defense document types via supplyDefenseDocument (A1)"]), [ClauseByKey("ad_defense"), ClauseByKey("ad_codes")])
     else if psp == "square" then Cell("square", CVStr("NOT_AS_DESCRIBED"), "partial", "Square DisputeReason value (Q4) whose field description covers quality-vs-description expectations; the snapshot records its sentence exceeds 25 words and cites it as a field description, and Q4's own challenge sentence is possession/as-described proof — narrower than counterfeit (13.4) or misrepresentation (13.5), so the pairing is partial.", ESSome(["CANCELLATION_OR_REFUND_DOCUMENTATION (Q2)", "SERVICE_RECEIVED_DOCUMENTATION (Q2)", "PROOF_OF_DELIVERY_DOCUMENTATION (Q2)", "TRACKING_NUMBER (Q2)"]), [ClauseByKey("sq_nad"), ClauseByKey("sq_ev_note")])
     else EmptyCell())
  else if key == "unauthorized_or_fraud" then
    (if psp == "paypal" then Cell("paypal", CVStr("UNAUTHORISED"), "exact", "PayPal dispute_reason enum value (S5, British spelling verbatim) with S3 naming the buyer condition verbatim.", ESSome(["PROOF_OF_FULFILLMENT (S3)", "PROOF_OF_REFUND (S3)", "OTHER (S3)"]), [ClauseByKey("pp_unauth"), ClauseByKey("pp_enum")])
     else if psp == "stripe" then Cell("stripe", CVStr("fraudulent"), "partial", "Stripe reason enum value (S2), but S5's own Visa row makes \"Fraudulent\" broader than a buyer unauthorized claim: it spans 33, 10.1, 10.2, 10.3, 10.4 and 10.5 (card-present, card-absent and monitoring-program fraud).", ESSome(["S5 category: Fraudulent"]), [ClauseByKey("st_reason"), ClauseByKey("st_netmap")])
     else if psp == "adyen" then Cell("adyen", CVArr(["10.4"]), "partial", "A4's Visa fraud section spans 10.1-10.5; 10.4 Other Fraud - Card Absent Environment is the card-absent unauthorized member, so the pairing is partial against a PayPal/Square-style buyer unauthorized claim.", ESSome(["defense reason codes via retrieveApplicableDefenseReasons (A1)", "defense document types via supplyDefenseDocument (A1)"]), [ClauseByKey("ad_defense"), ClauseByKey("ad_codes")])
     else if psp == "square" then Cell("square", CVStr("NO_KNOWLEDGE"), "exact", "Square DisputeReason value (Q4); Q4 sentence names not-made / not-authorized verbatim.", ESSome(["AUTHORIZATION_DOCUMENTATION (Q2)", "ONLINE_OR_APP_ACCESS_LOG (Q2)", "RELATED_TRANSACTION_DOCUMENTATION (Q2)"]), [ClauseByKey("sq_nok"), ClauseByKey("sq_ev_note")])
     else EmptyCell())
  else if key == "unrecognized_transaction" then
    (if psp == "paypal" then NoneCell("paypal", "No PayPal dispute_reason enum value (S5, 10 values) names a cardholder-does-not-recognize condition; S3 lists no such buyer condition. none, never inferred.")
     else if psp == "stripe" then Cell("stripe", CVStr("unrecognized"), "exact", "Stripe reason enum value (S2); S5's Mastercard row maps Unrecognized from 6321 Cardholder does not recognize transaction, and S5's Visa table states \"Unrecognized | None\" — an explicit published absence for Visa.", ESSome(["S5 category: Unrecognized"]), [ClauseByKey("st_reason"), ClauseByKey("st_netmap")])
     else if psp == "adyen" then NoneCell("adyen", "The Adyen snapshot reproduces only A4's Visa table as data; no Adyen-published clause maps a cardholder-does-not-recognize condition. none, never inferred.")
     else if psp == "square" then NoneCell("square", "No Square DisputeReason value (Q4, 9 values) names a cardholder-does-not-recognize condition. none, never inferred.")
     else EmptyCell())
  else if key == "credit_not_processed" then
    (if psp == "paypal" then Cell("paypal", CVStr("CREDIT_NOT_PROCESSED"), "exact", "PayPal dispute_reason enum value (S5) with S3 naming the buyer condition verbatim.", ESSome(["PROOF_OF_REFUND (S3)", "OTHER (S3)"]), [ClauseByKey("pp_credit"), ClauseByKey("pp_enum")])
     else if psp == "stripe" then Cell("stripe", CVStr("credit_not_processed"), "exact", "Stripe reason enum value (S2); S5's Visa row carries \"13.6 Credit not processed; 13.7 Canceled Merchandise/Services\".", ESSome(["S5 category: Credit not processed"]), [ClauseByKey("st_reason"), ClauseByKey("st_netmap")])
     else if psp == "adyen" then Cell("adyen", CVArr(["13.6", "13.7"]), "exact", "A4's Visa consumer-disputes table lists 13.6 Credit not Processed and 13.7 Canceled Merchandise/Services.", ESSome(["defense reason codes via retrieveApplicableDefenseReasons (A1)", "defense document types via supplyDefenseDocument (A1)"]), [ClauseByKey("ad_defense"), ClauseByKey("ad_codes")])
     else if psp == "square" then Cell("square", CVStr("CUSTOMER_REQUESTS_CREDIT"), "exact", "Square DisputeReason value (Q4); Q4 sentence names canceled-or-returned without the credit verbatim.", ESSome(["CANCELLATION_OR_REFUND_DOCUMENTATION (Q2)", "SERVICE_RECEIVED_DOCUMENTATION (Q2)", "PROOF_OF_DELIVERY_DOCUMENTATION (Q2)", "TRACKING_NUMBER (Q2)"]), [ClauseByKey("sq_credit"), ClauseByKey("sq_ev_note")])
     else EmptyCell())
  else if key == "duplicate_charge" then
    (if psp == "paypal" then Cell("paypal", CVStr("DUPLICATE_TRANSACTION"), "exact", "PayPal dispute_reason enum value (S5) with S3 naming the buyer condition verbatim.", ESSome(["PROOF_OF_REFUND (S3)", "OTHER (S3)"]), [ClauseByKey("pp_dup"), ClauseByKey("pp_enum")])
     else if psp == "stripe" then Cell("stripe", CVStr("duplicate"), "exact", "Stripe reason enum value (S2); S5's Visa row carries 12.6.1 Duplicate processing, and S5's Mastercard row maps Duplicate from 4834 Transaction Amount Differs (Stripe's own published grouping, kept verbatim).", ESSome(["S5 category: Duplicate"]), [ClauseByKey("st_reason"), ClauseByKey("st_netmap")])
     else if psp == "adyen" then Cell("adyen", CVArr(["12.6.1"]), "exact", "A4's Visa processing-errors table lists 12.6.1 Duplicate Processing.", ESSome(["defense reason codes via retrieveApplicableDefenseReasons (A1)", "defense document types via supplyDefenseDocument (A1)"]), [ClauseByKey("ad_defense"), ClauseByKey("ad_codes")])
     else if psp == "square" then Cell("square", CVStr("DUPLICATE"), "exact", "Square DisputeReason value (Q4); Q4 sentence names charged-twice verbatim.", ESSome(["DUPLICATE_CHARGE_DOCUMENTATION (Q2)", "RELATED_TRANSACTION_DOCUMENTATION (Q2)"]), [ClauseByKey("sq_dup"), ClauseByKey("sq_ev_note")])
     else EmptyCell())
  else if key == "incorrect_amount" then
    (if psp == "paypal" then Cell("paypal", CVStr("INCORRECT_AMOUNT"), "exact", "PayPal dispute_reason enum value (S5) with S3 naming the buyer condition verbatim.", ESSome(["PROOF_OF_REFUND (S3)", "OTHER (S3)"]), [ClauseByKey("pp_amt"), ClauseByKey("pp_enum")])
     else if psp == "stripe" then Cell("stripe", CVStr("general"), "partial", "Stripe's 15-value reason enum (S2) has no amount value; S5's Mastercard row maps General from 6305 Cardholder does not agree with amount billed and S5's Visa General row aggregates 12.5 Incorrect Amount among others — the condition lands in the aggregate \"General\" category, so partial.", ESSome(["S5 category: General"]), [ClauseByKey("st_reason"), ClauseByKey("st_netmap")])
     else if psp == "adyen" then Cell("adyen", CVArr(["12.5"]), "exact", "A4's Visa processing-errors table lists 12.5 Incorrect Amount.", ESSome(["defense reason codes via retrieveApplicableDefenseReasons (A1)", "defense document types via supplyDefenseDocument (A1)"]), [ClauseByKey("ad_defense"), ClauseByKey("ad_codes")])
     else if psp == "square" then Cell("square", CVStr("AMOUNT_DIFFERS"), "exact", "Square DisputeReason value (Q4); Q4 sentence names wrong-amount verbatim.", ESSome(["AUTHORIZATION_DOCUMENTATION (Q2)"]), [ClauseByKey("sq_amt"), ClauseByKey("sq_ev_note")])
     else EmptyCell())
  else if key == "paid_by_other_means" then
    (if psp == "paypal" then Cell("paypal", CVStr("PAYMENT_BY_OTHER_MEANS"), "exact", "PayPal dispute_reason enum value (S5) with S3 naming the buyer condition verbatim.", ESSome(["PROOF_OF_REFUND (S3)", "OTHER (S3)"]), [ClauseByKey("pp_pom"), ClauseByKey("pp_enum")])
     else if psp == "stripe" then Cell("stripe", CVStr("duplicate"), "partial", "Stripe's reason enum (S2) has no paid-by-other-means value; S5's Visa row places \"12.6.2 Paid by other means\" inside the Duplicate category — the condition surfaces only via the network code, so partial.", ESSome(["S5 category: Duplicate"]), [ClauseByKey("st_reason"), ClauseByKey("st_netmap")])
     else if psp == "adyen" then Cell("adyen", CVArr(["12.6.2"]), "exact", "A4's Visa processing-errors table lists 12.6.2 Paid by Other Means.", ESSome(["defense reason codes via retrieveApplicableDefenseReasons (A1)", "defense document types via supplyDefenseDocument (A1)"]), [ClauseByKey("ad_defense"), ClauseByKey("ad_codes")])
     else if psp == "square" then Cell("square", CVStr("PAID_BY_OTHER_MEANS"), "exact", "Square DisputeReason value (Q4); Q4 sentence names previously-paid verbatim.", ESSome(["CANCELLATION_OR_REFUND_DOCUMENTATION (Q2)", "SERVICE_RECEIVED_DOCUMENTATION (Q2)", "PROOF_OF_DELIVERY_DOCUMENTATION (Q2)", "TRACKING_NUMBER (Q2)"]), [ClauseByKey("sq_pom"), ClauseByKey("sq_ev_note")])
     else EmptyCell())
  else if key == "canceled_recurring_billing" then
    (if psp == "paypal" then Cell("paypal", CVStr("CANCELED_RECURRING_BILLING"), "exact", "PayPal dispute_reason enum value (S5) with S3 naming the buyer condition verbatim.", ESSome(["PROOF_OF_REFUND (S3)", "OTHER (S3)"]), [ClauseByKey("pp_crb"), ClauseByKey("pp_enum")])
     else if psp == "stripe" then Cell("stripe", CVStr("subscription_canceled"), "exact", "Stripe reason enum value (S2); S5's Visa row carries \"13.2 Canceled Recurring\". S5's Mastercard row maps Subscription canceled from 4841 Digital Goods Purchase of USD 25 or Less (Stripe's own published grouping, kept verbatim).", ESSome(["S5 category: Subscription canceled"]), [ClauseByKey("st_reason"), ClauseByKey("st_netmap")])
     else if psp == "adyen" then Cell("adyen", CVArr(["13.2"]), "exact", "A4's Visa consumer-disputes table lists 13.2 Canceled Recurring.", ESSome(["defense reason codes via retrieveApplicableDefenseReasons (A1)", "defense document types via supplyDefenseDocument (A1)"]), [ClauseByKey("ad_defense"), ClauseByKey("ad_codes")])
     else if psp == "square" then Cell("square", CVStr("CANCELLED"), "partial", "Square DisputeReason value (Q4) whose sentence spans returns AND cancellations (\"attempted to return the goods or cancel the service\") — broader than charged-after-cancellation, so partial.", ESSome(["CANCELLATION_OR_REFUND_DOCUMENTATION (Q2)", "SERVICE_RECEIVED_DOCUMENTATION (Q2)", "PROOF_OF_DELIVERY_DOCUMENTATION (Q2)", "TRACKING_NUMBER (Q2)"]), [ClauseByKey("sq_cancel"), ClauseByKey("sq_ev_note")])
     else EmptyCell())
  else if key == "emv_liability_shift" then
    (if psp == "paypal" then NoneCell("paypal", "No PayPal dispute_reason enum value (S5) names an EMV or chip-liability condition; S3 lists no such buyer condition. none, never inferred.")
     else if psp == "stripe" then Cell("stripe", CVStr("fraudulent"), "partial", "S5's Visa row places \"10.1 EMV Liability Shift Counterfeit Fraud\" and \"10.2 EMV Liability Shift Non-Counterfeit Fraud\" inside the Fraudulent category — an aggregate, not a dedicated reason, so partial.", ESSome(["S5 category: Fraudulent"]), [ClauseByKey("st_netmap")])
     else if psp == "adyen" then Cell("adyen", CVArr(["10.1", "10.2"]), "exact", "A4's Visa fraud section lists 10.1 EMV Liability Shift Counterfeit Fraud and 10.2 EMV Liability Shift Non-Counterfeit Fraud.", ESSome(["defense reason codes via retrieveApplicableDefenseReasons (A1)", "defense document types via supplyDefenseDocument (A1)"]), [ClauseByKey("ad_defense"), ClauseByKey("ad_codes")])
     else if psp == "square" then Cell("square", CVStr("EMV_LIABILITY_SHIFT"), "exact", "Square DisputeReason value (Q4); Q4 names the non-compliant chip-reader condition and states the dispute cannot be challenged (\"You cannot challenge this dispute because the payment did not comply with EMV security requirements.\" (Q4)).", ESSome(["No challengeable evidence path: Q4 states this dispute cannot be challenged."]), [ClauseByKey("sq_emv")])
     else EmptyCell())
  else EmptyCell()
}

function CptNet(key: string, net: string): seq<NetworkItem> {
  if key == "merchandise_or_service_not_received" then
    (if net == "visa" then [NetworkItem("13.1", OSSome("13.1 Merchandise/Services Not Received"), "S5 Visa row \"Product not received\"; A4 Visa table.", [ClauseByKey("st_netmap")])]
     else if net == "mastercard" then [NetworkItem("4855", OSSome("4855 Transaction Did Not Complete"), "S5: Product not received from 4855 Transaction Did Not Complete.", [ClauseByKey("st_netmap")])]
     else [])
  else if key == "merchandise_or_service_not_as_described" then
    (if net == "visa" then [NetworkItem("13.3", OSSome("13.3 Not as Described or Defective Merchandise/Services"), "S5 Visa row \"Product unacceptable\"; A4 Visa table.", [ClauseByKey("st_netmap")])]
     else if net == "mastercard" then [NetworkItem("4853", OSSome("4853 General Defective/Not as Described"), "S5: Product unacceptable from 4853 General Defective/Not as Described.", [ClauseByKey("st_netmap")])]
     else [])
  else if key == "unauthorized_or_fraud" then
    (if net == "visa" then [NetworkItem("10.4", OSSome("10.4 Other Fraud - Card Absent Environment"), "S5 Visa row \"Fraudulent\"; A4 Visa fraud section.", [ClauseByKey("st_netmap")])]
     else if net == "mastercard" then [NetworkItem("6341", OSSome("6341 Fraud investigation"), "S5: Fraudulent from 6341 Fraud investigation.", [ClauseByKey("st_netmap")])]
     else [])
  else if key == "unrecognized_transaction" then
    (if net == "visa" then []
     else if net == "mastercard" then [NetworkItem("6321", OSSome("6321 Cardholder does not recognize transaction"), "S5: Unrecognized from 6321 Cardholder does not recognize transaction.", [ClauseByKey("st_netmap")])]
     else [])
  else if key == "credit_not_processed" then
    (if net == "visa" then [NetworkItem("13.6", OSSome("13.6 Credit not processed"), "S5 Visa row \"Credit not processed\"; A4 Visa table.", [ClauseByKey("st_netmap")]), NetworkItem("13.7", OSSome("13.7 Canceled Merchandise/Services"), "S5 Visa row \"Credit not processed\" carries 13.7 Canceled Merchandise/Services; A4 Visa table.", [ClauseByKey("st_netmap")])]
     else if net == "mastercard" then [NetworkItem("4860", OSSome("4860 Credit Not Processed"), "S5: Credit not processed from 4860 Credit Not Processed.", [ClauseByKey("st_netmap")])]
     else [])
  else if key == "duplicate_charge" then
    (if net == "visa" then [NetworkItem("12.6.1", OSSome("12.6.1 Duplicate processing"), "S5 Visa row \"Duplicate\"; A4 Visa table.", [ClauseByKey("st_netmap")])]
     else if net == "mastercard" then [NetworkItem("4834", OSSome("4834 Transaction Amount Differs"), "S5: Duplicate from 4834 Transaction Amount Differs.", [ClauseByKey("st_netmap")])]
     else [])
  else if key == "incorrect_amount" then
    (if net == "visa" then [NetworkItem("12.5", OSSome("12.5 Incorrect Amount"), "A4 Visa table (12.5 Incorrect Amount); S5's Visa General row aggregates 12.5.", [ClauseByKey("st_netmap")])]
     else if net == "mastercard" then [NetworkItem("6305", OSSome("6305 Cardholder does not agree with amount billed"), "S5: General from 6305 Cardholder does not agree with amount billed.", [ClauseByKey("st_netmap")])]
     else [])
  else if key == "paid_by_other_means" then
    (if net == "visa" then [NetworkItem("12.6.2", OSSome("12.6.2 Paid by other means"), "S5 Visa row \"Duplicate\" carries 12.6.2 Paid by other means; A4 Visa table.", [ClauseByKey("st_netmap")])]
     else if net == "mastercard" then []
     else [])
  else if key == "canceled_recurring_billing" then
    (if net == "visa" then [NetworkItem("13.2", OSSome("13.2 Canceled Recurring"), "S5 Visa row \"Subscription canceled\"; A4 Visa table.", [ClauseByKey("st_netmap")])]
     else if net == "mastercard" then [NetworkItem("4841", OSSome("4841 Digital Goods Purchase of USD 25 or Less"), "S5: Subscription canceled from 4841 Digital Goods Purchase of USD 25 or Less.", [ClauseByKey("st_netmap")])]
     else [])
  else if key == "emv_liability_shift" then
    (if net == "visa" then [NetworkItem("10.1", OSSome("10.1 EMV Liability Shift Counterfeit Fraud"), "S5 Visa row \"Fraudulent\"; A4 Visa fraud section.", [ClauseByKey("st_netmap")]), NetworkItem("10.2", OSSome("10.2 EMV Liability Shift Non-Counterfeit Fraud"), "S5 Visa row \"Fraudulent\"; A4 Visa fraud section.", [ClauseByKey("st_netmap")])]
     else if net == "mastercard" then []
     else [])
  else []
}

function NetVisaNote(key: string): OptStr {
  if key == "unrecognized_transaction" then OSSome("S5 Visa table states \"Unrecognized | None\" — no Visa code maps to the category.") else OSNone
}

function NetLabel(net: string, code: string): OptStr {
  if net == "visa" then
    if code == "10.1" then OSSome("10.1 EMV Liability Shift Counterfeit Fraud")
    else if code == "10.2" then OSSome("10.2 EMV Liability Shift Non-Counterfeit Fraud")
    else if code == "10.4" then OSSome("10.4 Other Fraud - Card Absent Environment")
    else if code == "12.5" then OSSome("12.5 Incorrect Amount")
    else if code == "12.6.1" then OSSome("12.6.1 Duplicate processing")
    else if code == "12.6.2" then OSSome("12.6.2 Paid by other means")
    else if code == "13.1" then OSSome("13.1 Merchandise/Services Not Received")
    else if code == "13.2" then OSSome("13.2 Canceled Recurring")
    else if code == "13.3" then OSSome("13.3 Not as Described or Defective Merchandise/Services")
    else if code == "13.6" then OSSome("13.6 Credit not processed")
    else if code == "13.7" then OSSome("13.7 Canceled Merchandise/Services")
    else OSNone
  else if net == "mastercard" then
    if code == "4834" then OSSome("4834 Transaction Amount Differs")
    else if code == "4841" then OSSome("4841 Digital Goods Purchase of USD 25 or Less")
    else if code == "4853" then OSSome("4853 General Defective/Not as Described")
    else if code == "4855" then OSSome("4855 Transaction Did Not Complete")
    else if code == "4860" then OSSome("4860 Credit Not Processed")
    else if code == "6305" then OSSome("6305 Cardholder does not agree with amount billed")
    else if code == "6321" then OSSome("6321 Cardholder does not recognize transaction")
    else if code == "6341" then OSSome("6341 Fraud investigation")
    else OSNone
  else OSNone
}

function CodeListNet(net: string): seq<string> {
  if net == "visa" then ["10.1", "10.2", "10.4", "12.5", "12.6.1", "12.6.2", "13.1", "13.2", "13.3", "13.6", "13.7"]
  else if net == "mastercard" then ["4834", "4841", "4853", "4855", "4860", "6305", "6321", "6341"]
  else []
}

function ConceptForNet(net: string, code: string): string {
  if net == "visa" then
    if code == "13.1" then "merchandise_or_service_not_received"
    else if code == "13.3" then "merchandise_or_service_not_as_described"
    else if code == "10.4" then "unauthorized_or_fraud"
    else if code == "13.6" then "credit_not_processed"
    else if code == "13.7" then "credit_not_processed"
    else if code == "12.6.1" then "duplicate_charge"
    else if code == "12.5" then "incorrect_amount"
    else if code == "12.6.2" then "paid_by_other_means"
    else if code == "13.2" then "canceled_recurring_billing"
    else if code == "10.1" then "emv_liability_shift"
    else if code == "10.2" then "emv_liability_shift"
    else ""
  else if net == "mastercard" then
    if code == "4855" then "merchandise_or_service_not_received"
    else if code == "4853" then "merchandise_or_service_not_as_described"
    else if code == "6341" then "unauthorized_or_fraud"
    else if code == "6321" then "unrecognized_transaction"
    else if code == "4860" then "credit_not_processed"
    else if code == "4834" then "duplicate_charge"
    else if code == "6305" then "incorrect_amount"
    else if code == "4841" then "canceled_recurring_billing"
    else ""
  else ""
}

function LookupKey(psp: string, reason: string): string {
  if psp == "paypal" then
    if reason == "MERCHANDISE_OR_SERVICE_NOT_RECEIVED" then "merchandise_or_service_not_received"
    else if reason == "MERCHANDISE_OR_SERVICE_NOT_AS_DESCRIBED" then "merchandise_or_service_not_as_described"
    else if reason == "UNAUTHORISED" then "unauthorized_or_fraud"
    else if reason == "CREDIT_NOT_PROCESSED" then "credit_not_processed"
    else if reason == "DUPLICATE_TRANSACTION" then "duplicate_charge"
    else if reason == "INCORRECT_AMOUNT" then "incorrect_amount"
    else if reason == "PAYMENT_BY_OTHER_MEANS" then "paid_by_other_means"
    else if reason == "CANCELED_RECURRING_BILLING" then "canceled_recurring_billing"
    else if reason == "PROBLEM_WITH_REMITTANCE" then ""
    else if reason == "OTHER" then ""
    else ""
  else if psp == "stripe" then
    if reason == "product_not_received" then "merchandise_or_service_not_received"
    else if reason == "product_unacceptable" then "merchandise_or_service_not_as_described"
    else if reason == "fraudulent" then "unauthorized_or_fraud"
    else if reason == "unrecognized" then "unrecognized_transaction"
    else if reason == "credit_not_processed" then "credit_not_processed"
    else if reason == "duplicate" then "duplicate_charge"
    else if reason == "general" then "incorrect_amount"
    else if reason == "subscription_canceled" then "canceled_recurring_billing"
    else if reason == "noncompliant" then ""
    else if reason == "debit_not_authorized" then ""
    else if reason == "bank_cannot_process" then ""
    else if reason == "check_returned" then ""
    else if reason == "customer_initiated" then ""
    else if reason == "incorrect_account_details" then ""
    else if reason == "insufficient_funds" then ""
    else ""
  else if psp == "adyen" then
    if reason == "13.1" then "merchandise_or_service_not_received"
    else if reason == "13.3" then "merchandise_or_service_not_as_described"
    else if reason == "13.4" then "merchandise_or_service_not_as_described"
    else if reason == "13.5" then "merchandise_or_service_not_as_described"
    else if reason == "10.4" then "unauthorized_or_fraud"
    else if reason == "13.6" then "credit_not_processed"
    else if reason == "13.7" then "credit_not_processed"
    else if reason == "12.6.1" then "duplicate_charge"
    else if reason == "12.5" then "incorrect_amount"
    else if reason == "12.6.2" then "paid_by_other_means"
    else if reason == "13.2" then "canceled_recurring_billing"
    else if reason == "10.1" then "emv_liability_shift"
    else if reason == "10.2" then "emv_liability_shift"
    else if reason == "10.3" then ""
    else if reason == "10.5" then ""
    else if reason == "11.1" then ""
    else if reason == "11.2" then ""
    else if reason == "11.3" then ""
    else if reason == "12.1" then ""
    else if reason == "12.2" then ""
    else if reason == "12.3" then ""
    else if reason == "12.4" then ""
    else if reason == "12.7" then ""
    else ""
  else if psp == "square" then
    if reason == "NOT_RECEIVED" then "merchandise_or_service_not_received"
    else if reason == "NOT_AS_DESCRIBED" then "merchandise_or_service_not_as_described"
    else if reason == "NO_KNOWLEDGE" then "unauthorized_or_fraud"
    else if reason == "CUSTOMER_REQUESTS_CREDIT" then "credit_not_processed"
    else if reason == "DUPLICATE" then "duplicate_charge"
    else if reason == "AMOUNT_DIFFERS" then "incorrect_amount"
    else if reason == "PAID_BY_OTHER_MEANS" then "paid_by_other_means"
    else if reason == "CANCELLED" then "canceled_recurring_billing"
    else if reason == "EMV_LIABILITY_SHIFT" then "emv_liability_shift"
    else ""
  else ""
}

function VocabList(psp: string): seq<string> {
  if psp == "paypal" then ["MERCHANDISE_OR_SERVICE_NOT_RECEIVED", "MERCHANDISE_OR_SERVICE_NOT_AS_DESCRIBED", "UNAUTHORISED", "CREDIT_NOT_PROCESSED", "DUPLICATE_TRANSACTION", "INCORRECT_AMOUNT", "PAYMENT_BY_OTHER_MEANS", "CANCELED_RECURRING_BILLING", "PROBLEM_WITH_REMITTANCE", "OTHER"]
  else if psp == "stripe" then ["bank_cannot_process", "check_returned", "credit_not_processed", "customer_initiated", "debit_not_authorized", "duplicate", "fraudulent", "general", "incorrect_account_details", "insufficient_funds", "noncompliant", "product_not_received", "product_unacceptable", "subscription_canceled", "unrecognized"]
  else if psp == "adyen" then ["10.1", "10.2", "10.3", "10.4", "10.5", "11.1", "11.2", "11.3", "12.1", "12.2", "12.3", "12.4", "12.5", "12.6.1", "12.6.2", "12.7", "13.1", "13.2", "13.3", "13.4", "13.5", "13.6", "13.7"]
  else if psp == "square" then ["AMOUNT_DIFFERS", "CANCELLED", "CUSTOMER_REQUESTS_CREDIT", "DUPLICATE", "EMV_LIABILITY_SHIFT", "NO_KNOWLEDGE", "NOT_AS_DESCRIBED", "NOT_RECEIVED", "PAID_BY_OTHER_MEANS"]
  else []
}

function SingletonBasis(psp: string, value: string): string {
  if psp == "paypal" then
    if value == "PROBLEM_WITH_REMITTANCE" then "PayPal dispute_reason enum value (S5); S3 states no buyer condition for it (\"NOT STATED on S3\")."
    else if value == "OTHER" then "PayPal dispute_reason enum value (S5); S3 gives no buyer-condition sentence."
    else ""
  else if psp == "stripe" then
    if value == "general" then "Stripe reason enum value (S2); S5's Visa General row aggregates 28, 30, 34, 11.1-11.3, 12.1-12.5, 12.7, 13.8 — a residual aggregate, not a single crosswalkable condition."
    else if value == "noncompliant" then "Stripe reason enum value (S2); S5's Visa row maps Noncompliant from C028, C030, C031, C034, C035, C036, C038, C045, C048, C050, C071, C081, C0135."
    else if value == "debit_not_authorized" then "Stripe reason enum value (S2); S5 states it is the single reason for Instant Bank Payments disputes, with the ACH return code as the network reason code."
    else if value == "bank_cannot_process" then "Stripe reason enum value (S2)."
    else if value == "check_returned" then "Stripe reason enum value (S2)."
    else if value == "customer_initiated" then "Stripe reason enum value (S2)."
    else if value == "incorrect_account_details" then "Stripe reason enum value (S2)."
    else if value == "insufficient_funds" then "Stripe reason enum value (S2)."
    else ""
  else ""
}

function SingletonEv(psp: string, value: string): OptStrs {
  if psp == "paypal" then
    if value == "PROBLEM_WITH_REMITTANCE" then ESSome(["Not stated by PayPal (S3: absent from the reasons-evidence page)"])
    else if value == "OTHER" then ESSome(["PROOF_OF_REFUND (S3)", "OTHER (S3)"])
    else ESNone
  else if psp == "stripe" then
    if value == "general" then ESSome(["S5 category: General"])
    else if value == "noncompliant" then ESSome(["S5 category: Noncompliant"])
    else if value == "debit_not_authorized" then ESSome(["S5: Instant Bank Payments disputes"])
    else if value == "bank_cannot_process" then ESNone
    else if value == "check_returned" then ESNone
    else if value == "customer_initiated" then ESNone
    else if value == "incorrect_account_details" then ESNone
    else if value == "insufficient_funds" then ESNone
    else ESNone
  else ESNone
}

function SingletonClauses(psp: string, value: string): seq<Clause> {
  if psp == "paypal" then
    if value == "PROBLEM_WITH_REMITTANCE" then [ClauseByKey("pp_enum")]
    else if value == "OTHER" then [ClauseByKey("pp_enum")]
    else []
  else if psp == "stripe" then
    if value == "general" then [ClauseByKey("st_reason"), ClauseByKey("st_netmap")]
    else if value == "noncompliant" then [ClauseByKey("st_reason"), ClauseByKey("st_netmap")]
    else if value == "debit_not_authorized" then [ClauseByKey("st_reason"), ClauseByKey("st_debit")]
    else if value == "bank_cannot_process" then [ClauseByKey("st_reason")]
    else if value == "check_returned" then [ClauseByKey("st_reason")]
    else if value == "customer_initiated" then [ClauseByKey("st_reason")]
    else if value == "incorrect_account_details" then [ClauseByKey("st_reason")]
    else if value == "insufficient_funds" then [ClauseByKey("st_reason")]
    else []
  else []
}

function AdyenS5Cat(value: string): string {
  if value == "10.3" then "fraudulent"
  else if value == "10.5" then "fraudulent"
  else if value == "11.1" then "general"
  else if value == "11.2" then "general"
  else if value == "11.3" then "general"
  else if value == "12.1" then "general"
  else if value == "12.2" then "general"
  else if value == "12.3" then "general"
  else if value == "12.4" then "general"
  else if value == "12.7" then "general"
  else ""
}

function AdyenSingleNote(value: string): string {
  if value == "10.5" then "Visa disputes with reason code 10.5 are extremely rare and have no recourse to remedy the dispute." else ""
}

function FraudRows(): seq<string> {
  ["33 Fraud analysis request", "10.1 EMV Liability Shift Counterfeit Fraud", "10.2 EMV Liability Shift Non-Counterfeit Fraud", "10.3 Other Fraud - Card Present Environment", "10.4 Other Fraud - Card Absent Environment", "10.5 Visa Fraud Monitoring Program"]
}

function GeneralRows(): seq<string> {
  ["28", "30", "34", "11.1", "11.2", "11.3", "12.1", "12.2", "12.3", "12.4", "12.5", "12.7", "13.8"]
}

function FindRow(rows: seq<string>, value: string): string {
  if |rows| == 0 then ""
  else if StartsWith(rows[0], value + " ") then rows[0]
  else FindRow(rows[1..], value)
}

function AdyenS5Row(value: string, cat: string): string {
  var rows := if cat == "fraudulent" then FraudRows() else GeneralRows();
  var f := FindRow(rows, value);
  if |f| > 0 then f else JoinWith(rows, "; ")
}

function SQNoNetmapBasis(): string { "Q1-Q5 publish no mapping from Square reasons to card-network reason codes; the Dispute object carries brand_dispute_id (\"The ID of the dispute in the card brand system, generated by the card brand.\" (Q4)) and card_brand but no network reason-code field." }
function AdyenA4Url(): string { "https://docs.adyen.com/risk-management/understanding-disputes/dispute-reason-codes" }
function StripeS5Url(): string { "https://docs.stripe.com/disputes/categories" }

function HasReasonField(inp: Inputs): bool {
  inp.reason.VStr? && |TrimJ(inp.reason.s)| > 0
}

function HasNetTrue(inp: Inputs): bool {
  inp.netRaw.VObj? || inp.netRaw.VArr?
}

function HasNetBoolFalse(inp: Inputs): bool {
  inp.netRaw.VBool? ||
    (inp.netRaw.VNum? && inp.netRaw.r != 0.0) ||
    (inp.netRaw.VStr? && |inp.netRaw.s| > 0) ||
    inp.netRaw.VInf? || inp.netRaw.VNegInf?
}

function IsShapeBoth(inp: Inputs): bool { HasReasonField(inp) && HasNetTrue(inp) }

function IsShapeNeither(inp: Inputs): bool { !HasReasonField(inp) && HasNetBoolFalse(inp) }

function IsShapeError(inp: Inputs): bool { IsShapeBoth(inp) || IsShapeNeither(inp) }

function KnownNetCode(net: string, codeVal: Val): bool {
  codeVal.VStr? && (InStr(StrVal(codeVal), CodeListNet(net)) || ProtoName(StrVal(codeVal)))
}

function ProtoName(code: string): bool {
  code == "constructor" || code == "__defineGetter__" || code == "__defineSetter__" ||
    code == "hasOwnProperty" || code == "__lookupGetter__" || code == "__lookupSetter__" ||
    code == "isPrototypeOf" || code == "propertyIsEnumerable" || code == "toString" ||
    code == "valueOf" || code == "__proto__" || code == "toLocaleString"
}

function ValidPsp(inp: Inputs): bool { inp.psp.VStr? && IsPsp(inp.psp.s) }

function ValidReason(inp: Inputs): bool {
  inp.reason.VStr? && InStr(TrimJ(inp.reason.s), VocabList(StrVal(inp.psp)))
}

function NetNameOk(v: Val): bool { v.VStr? && IsNetName(v.s) }

function NetRefused(inp: Inputs): bool {
  !NetNameOk(inp.netNetwork) ||
    !KnownNetCode(StrVal(inp.netNetwork), inp.netCode) ||
    ConceptForNet(StrVal(inp.netNetwork), StrVal(inp.netCode)) == ""
}

function ReasonRefused(inp: Inputs): bool { !ValidPsp(inp) || !ValidReason(inp) }

function IsRefused(inp: Inputs): bool {
  if IsShapeError(inp) then true
  else if HasNetTrue(inp) then NetRefused(inp)
  else ReasonRefused(inp)
}

function RefusedCode(inp: Inputs): string {
  if IsShapeError(inp) then "REFUSED_INPUT_SHAPE"
  else if HasNetTrue(inp) then
    (if !NetNameOk(inp.netNetwork) then "REFUSED_UNKNOWN_NETWORK"
     else if !KnownNetCode(StrVal(inp.netNetwork), inp.netCode) then "REFUSED_UNKNOWN_NETWORK_CODE"
     else "REFUSED_NETWORK_CODE_NO_CONCEPT")
  else if !ValidPsp(inp) then "REFUSED_UNKNOWN_PSP"
  else "REFUSED_UNKNOWN_REASON"
}

function RefusedDetail(inp: Inputs): string {
  if IsShapeError(inp) then
    "Provide exactly one of: {psp, reason} or {network_code: {network, code}}. Received " +
      (if IsShapeBoth(inp) then "both" else "neither") + "."
  else if HasNetTrue(inp) then
    (if !NetNameOk(inp.netNetwork) then
       "network_code.network must be visa or mastercard; received " + inp.netNetwork.txt +
         ". Only Visa (S5/A4) and Mastercard (S5) network maps are snapshot-supported."
     else if !KnownNetCode(StrVal(inp.netNetwork), inp.netCode) then
       "network_code.code must be one of the snapshot-published " + StrVal(inp.netNetwork) +
         " codes: " + JoinWith(CodeListNet(StrVal(inp.netNetwork)), ", ") +
         "; received " + inp.netCode.txt
     else
       "Code " + StrVal(inp.netCode) +
         " is published in a network map (S5/A4) but no crosswalk concept is supported for it; refusing to infer one.")
  else if !ValidPsp(inp) then
    "psp must be one of paypal, stripe, adyen, square; received " + inp.psp.txt
  else
    "For psp=" + StrVal(inp.psp) +
      ", reason must be one of the snapshot-published values: " +
      JoinWith(VocabList(StrVal(inp.psp)), ", ") + "; received " + inp.reason.txt +
      ". (PayPal spellings are schema v1.12 verbatim, including UNAUTHORISED.)"
}

function InputEchoRule(inp: Inputs): InputEcho {
  if HasNetTrue(inp) then
    NetworkEcho(StrVal(inp.netNetwork), StrVal(inp.netCode))
  else
    ReasonEcho(StrVal(inp.psp), TrimJ(StrVal(inp.reason)))
}

function ConceptRule(inp: Inputs): OptStr {
  if HasNetTrue(inp) then
    var k := ConceptForNet(StrVal(inp.netNetwork), StrVal(inp.netCode));
    if |k| > 0 then OSSome(k) else OSNone
  else
    var k := LookupKey(StrVal(inp.psp), TrimJ(StrVal(inp.reason)));
    if |k| > 0 then OSSome(k) else OSNone
}

function ConceptKeyOf(inp: Inputs): string {
  var c := ConceptRule(inp);
  if c.OSSome? then c.s else ""
}

function ConceptLabelRule(inp: Inputs): OptStr {
  var k := ConceptKeyOf(inp);
  if |k| > 0 then OSSome(CptLabel(k)) else OSNone
}

function AdyenOwnCell(value: string): Cell {
  Cell("adyen", CVStr(value), "exact",
    "Adyen Visa scheme code from A4's Visa table (reproduced as data in the Adyen snapshot).",
    ESSome(["defense reason codes via retrieveApplicableDefenseReasons (A1)",
            "defense document types via supplyDefenseDocument (A1)"]),
    [ClauseByKey("ad_defense"), ClauseByKey("ad_codes")])
}

function SingleOwnCell(psp: string, value: string): Cell {
  Cell(psp, CVStr(value), "exact", SingletonBasis(psp, value), SingletonEv(psp, value), SingletonClauses(psp, value))
}

function AdyenStripeCell(value: string): Cell {
  var cat := AdyenS5Cat(value);
  Cell("stripe", CVStr(cat), "partial",
    "S5's Visa row places " + value + " inside the " + cat + " category: " + AdyenS5Row(value, cat) + ".",
    ESSome(["S5 category: " + cat]), [ClauseByKey("st_netmap")])
}

function SingletonCell(inp: Inputs, psp: string): Cell {
  var src := StrVal(inp.psp);
  var value := TrimJ(StrVal(inp.reason));
  if psp == src then
    (if src == "adyen" then AdyenOwnCell(value) else SingleOwnCell(src, value))
  else if src == "adyen" && psp == "stripe" && |AdyenS5Cat(value)| > 0 then
    AdyenStripeCell(value)
  else
    NoneCell(psp, "No clause in the four snapshots supports an equivalent at this PSP for " + src + " " + value + ". none, never inferred.")
}

function CellRule(inp: Inputs, idx: int): Cell {
  var psp := PspAt(idx);
  var k := ConceptKeyOf(inp);
  if |k| > 0 then CptCell(k, psp) else SingletonCell(inp, psp)
}

function PerPspRule(inp: Inputs): PerPspMatch {
  PerPspMatch(CellRule(inp, 0).matchGrade, CellRule(inp, 1).matchGrade,
    CellRule(inp, 2).matchGrade, CellRule(inp, 3).matchGrade)
}

function HasExactOrPartial(p: PerPspMatch): bool {
  p.paypal == "exact" || p.paypal == "partial" || p.stripe == "exact" || p.stripe == "partial" ||
    p.adyen == "exact" || p.adyen == "partial" || p.square == "exact" || p.square == "partial"
}

function MatchRule(inp: Inputs): string {
  if |ConceptKeyOf(inp)| == 0 then "none"
  else if HasExactOrPartial(PerPspRule(inp)) then "exact_or_partial"
  else "none"
}

function NetworkCodesRule(inp: Inputs): NetworkCodes {
  var k := ConceptKeyOf(inp);
  if |k| > 0 then NetworkCodes(CptNet(k, "visa"), CptNet(k, "mastercard"))
  else NetworkCodes([], [])
}

function NetNoteRule(inp: Inputs): NetNote {
  var k := ConceptKeyOf(inp);
  NetNote(SQNoNetmapBasis(), [ClauseByKey("sq_no_netmap")], if |k| > 0 then NetVisaNote(k) else OSNone)
}

function HasClauseKey(seen: seq<Clause>, cl: Clause): bool {
  exists i :: 0 <= i < |seen| && seen[i].id == cl.id && seen[i].quote == cl.quote
}

function AddClauses(seen: seq<Clause>, cs: seq<Clause>): seq<Clause>
  decreases |cs|
{
  if |cs| == 0 then seen
  else
    var cl := cs[0];
    AddClauses(if HasClauseKey(seen, cl) then seen else seen + [cl], cs[1..])
}

function CollectCellList(cs: seq<Cell>, acc: seq<Clause>): seq<Clause>
  decreases |cs|
{
  if |cs| == 0 then acc
  else CollectCellList(cs[1..], AddClauses(acc, cs[0].clauses))
}

function AppendCellClauses(acc: seq<Clause>, cs: seq<Cell>): seq<Clause>
  decreases |cs|
{
  if |cs| == 0 then acc
  else AppendCellClauses(acc + cs[0].clauses, cs[1..])
}

function SingletonCited(inp: Inputs): seq<Clause> {
  var src := StrVal(inp.psp);
  var value := TrimJ(StrVal(inp.reason));
  var base := if src == "adyen" then
      var a0 := [Clause("A4", "(A4 Visa table, reproduced as data: " + value + ")", AdyenA4Url())];
      var a1 := if |AdyenS5Cat(value)| > 0 then a0 + [ClauseByKey("st_netmap")] else a0;
      if |AdyenSingleNote(value)| > 0 then a1 + [Clause("S5", AdyenSingleNote(value), StripeS5Url())] else a1
    else [];
  AppendCellClauses(base, [CellRule(inp, 0), CellRule(inp, 1), CellRule(inp, 2), CellRule(inp, 3)])
}

function CitedRule(inp: Inputs): seq<Clause> {
  var k := ConceptKeyOf(inp);
  if |k| > 0 then
    CollectCellList([CellRule(inp, 0), CellRule(inp, 1), CellRule(inp, 2), CellRule(inp, 3)], [])
  else SingletonCited(inp)
}

function NetworkInputRule(inp: Inputs): OptNI {
  if IsRefused(inp) || !HasNetTrue(inp) then ONINone
  else
    var net := StrVal(inp.netNetwork);
    var code := StrVal(inp.netCode);
    if |ConceptForNet(net, code)| == 0 then ONINone
    else ONISome(NetworkInput(net, code, NetLabel(net, code),
      "S5 network code map (Visa/Mastercard tables) and/or A4 Visa table, as cited per concept."))
}

method TwinCompute(inp: Inputs) returns (o: Result)
  ensures o.isRefused == IsRefused(inp)
  ensures o.refused == (if IsRefused(inp) then OSSome(RefusedCode(inp)) else OSNone)
  ensures o.detail == (if IsRefused(inp) then OSSome(RefusedDetail(inp)) else OSNone)
  ensures !IsRefused(inp) ==> o.input == InputEchoRule(inp)
  ensures !IsRefused(inp) ==> o.concept == ConceptRule(inp)
  ensures !IsRefused(inp) ==> o.conceptLabel == ConceptLabelRule(inp)
  ensures !IsRefused(inp) ==> o.matchGrade == MatchRule(inp)
  ensures !IsRefused(inp) ==> o.perPspMatch == PerPspRule(inp)
  ensures !IsRefused(inp) ==> o.crosswalk.paypal == CellRule(inp, 0)
  ensures !IsRefused(inp) ==> o.crosswalk.stripe == CellRule(inp, 1)
  ensures !IsRefused(inp) ==> o.crosswalk.adyen == CellRule(inp, 2)
  ensures !IsRefused(inp) ==> o.crosswalk.square == CellRule(inp, 3)
  ensures !IsRefused(inp) ==> o.networkCodes == NetworkCodesRule(inp)
  ensures !IsRefused(inp) ==> o.networkCodesNote == NetNoteRule(inp)
  ensures !IsRefused(inp) ==> o.citedClauses == CitedRule(inp)
  ensures o.domainErrors == (if IsRefused(inp) then [DomainErr(RefusedCode(inp))] else [])
  ensures o.refusalReason == (if IsRefused(inp) then OSSome(RefusedCode(inp)) else OSNone)
  ensures o.networkInput == NetworkInputRule(inp)
{
  if IsRefused(inp) {
    var code := RefusedCode(inp);
    o := Result(true, OSSome(code), OSSome(RefusedDetail(inp)), ReasonEcho("", ""), OSNone, OSNone, "",
      PerPspMatch("", "", "", ""), Crosswalk(EmptyCell(), EmptyCell(), EmptyCell(), EmptyCell()),
      NetworkCodes([], []), NetNote("", [], OSNone), [], [DomainErr(code)], OSSome(code), NetworkInputRule(inp));
  } else {
    o := Result(false, OSNone, OSNone, InputEchoRule(inp), ConceptRule(inp), ConceptLabelRule(inp),
      MatchRule(inp), PerPspRule(inp),
      Crosswalk(CellRule(inp, 0), CellRule(inp, 1), CellRule(inp, 2), CellRule(inp, 3)),
      NetworkCodesRule(inp), NetNoteRule(inp), CitedRule(inp), [], OSNone, NetworkInputRule(inp));
  }
}

method TwinComputeFull(inp: Inputs) returns (o: Result) {
  o := TwinCompute(inp);
}

method AssertSpec(inp: Inputs) {
  hide *;
  var o := TwinCompute(inp);
  assert o.isRefused == IsRefused(inp);
  assert o.refused == (if IsRefused(inp) then OSSome(RefusedCode(inp)) else OSNone);
  assert o.detail == (if IsRefused(inp) then OSSome(RefusedDetail(inp)) else OSNone);
  assert !IsRefused(inp) ==> o.input == InputEchoRule(inp);
  assert !IsRefused(inp) ==> o.concept == ConceptRule(inp);
  assert !IsRefused(inp) ==> o.conceptLabel == ConceptLabelRule(inp);
  assert !IsRefused(inp) ==> o.matchGrade == MatchRule(inp);
  assert !IsRefused(inp) ==> o.perPspMatch == PerPspRule(inp);
  assert !IsRefused(inp) ==> o.crosswalk.paypal == CellRule(inp, 0);
  assert !IsRefused(inp) ==> o.crosswalk.stripe == CellRule(inp, 1);
  assert !IsRefused(inp) ==> o.crosswalk.adyen == CellRule(inp, 2);
  assert !IsRefused(inp) ==> o.crosswalk.square == CellRule(inp, 3);
  assert !IsRefused(inp) ==> o.networkCodes == NetworkCodesRule(inp);
  assert !IsRefused(inp) ==> o.networkCodesNote == NetNoteRule(inp);
  assert !IsRefused(inp) ==> o.citedClauses == CitedRule(inp);
  assert o.domainErrors == (if IsRefused(inp) then [DomainErr(RefusedCode(inp))] else []);
  assert o.refusalReason == (if IsRefused(inp) then OSSome(RefusedCode(inp)) else OSNone);
  assert o.networkInput == NetworkInputRule(inp);
}

function ExRefusedPsp(): Inputs {
  Inputs(VStr("wise", "\"wise\""), VStr("UNAUTHORISED", "\"UNAUTHORISED\""),
    VMissing("null"), VMissing("null"), VMissing("null"))
}

function ExNet131(): Inputs {
  Inputs(VMissing("null"), VMissing("null"),
    VObj("{\"network\":\"visa\",\"code\":\"13.1\"}"),
    VStr("visa", "\"visa\""), VStr("13.1", "\"13.1\""))
}

function ExSingletonPaypal(): Inputs {
  Inputs(VStr("paypal", "\"paypal\""),
    VStr("PROBLEM_WITH_REMITTANCE", "\"PROBLEM_WITH_REMITTANCE\""),
    VMissing("null"), VMissing("null"), VMissing("null"))
}

lemma ExampleRefusedUnknownPsp()
  ensures IsRefused(ExRefusedPsp())
  ensures RefusedCode(ExRefusedPsp()) == "REFUSED_UNKNOWN_PSP"
  ensures RefusedDetail(ExRefusedPsp()) == "psp must be one of paypal, stripe, adyen, square; received \"wise\""
  ensures NetworkInputRule(ExRefusedPsp()) == ONINone
{
  var inp := ExRefusedPsp();
  assert !ValidPsp(inp);
  assert ReasonRefused(inp);
  assert IsRefused(inp);
}

lemma ExampleNetworkVisa131()
  ensures !IsRefused(ExNet131())
  ensures ConceptRule(ExNet131()) == OSSome("merchandise_or_service_not_received")
  ensures MatchRule(ExNet131()) == "exact_or_partial"
  ensures PerPspRule(ExNet131()) == PerPspMatch("exact", "exact", "exact", "exact")
  ensures NetworkInputRule(ExNet131()) == ONISome(NetworkInput("visa", "13.1", OSSome("13.1 Merchandise/Services Not Received"), "S5 network code map (Visa/Mastercard tables) and/or A4 Visa table, as cited per concept."))
{
  var inp := ExNet131();
  assert HasNetTrue(inp);
  assert KnownNetCode("visa", inp.netCode);
  assert ConceptForNet("visa", "13.1") == "merchandise_or_service_not_received";
  assert NetLabel("visa", "13.1") == OSSome("13.1 Merchandise/Services Not Received");
  assert !IsRefused(inp);
}

lemma ExampleSingletonPaypal()
  ensures !IsRefused(ExSingletonPaypal())
  ensures ConceptRule(ExSingletonPaypal()) == OSNone
  ensures MatchRule(ExSingletonPaypal()) == "none"
  ensures PerPspRule(ExSingletonPaypal()) == PerPspMatch("exact", "none", "none", "none")
  ensures NetworkInputRule(ExSingletonPaypal()) == ONINone
{
  var inp := ExSingletonPaypal();
  assert HasReasonField(inp);
  assert !HasNetTrue(inp);
  assert ValidPsp(inp);
  assert ValidReason(inp);
  assert LookupKey("paypal", "PROBLEM_WITH_REMITTANCE") == "";
  assert !IsRefused(inp);
}

