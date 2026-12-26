#!/usr/bin/env node
/**
 * check-webmcp-direct-execute.mjs — WEBMCP-DIRECT-EXECUTE-VM-GATE-1
 *
 * The direct-mode sibling of check-webmcp-wrapper-execute.mjs. The wrapper gate
 * and the deep-link gate both iterate the PREFILL registration set only: for a
 * DIRECT-mode page the generator's own adjudicateTool() refuses (the manifest
 * inputs have no single control to prefill, so `form-element mapping
 * incomplete` fails them), which means no gate ever executed a direct page's
 * registered execute() body or its human form path. This gate closes that door
 * for the direct-mode set, derived at EVERY run by the same live static
 * adjudication the generator's `--direct` probe uses (directAdjudication,
 * scripts/gen-webmcp-registrations.mjs) — the page list is never hand-listed:
 *
 *   Leg 1 (execute): load the page in the wrapper gate's minimal-DOM vm
 *     harness (imported — its bytes stay untouched) with a CAPTURING
 *     document.modelContext, run the inline scripts in document order, take
 *     the registered tool's execute(), hand it fixture 0's policy_parameters
 *     (chaingraph/kernels/fixtures/), and assert the call SETTLES with a
 *     result artifact whose execution_hash equals the fixture's golden_hash.
 *     Three of the direct pages' delegates return the page's hashless result
 *     global ({ pp, output_payload, compliance_flags }); there the verdict
 *     re-hashes (policy_parameters/pp, output_payload) through the SAME
 *     executionHash the generator's direct probe uses — settling on the
 *     fixture golden is the same assertion either way.
 *   Leg 2 (run-path, the human-form proof): no direct page carries a bridge
 *     reader, so per the row the page's NO-ARG RUN WRAPPER is driven: prefill
 *     the page's own controls from fixture 0 (the per-page adapters below are
 *     the only page-shaped wiring in this gate; the PAGE SET is never
 *     hand-listed and an unwired page is a fail-closed RED, so a new direct
 *     page cannot silently skip leg 2), invoke the run wrapper, and assert the
 *     page's result global settles holding (policy_parameters, output_payload)
 *     that re-hash to the fixture's golden_hash. Every vm run carries the
 *     wrapper gate's timeout guards — a hung run is a RED naming the page and
 *     leg, never a wedge.
 *
 * RED-then-GREEN controls: `--self-test` builds a synthetic direct page and
 * proves leg-1 GREEN, a wrong-hash RED, and a never-settling RED; leg-2 GREEN,
 * a run-throw RED, a wrong-hash RED, and the unwired-adapter fail-closed RED.
 *
 * Usage:
 *   node scripts/check-webmcp-direct-execute.mjs                # gate (exit 1 on failure)
 *   node scripts/check-webmcp-direct-execute.mjs --only <tool>  # one page (both legs)
 *   node scripts/check-webmcp-direct-execute.mjs --json         # one JSON line per clean leg
 *   node scripts/check-webmcp-direct-execute.mjs --self-test    # in-script RED/GREEN controls
 */

import { readFileSync, existsSync } from 'node:fs';
import { resolve, dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import * as vm from 'node:vm';
import { executionHash } from '../chaingraph/kernels/_hash.mjs';
import { readOutcome } from '../chaingraph/kernels/_shape.mjs';
import { deriveTargets, adjudicateTool, directAdjudication, probeFunctionExecutes } from './gen-webmcp-registrations.mjs';
import { makeExecuteSandbox, extractInlineScripts, judgeExecute } from './check-webmcp-wrapper-execute.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');
const ONLY = process.argv.includes('--only') ? process.argv[process.argv.indexOf('--only') + 1] : null;
const JSONMODE = process.argv.includes('--json');
const SELFTEST = process.argv.includes('--self-test');
const LEG1_TIMEOUT_MS = 15_000;
const LEG2_TIMEOUT_MS = 15_000;

function stripHash(h) {
  return String(h).replace(/^sha256:/, '');
}

/* ── sandbox augmentation (direct-mode execute bodies paint) ─────────────── */

/**
 * The direct delegate's execute() runs the page's render function and inserts
 * the mandatory "Inputs used by the agent" echo panel with
 * `document.body.insertBefore(...)` (wrapper pages never paint inside
 * execute(), so the wrapper harness never needed it). The element stub itself
 * is untouched — the insertion is a no-op capture, exactly like appendChild.
 */
function augmentForDirectPaint(sandbox) {
  sandbox.document.body.insertBefore = function insertBefore(child) { return child; };
  sandbox.document.body.firstChild = null;
  sandbox.document.body.removeChild = function removeChild(child) { return child; };
  sandbox.document.head.insertBefore = function insertBefore(child) { return child; };
  sandbox.document.head.firstChild = null;
  sandbox.document.head.removeChild = function removeChild(child) { return child; };
}

/* ── leg 1: the registered tool's execute() on fixture 0 ─────────────────── */

/**
 * Load one direct page, run its inline scripts in document order, and drive
 * the registered tool's execute(fixture-0 policy_parameters). Same verdict
 * shape as the wrapper gate's runWrapperExecute: { ok, error?, toolName?,
 * returned?, executionHash? } — ok=false only for HARNESS failures; per-call
 * verdicts are judgeDirectExecute's.
 */
export async function runDirectExecute(pageAbs, pageRel, params) {
  const html = readFileSync(pageAbs, 'utf8');
  const { scripts, seedElements } = extractInlineScripts(html);
  if (scripts.length === 0) return { ok: false, error: 'no inline scripts found' };
  const { sandbox, warns, registered } = makeExecuteSandbox(seedElements);
  augmentForDirectPaint(sandbox);
  const context = vm.createContext(sandbox);
  for (let i = 0; i < scripts.length; i++) {
    try {
      new vm.Script(scripts[i], { filename: `${pageRel}#script-${i}` }).runInContext(context);
    } catch (e) {
      return { ok: false, error: `inline script ${i} threw at load: ${e.message}` };
    }
  }
  if (registered.length === 0) {
    const why = warns.filter((w) => w.length).join(' | ') || 'no diagnostic emitted';
    return { ok: false, error: `page registered no WebMCP tool (modelContext capture empty — registration block missing or feature-detect failed; ${why})` };
  }
  return await new Promise((resolveOutcome) => {
    const timer = setTimeout(() => resolveOutcome({ ok: false, error: `execute() did not settle within ${LEG1_TIMEOUT_MS}ms — a wedging direct execute blocks its host forever` }), LEG1_TIMEOUT_MS);
    (async () => {
      let returned;
      try {
        returned = await registered[0].execute(params);
      } catch (e) {
        return { ok: false, error: `execute() threw: ${e.message}`, returned: undefined };
      }
      return { ok: true, returned };
    })().then((r) => {
      clearTimeout(timer);
      if (!r.ok) return resolveOutcome(r);
      resolveOutcome({ ok: true, toolName: registered[0].name, returned: r.returned, executionHash: r.returned?.execution_hash, sandbox });
    });
  });
}

/**
 * Leg-1 verdict. Reuses the wrapper gate's judgeExecute verdict, with one
 * direct-mode extension: where the returned artifact carries no execution_hash
 * (the delegates return the kernel's raw outcome or the page's hashless result
 * global), the verdict re-hashes through the same executionHash the
 * generator's probe uses — the preimage is the artifact's own
 * policy_parameters/pp when it echoes one, else the params the caller handed
 * execute() (fixture 0's policy_parameters, unchanged by the delegate).
 */
async function judgeDirectExecute(result, expectedHash, params) {
  const base = judgeExecute(result, expectedHash);
  if (base.ok) return base;
  const returned = result.returned;
  if (!result.ok || !returned || typeof returned !== 'object' || typeof returned.error === 'string' || returned.execution_hash) return base;
  const pp = returned.policy_parameters ?? returned.pp ?? params;
  if (!pp || typeof pp !== 'object') return { ok: false, problem: 'execute() result carries neither execution_hash nor a policy_parameters/pp to re-hash — not a result artifact a host could verify' };
  if (returned.output_payload === undefined) return { ok: false, problem: 'execute() result carries neither execution_hash nor an output_payload to re-hash' };
  let produced;
  try {
    produced = await executionHash(pp, readOutcome(returned));
  } catch (e) {
    return { ok: false, problem: `execute() result re-hash failed: ${e.message}` };
  }
  const producedHex = stripHash(produced);
  const expectedHex = stripHash(expectedHash);
  if (producedHex !== expectedHex) {
    return { ok: false, problem: `execute() re-hashed result mismatch — execute path produced ${producedHex.slice(0, 16)}…, fixture golden_hash is ${expectedHex.slice(0, 16)}…` };
  }
  return { ok: true };
}

/* ── leg 2: the page's own no-arg run wrapper on prefilled fixture 0 ─────── */

/**
 * Per-page leg-2 wiring. The PAGE SET is never hand-listed (it is derived by
 * directAdjudication on every run); this table only teaches the gate how each
 * direct page's run wrapper reads its controls, so fixture 0 can be prefilled
 * in the harness the way a human form submission would. A derived direct page
 * with NO entry here is a fail-closed RED — it can never silently skip leg 2.
 * Encoding rules mirror each page's run path exactly (JSON textareas stay
 * JSON, numbers arrive as strings, checkboxes as 'true'/'false').
 */
// art-616's charge controls (#c_<type>) — the page's own CHARGE_ORDER list.
const ART616_CHARGE_TYPES = ['credit_insurance_premium', 'single_premium_credit_insurance_charge', 'debt_cancellation_fee', 'debt_suspension_fee', 'credit_related_ancillary_product_fee', 'finance_charge', 'application_fee', 'participation_fee', 'other_credit_card_fee'];

const RUN_PATH_ADAPTERS = {
  '790-event-position-limit-check': {
    run: 'runCompute',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'profile', pp.profile ?? '');
      setVal(sandbox, 'as_of', pp.as_of ?? '');
      setVal(sandbox, 'aggregation', pp.aggregation ?? '');
      setVal(sandbox, 'netting', pp.netting ?? '');
      setVal(sandbox, 'participant_class', pp.participant_class ?? '');
      const mm = {};
      if (pp.mm_accountability_multiplier !== undefined) mm.mm_accountability_multiplier = pp.mm_accountability_multiplier;
      if (pp.mm_limit_exempt !== undefined) mm.mm_limit_exempt = pp.mm_limit_exempt;
      setVal(sandbox, 'mm_overrides', Object.keys(mm).length ? JSON.stringify(mm) : '');
      setVal(sandbox, 'positions', JSON.stringify(pp.positions, null, 1));
    },
  },
  'art-559-attest-calc-agent-independence': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'calcAgentId', pp.calc_agent_id);
      setVal(sandbox, 'partiesJson', JSON.stringify(pp.interested_parties, null, 2));
      setVal(sandbox, 'relDecl', pp.relationship_declaration ?? '');
      setVal(sandbox, 'disclosureNote', pp.disclosure_note ?? '');
      setVal(sandbox, 'triggerHash', pp.trigger_ref?.execution_hash ?? '');
      setVal(sandbox, 'triggerToolId', pp.trigger_ref?.tool_id ?? '');
    },
  },
  'art-566-iolta-three-way-reconciliation': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'clientsJson', JSON.stringify(pp.client_ledgers, null, 2));
      setVal(sandbox, 'outstandingJson', JSON.stringify(pp.outstanding_items, null, 2));
      setVal(sandbox, 'tolerance', String(pp.reconciliation_tolerance_minor));
      setVal(sandbox, 'periodStart', pp.statement_period?.start_date ?? '');
      setVal(sandbox, 'periodEnd', pp.statement_period?.end_date ?? '');
      setVal(sandbox, 'bankBal', String(pp.bank?.ending_balance_minor ?? ''));
      setVal(sandbox, 'bankDate', pp.bank?.statement_date ?? '');
      setVal(sandbox, 'trustBal', String(pp.trust_ledger?.ending_balance_minor ?? ''));
      setVal(sandbox, 'trustAsOf', pp.trust_ledger?.as_of ?? '');
    },
  },
  'art-588-docket-deadline-sweep': {
    run: 'runSweep',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'recordsJson', JSON.stringify(pp.records, null, 2));
      setVal(sandbox, 'holidayDates', JSON.stringify(pp.roll_rule?.holiday_dates ?? [], null, 2));
      setVal(sandbox, 'asOfDate', pp.as_of_date ?? '');
      setVal(sandbox, 'dueSoonDays', String(pp.due_soon_days_threshold ?? ''));
      setVal(sandbox, 'rollWeekends', String(pp.roll_rule?.roll_weekends ?? ''));
      setVal(sandbox, 'rollDirection', pp.roll_rule?.roll_direction ?? '');
    },
  },
  'art-619-ccd2-aprc-annex3-recompute': {
    // The page reads flow rows OUT of the DOM (readFlows over #ddBody/#rpBody
    // tr rows), so the adapter serves fixture rows through querySelectorAll —
    // the same table a human builds with the add-drawdown/add-repayment rows.
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const row = (f) => ({
        querySelector(sel) {
          const v = sel === '.amt' ? f.amount : sel === '.full' ? f.full_periods : f.fraction;
          return { value: String(v) };
        },
      });
      const ddRows = (pp.drawdowns ?? []).map(row);
      const rpRows = (pp.repayments ?? []).map(row);
      const realQuerySelectorAll = sandbox.document.querySelectorAll.bind(sandbox.document);
      sandbox.document.querySelectorAll = (sel) => {
        if (sel === '#ddBody tr') return ddRows;
        if (sel === '#rpBody tr') return rpRows;
        return realQuerySelectorAll(sel);
      };
    },
  },
  'art-499-check-safeguarding-reconciliation': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'asOfDate', pp.as_of_date ?? '');
      setVal(sandbox, 'currency', pp.currency ?? '');
      setVal(sandbox, 'reconType', pp.reconciliation_type ?? '');
      setVal(sandbox, 'requirement', String(pp.safeguarding_requirement_minor_units ?? ''));
      setVal(sandbox, 'tolerance', String(pp.tolerance_minor_units ?? ''));
      setVal(sandbox, 'componentsJson', JSON.stringify(pp.safeguarding_resource_components ?? [], null, 2));
    },
  },
  'art-500-classify-safeguarding-method': {
    run: 'runClassify',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'asOfDate', pp.as_of_date ?? '');
      setVal(sandbox, 'highWater', String(pp.relevant_funds_high_water_minor_units ?? ''));
      setVal(sandbox, 'weeksObserved', String(pp.weeks_observed ?? ''));
      setVal(sandbox, 'streamsJson', JSON.stringify(pp.streams ?? [], null, 2));
    },
  },
  'art-501-build-safeguarding-audit-evidence': {
    run: 'runPack',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'firmRef', pp.firm_ref ?? '');
      setVal(sandbox, 'periodStart', pp.audit_period?.start_date ?? '');
      setVal(sandbox, 'periodEnd', pp.audit_period?.end_date ?? '');
      setVal(sandbox, 'attestedSubject', pp.attested_subject === undefined ? '' : JSON.stringify(pp.attested_subject, null, 2));
      setVal(sandbox, 'reconResults', pp.reconciliation_results === undefined ? '' : JSON.stringify(pp.reconciliation_results, null, 2));
      setVal(sandbox, 'methodClassification', pp.method_classification === undefined ? '' : JSON.stringify(pp.method_classification, null, 2));
      setVal(sandbox, 'haRecords', pp.accountability_records === undefined ? '' : JSON.stringify(pp.accountability_records, null, 2));
      setVal(sandbox, 'mgmtResponses', pp.management_responses === undefined ? '' : JSON.stringify(pp.management_responses, null, 2));
    },
  },
  'art-151-agent-obo-mandate-validator': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'mandate_subject', pp.mandate?.subject ?? '');
      setVal(sandbox, 'mandate_intent', pp.mandate?.intent ?? '');
      setVal(sandbox, 'mandate_scope', (pp.mandate?.scope ?? []).join('\n'));
      setVal(sandbox, 'mandate_valid_until', pp.mandate?.valid_until_unix === undefined || pp.mandate?.valid_until_unix === null ? '' : String(pp.mandate.valid_until_unix));
      setVal(sandbox, 'now_unix', pp.now_unix === undefined || pp.now_unix === null ? '' : String(pp.now_unix));
    },
  },
  'art-237-validate-agent-audit-trail': {
    // runValidate() reads the #agentIdentity/#actionClass/#outcome/#trustLevel
    // selects-inputs, #sha256Prev, #ecdsaSig (presence = non-empty), #reason
    // (action_detail) and #recordId; optional fields are cleared when the
    // fixture does not exercise them so the run-path pp matches fixture 0.
    run: 'runValidate',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'agentIdentity', pp.agent_identity ?? '');
      setVal(sandbox, 'actionClass', pp.action_class ?? '');
      setVal(sandbox, 'outcome', pp.outcome ?? '');
      setVal(sandbox, 'trustLevel', pp.trust_level ?? '');
      setVal(sandbox, 'sha256Prev', pp.sha256_prev_record ?? '');
      setVal(sandbox, 'ecdsaSig', pp.ecdsa_present ? 'fixture-signature-present' : '');
      setVal(sandbox, 'reason', pp.action_detail ?? '');
      setVal(sandbox, 'recordId', pp.record_id ?? '');
    },
  },
  'art-691-regulatory-obligations-register': {
    // run() parses the #input_parameters textarea (the input_parameters value)
    // and wraps it into the policy_parameters preimage before compute(); the
    // adapter serves fixture 0's input_parameters through that control.
    run: 'run',
    prefill(sandbox, fx) {
      setVal(sandbox, 'input_parameters', JSON.stringify(fx.policy_parameters.input_parameters));
    },
  },
  'art-628-declarative-decision-tree-evaluator': {
    // run() clones the page's DEMO_TREE constant (the tree the human sees) and
    // reads the fact checkboxes; the adapter sets each fixture fact checkbox.
    // The golden comparison is the proof the demo tree matches the fixture.
    run: 'run',
    prefill(sandbox, fx) {
      const facts = fx.policy_parameters.facts ?? {};
      for (const k of Object.keys(facts)) setVal(sandbox, `f_${k}`, facts[k] ? 'true' : 'false');
    },
  },
  'art-704-ai-token-spend': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'as_of', pp.as_of ?? '');
      const nums = ['requests_per_month', 'input_tokens_per_request', 'cached_input_share_bp', 'cache_write_tokens_per_request', 'output_tokens_per_request', 'batch_share_bp', 'long_context_share_bp'];
      for (const n of nums) setVal(sandbox, n, pp.usage?.[n] === undefined ? '' : String(pp.usage[n]));
      setVal(sandbox, 'cache_write_ttl', pp.usage?.cache_write_ttl ?? '');
      setVal(sandbox, 'price_table', pp.price_table === undefined ? '' : JSON.stringify(pp.price_table));
      setVal(sandbox, 'compare', pp.compare === undefined ? '' : JSON.stringify(pp.compare));
    },
  },
  'art-616-mla-mapr-actuarial-recompute': {
    run: 'runMapr',
    prefill(sandbox, fx) {
      // The form path assembles the scalar shorthand (loan_amount/payment_amount/
      // num_payments); fixture 0's advances/payments arrays are not form-
      // expressible, so leg 2 settles on the equivalent shorthand schedule and
      // its hash divergence is documented in the baseline.
      const pp = fx.policy_parameters;
      const singleAdvance = Array.isArray(pp.advances) && pp.advances.length === 1 ? pp.advances[0] : null;
      const firstPayment = Array.isArray(pp.payments) && pp.payments.length ? pp.payments[0] : null;
      setVal(sandbox, 'loanAmount', singleAdvance ? String(singleAdvance.amount) : '');
      setVal(sandbox, 'paymentAmount', firstPayment ? String(firstPayment.amount) : '');
      setVal(sandbox, 'numPayments', String(Array.isArray(pp.payments) ? pp.payments.length : 1));
      setVal(sandbox, 'periodsPerYear', String(pp.periods_per_year ?? 12));
      setVal(sandbox, 'oddDays', '0');
      setVal(sandbox, 'unitPeriodDays', '30');
      setVal(sandbox, 'isCreditCard', 'no');
      setVal(sandbox, 'shortTermClaimed', 'no');
      for (const t of ART616_CHARGE_TYPES) setVal(sandbox, `c_${t}`, '0');
    },
  },
  // PR-2734-WEBMCP-CURE-1: the agent-payment-compliance-trail chain's six
  // direct-mode pages (art-01 is wrapper/prefill-bound, so it never appears
  // here). Adapters name each page's no-arg run wrapper and prefill fixture 0
  // into the page's own controls; where fixture 0's policy_parameters is {}
  // (art-10/art-62/art-104) the run path cannot reproduce the kernel golden's
  // empty-pp preimage and the leg-2 mismatch is baselined with a reason.
  'art-565-kya-x402-scope-verifier': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'credInput', JSON.stringify(pp.kya_credential ?? {}, null, 2));
      setVal(sandbox, 'payInput', JSON.stringify(pp.x402_payload ?? {}, null, 2));
    },
  },
  'art-585-sanctions-screening-evidence-pack': {
    run: 'runBindingCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'ppQuery', pp.screening?.query ?? '');
      setVal(sandbox, 'ppDecision', pp.screening?.decision ?? '');
      setVal(sandbox, 'ppMatchCount', pp.screening?.match_count == null ? '' : String(pp.screening.match_count));
      setVal(sandbox, 'ppDatasetId', pp.dataset_ref?.dataset_id ?? '');
      setVal(sandbox, 'ppDatasetVersion', pp.dataset_ref?.version ?? '');
      setVal(sandbox, 'ppDigestAlgo', pp.dataset_ref?.digest_algo ?? '');
      setVal(sandbox, 'ppPublishedDigest', pp.dataset_ref?.published_digest ?? '');
      setVal(sandbox, 'ppCallerDigest', pp.caller_computed_digest ?? '');
    },
  },
  'art-699-x402-permit2-evidence-recomputer': {
    run: 'run',
    prefill(sandbox, fx) {
      setVal(sandbox, 'ppInput', JSON.stringify(fx.policy_parameters, null, 2));
    },
  },
  'art-10-amla-transaction-typology-risk-scorer': {
    run: 'runScoring',
    prefill(sandbox, fx) {
      // fixture 0 carries {} (the kernel's default-scenario path); load the
      // page's own structuring scenario so the form path still runs end-to-end.
      if (typeof sandbox.loadScenario === 'function') sandbox.loadScenario('structuring');
      // the six weight sliders carry their defaults only as HTML value
      // attributes, which the element stubs do not reproduce — set them so
      // runScoring's bare parseFloat() calls never see NaN.
      setVal(sandbox, 'wStructuring', '1.0');
      setVal(sandbox, 'wLayering', '1.0');
      setVal(sandbox, 'wFunnel', '1.0');
      setVal(sandbox, 'wRoundtrip', '1.0');
      setVal(sandbox, 'wVelocity', '1.0');
      setVal(sandbox, 'wTravelRule', '1.2');
    },
  },
  'art-104-tfr-travel-rule-batch-validator': {
    run: 'run',
    prefill(sandbox, fx) {
      setVal(sandbox, 'transfer_batch', '[]');
      setVal(sandbox, 'tfr_threshold', '1000');
    },
  },
  // WEBMCP-LEG1-TODO-ART100-105-1: the five leg-1 carryover repoints. Every
  // fixture 0 carries {} (each kernel's default-inputs path); the pages' empty
  // forms exercise that same path through their own controls, so the prefills
  // stay empty like art-62's. Each getPP() always emits the full control shape,
  // so the leg-2 form preimage cannot equal the golden {} preimage; every
  // mismatch is baselined with a measured reason.
  'art-100-mica-casp-authorization-readiness': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {} (the grade-F all-missing default-scenario path);
      // no services checked + selects at 'none' is the same path through the
      // page's own controls.
    },
  },
  'art-101-mica-art67-own-funds-calculator': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {} (the permanent-minimum binding-basis path); the
      // empty form is that same path through the page's own controls.
    },
  },
  'art-102-crypto-asset-whitepaper-linter': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the empty form is the kernel's default path
      // through the page's own controls.
    },
  },
  'art-103-mar-crypto-surveillance-readiness': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the empty form is the kernel's default path
      // through the page's own controls.
    },
  },
  'art-105-mica-token-service-scoper': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the empty form is the kernel's default path
      // through the page's own controls.
    },
  },
  // WEBMCP-FN-SHAPE-LEG-7H-1: the two eligible pages of leg 7H. Each drives its
  // own run() from the form's default controls (fixture 0 carries {}).
  'art-85-pqc-timeline-fit-diagnostic': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the form's default controls are that same path.
    },
  },
  'art-86-tls-pki-migration-planner': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the form's default controls are that same path.
    },
  },
  // WEBMCP-FN-SHAPE-LEG-7I-1: the ten eligible pages of leg 7I. Each drives its
  // own run() from the form's default controls (fixture 0 carries {}).
  'art-87-iso20022-pqc-readiness-checker': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the form's default controls are that same path.
    },
  },
  'art-88-fido-pqc-conformance-checker': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the form's default controls are that same path.
    },
  },
  'art-89-blockchain-quantum-risk-classifier': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the form's default controls are that same path.
    },
  },
  'art-90-sanctions-screening-fit-diagnostic': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the form's default controls are that same path.
    },
  },
  'art-92-screening-list-coverage-checker': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the form's default controls are that same path.
    },
  },
  'art-94-eccn-dual-use-classifier': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the form's default controls are that same path.
    },
  },
  'art-95-circumvention-diligence-assessor': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the form's default controls are that same path.
    },
  },
  'art-96-no-russia-clause-pack-builder': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the form's default controls are that same path.
    },
  },
  'art-97-sanctions-screening-quality-scorer': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the form's default controls are that same path.
    },
  },
  'art-98-mica-casp-fit-diagnostic': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {}; the form's default controls are that same path.
    },
  },
  'art-62-ap2-payment-receipt-verifier': {
    run: 'run',
    prefill(sandbox) {
      // fixture 0 carries {} (the kernel's rejected-inputs path); the form's
      // empty fields exercise that same path through the page's own controls.
    },
  },
  // PR-3262-DIRECT-REG-CURE-1: the two manifest-repointed FIX-MANIFEST pages
  // (WEBMCP-FN-SHAPE-LEG-2). Their adapters map fixture policy_parameters onto
  // the pages' own controls; with fixture 0's empty pp both run the pages'
  // default tier / rejected-inputs paths through the real controls.
  'art-203-embedded-license-selector': {
    run: 'runSelector',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      // the selects drive booleans via value === 'yes'; 'no' is the page's
      // explicit all-false tier (fixture 0's empty-input default).
      setVal(sandbox, 'commercialSel', pp.commercial_use ? 'yes' : 'no');
      setVal(sandbox, 'displaySel', pp.public_display ? 'yes' : 'no');
      setVal(sandbox, 'sharingSel', pp.allow_sharing ? 'yes' : 'no');
    },
  },
  'art-204-license-compatibility-checker': {
    run: 'runChecker',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      // '' (not undefined) so runChecker's .trim() sees the page's empty-form
      // rejected-inputs path, matching fixture 0's {} default.
      setVal(sandbox, 'parentIn', pp.parent_license ?? '');
      setVal(sandbox, 'childIn', pp.child_license ?? '');
    },
  },
  // PR-3348-DIRECT-REG-CURE-1: the three manifest-repointed FIX-MANIFEST pages
  // (WEBMCP-FN-SHAPE-LEG-3). Adapters map fixture policy_parameters onto the
  // pages' own controls; where fixture 0's pp is {} or omits a key the form
  // path always emits (collectPP/getPP defaults), the run-path pp cannot
  // reproduce the kernel golden's raw-pp preimage and the leg-2 mismatch is
  // baselined with a reason.
  'art-206-rights-record-builder': {
    run: 'runBuilder',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      // collectPP() always returns the full row shape (territory/renewal
      // defaults, rights_vector from rvState), so fixture 0's {} preimage is
      // not form-reproducible; empty controls exercise the page's own
      // empty-input path.
      setVal(sandbox, 'assetRef', pp.asset_ref ?? '');
      setVal(sandbox, 'licensor', pp.licensor ?? '');
      setVal(sandbox, 'licensee', pp.licensee ?? '');
      setVal(sandbox, 'licenseId', pp.license_id ?? '');
      setVal(sandbox, 'territory', pp.territory ?? '');
      setVal(sandbox, 'termYears', pp.term_years === undefined ? '' : String(pp.term_years));
      setVal(sandbox, 'renewal', pp.renewal ?? '');
    },
  },
  'art-280-reserve-proof-verifier': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      // getPP() always returns {exchange, merkle_proof, storage_proof_composition}
      // (por_round only when its controls are filled), so fixture 0's {}
      // preimage is not form-reproducible; empty controls run the page's
      // empty-form path.
      setVal(sandbox, 'exchange', pp.exchange ?? '');
      setVal(sandbox, 'merkle_proof', pp.merkle_proof === undefined ? '' : JSON.stringify(pp.merkle_proof, null, 2));
    },
  },
  // WEBMCP-GEN-DOM-SCAN-RECEIVER-1-RESUME-1: the two pages the corrected DOM
  // scan admits. Adapters map fixture policy_parameters onto each page's own
  // controls (art-278 serves its attestation rows through querySelectorAll,
  // the way art-619 does).
  'art-278-reputation-score-aggregator': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'subject_id', pp.subject_id ?? '');
      setVal(sandbox, 'as_of', pp.as_of ?? '');
      setVal(sandbox, 'decay_half_life_days', pp.decay_half_life_days === undefined ? '' : String(pp.decay_half_life_days));
      const atts = pp.attestations ?? [];
      const rows = atts.map((a, i) => {
        setVal(sandbox, 'a_issuer_' + i, a.issuer_id ?? '');
        setVal(sandbox, 'a_receipt_' + i, a.receipt_hash ?? '');
        setVal(sandbox, 'a_issued_' + i, a.issued_at ?? '');
        setVal(sandbox, 'a_competence_' + i, String(a.dims?.competence ?? ''));
        setVal(sandbox, 'a_integrity_' + i, String(a.dims?.integrity ?? ''));
        setVal(sandbox, 'a_timeliness_' + i, String(a.dims?.timeliness ?? ''));
        setVal(sandbox, 'a_cooperation_' + i, String(a.dims?.cooperation ?? ''));
        setVal(sandbox, 'a_weight_' + i, a.weight_hint === undefined ? '' : String(a.weight_hint));
        return { id: 'attRow' + i };
      });
      const realQuerySelectorAll = sandbox.document.querySelectorAll.bind(sandbox.document);
      sandbox.document.querySelectorAll = (sel) => (sel === '#attRows .att-row' ? rows : realQuerySelectorAll(sel));
    },
  },
  'art-288-map-iso20022-to-evm-calldata': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const f = pp.iso_fields ?? {};
      setVal(sandbox, 'iso_message_type', pp.iso_message_type ?? '');
      setVal(sandbox, 'mapping_profile', pp.mapping_profile ?? '');
      for (const k of ['instructedAmount', 'currency', 'debtorAccount', 'creditorAccount', 'endToEndId', 'uetr', 'purposeCode']) setVal(sandbox, k, f[k] ?? '');
      setVal(sandbox, 'abi_function', pp.contract_abi_fragment?.function ?? '');
      setVal(sandbox, 'abi_inputs', JSON.stringify(pp.contract_abi_fragment?.inputs ?? []));
    },
  },
  'art-284-did-webvh-log-verifier': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      // getPP() always adds max_entries (control default 100), which fixture
      // 0's pp omits, so the golden preimage is not form-reproducible; the
      // fixture's did/did_log are served through the page's real controls.
      setVal(sandbox, 'did', pp.did ?? '');
      setVal(sandbox, 'logInput', JSON.stringify(pp.did_log ?? [], null, 2));
      setVal(sandbox, 'max_entries', pp.max_entries === undefined ? '' : String(pp.max_entries));
    },
  },
  // PR-3349-DIRECT-REG-CURE-1: the four manifest-repointed FIX-MANIFEST pages
  // (WEBMCP-FN-SHAPE-LEG-4). Adapters map fixture policy_parameters onto the
  // pages' own controls; where fixture 0's pp is {} and the form path always
  // emits a full row shape (getPP defaults), the run-path pp cannot reproduce
  // the kernel golden's raw-pp preimage and the leg-2 mismatch is baselined
  // with a reason.
  'art-286-anchored-extract-verifier': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      // getPP() always returns the full row shape (extract with parsed
      // merkle_path, claimed_root, source_class, anchor_evidence), so fixture
      // 0's {} preimage is not form-reproducible; empty controls run the
      // page's own empty-input path (the fixture's REFUSED_UNANCHORED
      // no-anchor default).
      setVal(sandbox, 'leaf_content_hash', pp.extract?.leaf_content_hash ?? '');
      setVal(sandbox, 'merkle_path', pp.extract?.merkle_path === undefined ? '' : JSON.stringify(pp.extract.merkle_path));
      setVal(sandbox, 'claimed_root', pp.claimed_root ?? '');
      setVal(sandbox, 'source_class', pp.source_class ?? '');
    },
  },
  'art-287-revocation-status-verifier': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      // getPP() returns {} verbatim when has_status is 'no', so fixture 0's
      // absent-credential_status no-signal preimage IS form-reproducible;
      // with a credential_status present the four controls carry the fixture
      // values through the page's real form path.
      if (!pp.credential_status) { setVal(sandbox, 'has_status', 'no'); return; }
      setVal(sandbox, 'has_status', 'yes');
      setVal(sandbox, 'status_list_credential_url', pp.credential_status.statusListCredential ?? '');
      setVal(sandbox, 'status_list_index', pp.credential_status.statusListIndex === undefined || pp.credential_status.statusListIndex === null ? '' : String(pp.credential_status.statusListIndex));
      setVal(sandbox, 'status_type', pp.credential_status.type ?? '');
      setVal(sandbox, 'encoded_list', pp.status_list_credential?.encodedList ?? '');
    },
  },
  'art-291-screen-onledger-transfer-batch': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      // getPP() parses the transfers JSON textarea, splits flagged_names on
      // commas and reads the profile control; fixture 0's three members
      // round-trip through those controls, so the golden preimage is
      // form-reproducible.
      setVal(sandbox, 'transfers', JSON.stringify(pp.transfers ?? []));
      setVal(sandbox, 'flagged_names', ((pp.screening_lists_meta ?? {}).flagged_names ?? []).join(', '));
      setVal(sandbox, 'profile', pp.profile ?? '');
    },
  },
  'art-292-attest-settlement-orchestrator': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      // getPP() reads the orchestrator_manifest trio, the decision_policy_ref,
      // the kernel_bindings JSON textarea and the transport control; fixture
      // 0's pp round-trips through all of them, so the golden preimage is
      // form-reproducible.
      setVal(sandbox, 'orch_name', (pp.orchestrator_manifest ?? {}).name ?? '');
      setVal(sandbox, 'orch_version', (pp.orchestrator_manifest ?? {}).version ?? '');
      setVal(sandbox, 'orch_description', (pp.orchestrator_manifest ?? {}).description ?? '');
      setVal(sandbox, 'decision_policy_ref', pp.decision_policy_ref ?? '');
      setVal(sandbox, 'kernel_bindings', JSON.stringify(pp.kernel_bindings ?? [], null, 2));
      setVal(sandbox, 'transport', pp.transport ?? '');
    },
  },
  // ── leg 5 (WEBMCP-FN-SHAPE-LEG-5-1) pages: fixture-0 prefills for the 13
  // repointed manifests. run-wrapper names and control ids read straight from
  // each page's own pp-collection code; JSON textareas stay JSON, numbers
  // arrive as strings, checkboxes flip .checked.
  'art-317-rhc-multiplier-reconciler': {
    run: 'runReconciler',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'eventLog', JSON.stringify(pp.event_log, null, 2));
      setVal(sandbox, 'actionType', pp.declared_action?.type ?? '');
      setVal(sandbox, 'declaredRatio', String(pp.declared_action?.ratio ?? ''));
      setVal(sandbox, 'exDate', pp.declared_action?.ex_date ?? '');
      setVal(sandbox, 'priorMult', String(pp.prior_multiplier));
      setVal(sandbox, 'currentMult', String(pp.current_multiplier));
      setVal(sandbox, 'rawBefore', String(pp.raw_balance_before));
      setVal(sandbox, 'rawAfter', String(pp.raw_balance_after));
    },
  },
  'art-320-rhc-collateral-haircut': {
    run: 'runHaircut',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'positionValue', String(pp.position_value));
      setVal(sandbox, 'baseHaircut', String(pp.base_haircut));
      setVal(sandbox, 'feedTimestamp', String(pp.feed_round?.timestamp ?? ''));
      setVal(sandbox, 'heartbeatSeconds', String(pp.feed_round?.heartbeat_seconds ?? ''));
      setVal(sandbox, 'currentTime', String(pp.current_time));
      sandbox.document.getElementById('sequencerUp').checked = pp.sequencer_uptime?.is_up ?? false;
      setVal(sandbox, 'sequencerSince', String(pp.sequencer_uptime?.since_timestamp ?? ''));
      setVal(sandbox, 'graceSeconds', String(pp.sequencer_uptime?.grace_period_seconds ?? ''));
      sandbox.document.getElementById('underlyingHalted').checked = pp.underlying_market_state?.is_halted ?? false;
    },
  },
  'art-321-rhc-bold-finality-classifier': {
    run: 'runClassifier',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'l2Inclusion', String(pp.l2_inclusion_timestamp));
      sandbox.document.getElementById('batchPosted').checked = pp.batch_posted_to_l1 ?? false;
      sandbox.document.getElementById('assertionCreated').checked = pp.assertion_created ?? false;
      setVal(sandbox, 'assertionTimestamp', String(pp.assertion_created_timestamp));
      setVal(sandbox, 'challengeWindow', String(pp.challenge_window_seconds ?? ''));
      setVal(sandbox, 'currentTime', String(pp.current_time));
      setVal(sandbox, 'finalityClaim', pp.finality_claim ?? '');
    },
  },
  'art-322-rhc-ap-redemption-stress': {
    // runStress hardcodes issuer_credit.rating_available to false — the page's
    // own shape; fixture 0 also carries rating_available false, so the form pp
    // round-trips everything the form can express.
    run: 'runStress',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'apList', JSON.stringify(pp.authorised_participants, null, 2));
      setVal(sandbox, 'dailyVolume', String(pp.secondary_market_depth?.daily_volume_usd ?? ''));
      setVal(sandbox, 'spreadBps', String(pp.secondary_market_depth?.bid_ask_spread_bps ?? ''));
      setVal(sandbox, 'obligor', pp.issuer_credit?.obligor ?? '');
    },
  },
  'art-324-tvm-npv': {
    run: 'runCompute',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'mode', pp.mode ?? 'periods');
      setVal(sandbox, 'discountRate', String(pp.discount_rate_pct ?? ''));
      setVal(sandbox, 'dayCount', pp.day_count_convention ?? '');
      setVal(sandbox, 'valuationDate', pp.valuation_date ?? '');
      setVal(sandbox, 'cashFlows', (pp.cash_flows ?? []).map((cf) => cf.t === undefined ? String(cf.amount) : String(cf.amount) + ', ' + String(cf.t)).join('\n'));
    },
  },
  'art-325-tvm-irr': {
    // readInputs always emits bracket_lo/bracket_hi/tolerance/max_iterations
    // (page defaults); the controls stay at their HTML defaults so the leg
    // runs the page's own solver controls end-to-end.
    run: 'runCompute',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'cashFlows', (pp.cash_flows ?? []).map((cf) => String(cf.amount)).join('\n'));
    },
  },
  'art-326-tvm-xirr': {
    // Dates-mode rows ("amount, date"); the solver controls stay at their HTML
    // defaults for the same reason as art-325.
    run: 'runCompute',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'cashFlows', (pp.cash_flows ?? []).map((cf) => String(cf.amount) + ', ' + String(cf.date ?? '')).join('\n'));
    },
  },
  'art-328-tvm-breakeven': {
    run: 'runCompute',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'fixedCosts', String(pp.fixed_costs ?? ''));
      setVal(sandbox, 'pricePerUnit', String(pp.price_per_unit ?? ''));
      setVal(sandbox, 'varCostPerUnit', String(pp.variable_cost_per_unit ?? ''));
      setVal(sandbox, 'currentUnits', pp.current_units === undefined ? '' : String(pp.current_units));
    },
  },
  'art-329-tvm-bond-duration': {
    run: 'runCompute',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'faceValue', String(pp.face_value ?? ''));
      setVal(sandbox, 'couponRatePct', String(pp.coupon_rate_pct ?? ''));
      setVal(sandbox, 'ytmPct', String(pp.ytm_pct ?? ''));
      setVal(sandbox, 'yearsToMaturity', String(pp.years_to_maturity ?? ''));
      setVal(sandbox, 'periodsPerYear', String(pp.periods_per_year ?? ''));
      setVal(sandbox, 'dayCount', pp.day_count_convention ?? '');
    },
  },
  'art-348-score-credit-model-quantized': {
    // The quantized scorer's input surface is the 10-element int8-normalized
    // vector; the page reads one #feat<i> control per element.
    run: 'runCompute',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      (pp.normalized_fixp16 ?? []).forEach((v, i) => {
        setVal(sandbox, 'feat' + i, String(v));
      });
    },
  },
  'art-361-camera-provenance-check': {
    // readPp rebuilds assertions in ITS own order (hash.data first, actions
    // second) from the two boolean selects plus digital_source_type; fixture 0
    // stores actions-first, which the form order cannot express.
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'manifest_digest', pp.manifest_digest ?? '');
      setVal(sandbox, 'claim_generator', pp.claim_generator ?? '');
      setVal(sandbox, 'claim_format', pp.claim?.format ?? '');
      setVal(sandbox, 'claim_instance_id', pp.claim?.instanceID ?? '');
      const labels = (pp.assertions ?? []).map((a) => a.label);
      setVal(sandbox, 'has_hard_binding', labels.includes('c2pa.hash.data') ? 'true' : 'false');
      setVal(sandbox, 'has_actions', labels.includes('c2pa.actions') ? 'true' : 'false');
      const action = (pp.assertions ?? []).find((a) => a.label === 'c2pa.actions');
      setVal(sandbox, 'digital_source_type', ((action?.actions ?? [])[0] ?? {}).digitalSourceType ?? '');
      setVal(sandbox, 'sig_present', String(pp.signature?.present ?? false));
      setVal(sandbox, 'sig_alg', pp.signature?.alg ?? '');
    },
  },
  'art-374-test-nav-error-materiality': {
    // getPP builds materiality_policy/affected_period only from non-blank
    // controls (fixture 0 carries neither) and reads the two NAV-per-share
    // controls as raw strings; the threshold/policy/period/shares controls
    // stay blank so those optional members stay absent.
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'fund_id', pp.fund_id ?? '');
      setVal(sandbox, 'valuation_date', pp.valuation_date ?? '');
      setVal(sandbox, 'erroneous_nav_per_share', pp.erroneous_nav_per_share === undefined || pp.erroneous_nav_per_share === null ? '' : String(pp.erroneous_nav_per_share));
      setVal(sandbox, 'corrected_nav_per_share', pp.corrected_nav_per_share === undefined || pp.corrected_nav_per_share === null ? '' : String(pp.corrected_nav_per_share));
    },
  },
  'art-373-recompute-fund-nav': {
    // getPP always emits the accruals member ({income,expense} parsed from the
    // two accruals textareas, [] each on blank) and reads shares_outstanding
    // as a raw control string; fixture 0 omits accruals and carries
    // shares_outstanding as a number, so the run-path preimage cannot equal
    // the golden (baselined). The two optional lineage-ref controls stay
    // blank: blank parses to null and contributes no pp member at all
    // (NAV-LIN-WIRE-1), byte-identical to the pre-lineage form shape.
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'fund_id', pp.fund_id ?? '');
      setVal(sandbox, 'valuation_date', pp.valuation_date ?? '');
      setVal(sandbox, 'base_currency', pp.base_currency ?? '');
      setVal(sandbox, 'holdings', pp.holdings === undefined ? '' : JSON.stringify(pp.holdings, null, 2));
      setVal(sandbox, 'liabilities', pp.liabilities === undefined ? '' : JSON.stringify(pp.liabilities, null, 2));
      setVal(sandbox, 'shares_outstanding', pp.shares_outstanding === undefined || pp.shares_outstanding === null ? '' : String(pp.shares_outstanding));
      setVal(sandbox, 'decimal_places', pp.rounding?.decimal_places === undefined || pp.rounding?.decimal_places === null ? '' : String(pp.rounding.decimal_places));
      setVal(sandbox, 'rounding_mode', pp.rounding?.mode ?? '');
    },
  },
  'art-375-compute-fund-expense-ratios': {
    // getPP emits average_net_assets as the raw control string while fixture 0
    // carries a number, so the run-path pp cannot equal the golden (baselined);
    // blank optional ids fold to null exactly as getPP does on an empty form.
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'fund_id', pp.fund_id ?? '');
      setVal(sandbox, 'period_start', pp.period_start ?? '');
      setVal(sandbox, 'period_end', pp.period_end ?? '');
      setVal(sandbox, 'average_net_assets', pp.average_net_assets === undefined || pp.average_net_assets === null ? '' : String(pp.average_net_assets));
      setVal(sandbox, 'gross_expense_components', pp.gross_expense_components === undefined ? '' : JSON.stringify(pp.gross_expense_components, null, 2));
      setVal(sandbox, 'waivers', pp.waivers === undefined ? '' : JSON.stringify(pp.waivers, null, 2));
      setVal(sandbox, 'decimal_places', pp.rounding?.decimal_places === undefined || pp.rounding?.decimal_places === null ? '' : String(pp.rounding.decimal_places));
      setVal(sandbox, 'rounding_mode', pp.rounding?.mode ?? '');
    },
  },
  'art-380-build-ai-workpaper-record': {
    // runWorkpaperRecord appends reviewer_identity_id/reviewer_ha_role as ''
    // (empty controls) and stamps result.generated_at from the wall clock
    // after computeWorkpaperRecord returns; fixture 0 omits both reviewer
    // keys, so the run-path pp cannot equal the golden (baselined).
    run: 'runWorkpaperRecord',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'receiptToolId', pp.receipt_tool_id ?? '');
      setVal(sandbox, 'receiptToolVersion', pp.receipt_tool_version ?? '');
      setVal(sandbox, 'receiptExecHash', pp.receipt_execution_hash ?? '');
      setVal(sandbox, 'receiptKernelDigest', pp.receipt_kernel_digest ?? '');
      setVal(sandbox, 'receiptGeneratedAt', pp.receipt_generated_at ?? '');
      setVal(sandbox, 'determinismClass', pp.determinism_class ?? '');
      setVal(sandbox, 'declaredConventions', pp.declared_conventions ?? '');
      setVal(sandbox, 'standardRef', pp.documentation_standard_ref ?? '');
      setVal(sandbox, 'engagementId', pp.engagement_id ?? '');
      setVal(sandbox, 'reportingPeriod', pp.reporting_period ?? '');
      setVal(sandbox, 'reviewerRole', pp.reviewer_role ?? '');
      setVal(sandbox, 'reviewerStatement', pp.reviewer_statement ?? '');
      setVal(sandbox, 'previousHash', pp.previous_workpaper_hash ?? '');
      setVal(sandbox, 'reviewerIdentityId', pp.reviewer_identity_id ?? '');
      setVal(sandbox, 'reviewerHaRole', pp.reviewer_ha_role ?? '');
    },
  },
  'art-397-lint-trace-cat-reports': {
    // runCompute builds one DEMO cat_event (event_type NEW_ORDER, firm
    // FIRM-1, symbol DEMO, side BUY) and hardcodes calendar_version and the
    // weekend days; fixture 0's event carries different members, so the
    // run-path pp cannot equal the golden (baselined). Holidays are a
    // comma-separated control; blank folds to [].
    run: 'runCompute',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'execTs', pp.execution_timestamp ?? '');
      setVal(sandbox, 'repTs', pp.report_timestamp ?? '');
      setVal(sandbox, 'holidays', Array.isArray(pp.calendar?.holidays) ? pp.calendar.holidays.join(',') : '');
      setVal(sandbox, 'hStart', pp.trading_hours?.start_minutes_utc === undefined ? '' : String(pp.trading_hours.start_minutes_utc));
      setVal(sandbox, 'hEnd', pp.trading_hours?.end_minutes_utc === undefined ? '' : String(pp.trading_hours.end_minutes_utc));
      setVal(sandbox, 'winMin', pp.report_window_minutes === undefined ? '' : String(pp.report_window_minutes));
      const ev = Array.isArray(pp.cat_events) ? pp.cat_events[0] : undefined;
      setVal(sandbox, 'catCat', ev?.event_category ?? '');
      setVal(sandbox, 'catTs', ev?.event_timestamp ?? '');
      setVal(sandbox, 'catQty', ev?.quantity === undefined ? '' : String(ev.quantity));
      setVal(sandbox, 'catStrike', ev?.strike_price === undefined ? '' : String(ev.strike_price));
    },
  },
  'art-398-lint-metro2-record': {
    // Checkboxes flip .checked (house rule); blank optional dofd folds to
    // undefined exactly as the wrapper's `value || undefined` does.
    run: 'runLint',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'accountType', pp.account_type ?? '');
      setVal(sandbox, 'dateOpened', pp.date_opened ?? '');
      setVal(sandbox, 'dateReported', pp.date_reported ?? '');
      setVal(sandbox, 'currentBalance', pp.current_balance === undefined || pp.current_balance === null ? '' : String(pp.current_balance));
      setVal(sandbox, 'amountPastDue', pp.amount_past_due === undefined || pp.amount_past_due === null ? '' : String(pp.amount_past_due));
      setVal(sandbox, 'accountStatus', pp.account_status ?? '');
      setVal(sandbox, 'paymentRating', pp.payment_rating ?? '');
      setVal(sandbox, 'dofd', pp.date_of_first_delinquency ?? '');
      sandbox.document.getElementById('hasJ1').checked = pp.has_j1_segment ?? false;
      sandbox.document.getElementById('hasJ2').checked = pp.has_j2_segment ?? false;
      sandbox.document.getElementById('hasK').checked = pp.has_k_segment ?? false;
    },
  },
  'art-402-validate-regf-call-frequency': {
    // The wrapper nests the calls JSON and the tz offset under pp.inputs;
    // JSON.parse(JSON.stringify(...)) round-trips fixture arrays exactly.
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'tzOffset', pp.inputs?.timezone_offset_minutes === undefined ? '' : String(pp.inputs.timezone_offset_minutes));
      setVal(sandbox, 'callsJson', pp.inputs?.calls === undefined ? '' : JSON.stringify(pp.inputs.calls, null, 2));
    },
  },
  'art-426-cecl-ecl-calculator': {
    // JSON textareas stay JSON; the three balance controls run through the
    // page's safe(value, 0) numeric parse, so they arrive as Strings.
    run: 'runCecl',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'methodSel', pp.method ?? '');
      setVal(sandbox, 'constantsVersion', pp.constants_version ?? '');
      setVal(sandbox, 'priorAllowance', pp.prior_allowance_balance_usd === undefined || pp.prior_allowance_balance_usd === null ? '' : String(pp.prior_allowance_balance_usd));
      setVal(sandbox, 'chargeOffs', pp.charge_offs_usd === undefined || pp.charge_offs_usd === null ? '' : String(pp.charge_offs_usd));
      setVal(sandbox, 'recoveries', pp.recoveries_usd === undefined || pp.recoveries_usd === null ? '' : String(pp.recoveries_usd));
      setVal(sandbox, 'forecastWeightsJson', pp.forecast_weights === undefined ? '' : JSON.stringify(pp.forecast_weights, null, 2));
      setVal(sandbox, 'segmentsJson', pp.segments === undefined ? '' : JSON.stringify(pp.segments, null, 2));
    },
  },
  'art-429-var-backtest-traffic-light': {
    // The page reads observation rows OUT of the DOM (readObservations over
    // #obsRows children, .obs-date/.obs-pnl/.obs-var cells), so the adapter
    // serves fixture rows through a getElementById override — the same list
    // a human builds with the add-row button.
    run: 'runBacktest',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const rows = (pp.observations ?? []).map((o) => ({
        querySelector(sel) {
          const v = sel === '.obs-date' ? o.date : sel === '.obs-pnl' ? o.pnl : o.var_estimate;
          return { value: String(v) };
        },
      }));
      const realGet = sandbox.document.getElementById.bind(sandbox.document);
      sandbox.document.getElementById = (sel) => (sel === 'obsRows' ? { children: rows } : realGet(sel));
    },
  },
  'art-431-fdic-assessment-rate-calculator': {
    // The page reads bracket rows OUT of the DOM (readBrackets over
    // #bracketRows children, .bkt-max/.bkt-rate cells), so the adapter serves
    // fixture rows through a getElementById override; '' max folds to null.
    run: 'runCalc',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'scheduleVersion', pp.rate_schedule_version ?? '');
      setVal(sandbox, 'totalScore', pp.total_score === undefined || pp.total_score === null ? '' : String(pp.total_score));
      setVal(sandbox, 'unsecuredAdj', pp.unsecured_debt_adjustment_bp === undefined || pp.unsecured_debt_adjustment_bp === null ? '' : String(pp.unsecured_debt_adjustment_bp));
      setVal(sandbox, 'brokeredAdj', pp.brokered_deposit_adjustment_bp === undefined || pp.brokered_deposit_adjustment_bp === null ? '' : String(pp.brokered_deposit_adjustment_bp));
      setVal(sandbox, 'rateFloor', pp.rate_floor_bp === undefined || pp.rate_floor_bp === null ? '' : String(pp.rate_floor_bp));
      setVal(sandbox, 'rateCap', pp.rate_cap_bp === undefined || pp.rate_cap_bp === null ? '' : String(pp.rate_cap_bp));
      setVal(sandbox, 'assessmentBase', pp.assessment_base_musd === undefined || pp.assessment_base_musd === null ? '' : String(pp.assessment_base_musd));
      const rows = (pp.rate_brackets ?? []).map((b) => ({
        querySelector(sel) {
          const v = sel === '.bkt-max' ? b.max_score : b.base_rate_bp;
          return { value: v === null || v === undefined ? '' : String(v) };
        },
      }));
      const realGet = sandbox.document.getElementById.bind(sandbox.document);
      sandbox.document.getElementById = (sel) => (sel === 'bracketRows' ? { children: rows } : realGet(sel));
    },
  },
  'art-432-call-report-rc-balance-sheet': {
    // readField runs every amount through safeNum, so String(...)-fed controls
    // arrive as the fixture's numbers; entity/period are raw control strings.
    run: 'runMapper',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'entityIdInput', pp.entity_id ?? '');
      setVal(sandbox, 'periodInput', pp.reporting_period ?? '');
      setVal(sandbox, 'tolInput', pp.rounding_tolerance_usd === undefined || pp.rounding_tolerance_usd === null ? '' : String(pp.rounding_tolerance_usd));
      for (const k of ['cash_and_due_from_usd', 'securities_htm_usd', 'securities_afs_usd', 'loans_and_leases_net_usd', 'bank_premises_usd', 'other_assets_usd', 'total_deposits_usd', 'borrowings_usd', 'other_liabilities_usd', 'common_stock_usd', 'surplus_usd', 'retained_earnings_usd', 'aoci_usd']) {
        setVal(sandbox, k, pp[k] === undefined || pp[k] === null ? '' : String(pp[k]));
      }
    },
  },
  'art-433-call-report-rcr-capital': {
    // tier1_capital_usd is read as a raw control string and the five
    // min/buffer pct readField defaults always emit; fixture-0 pp omits all
    // six members, so the run-path pp cannot equal the golden (baselined).
    run: 'runMapper',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'entityIdInput', pp.entity_id ?? '');
      setVal(sandbox, 'periodInput', pp.reporting_period ?? '');
      setVal(sandbox, 'constVerInput', pp.constants_version ?? '');
      sandbox.document.getElementById('isGsibInput').checked = pp.is_gsib ?? false;
      for (const k of ['cet1_capital_usd', 'additional_tier1_capital_usd', 'tier2_capital_usd', 'total_rwa_usd', 'total_leverage_exposure_usd']) {
        setVal(sandbox, k, pp[k] === undefined || pp[k] === null ? '' : String(pp[k]));
      }
    },
  },
  'art-434-call-report-edit-check-gate': {
    // The two schedule payloads stay JSON textareas; parseJsonSafe round-trips
    // the fixture objects exactly (canon is key-order-insensitive), tolerance
    // via safeNum.
    run: 'runGate',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'rcInput', pp.rc_output_payload === undefined ? '' : JSON.stringify(pp.rc_output_payload, null, 2));
      setVal(sandbox, 'rcrInput', pp.rcr_output_payload === undefined ? '' : JSON.stringify(pp.rcr_output_payload, null, 2));
      setVal(sandbox, 'tolInput', pp.rounding_tolerance_usd === undefined || pp.rounding_tolerance_usd === null ? '' : String(pp.rounding_tolerance_usd));
    },
  },
  'art-435-bhc-schedule-hc-balance-sheet': {
    // Same shape as the RC sibling: readField runs every amount through
    // safeNum, entity/period are raw control strings.
    run: 'runMapper',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'entityIdInput', pp.entity_id ?? '');
      setVal(sandbox, 'periodInput', pp.reporting_period ?? '');
      setVal(sandbox, 'tolInput', pp.rounding_tolerance_usd === undefined || pp.rounding_tolerance_usd === null ? '' : String(pp.rounding_tolerance_usd));
      for (const k of ['cash_and_due_from_usd', 'securities_htm_usd', 'securities_afs_usd', 'loans_and_leases_net_usd', 'bank_premises_usd', 'other_assets_usd', 'total_deposits_usd', 'borrowings_usd', 'other_liabilities_usd', 'common_stock_usd', 'surplus_usd', 'retained_earnings_usd', 'aoci_usd']) {
        setVal(sandbox, k, pp[k] === undefined || pp[k] === null ? '' : String(pp[k]));
      }
    },
  },
  'art-436-bhc-schedule-hcr-capital': {
    // All amounts run through readField's numeric parse; is_gsib flips
    // .checked; constants_version is a raw control string.
    run: 'runCalc',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'entityIdInput', pp.entity_id ?? '');
      setVal(sandbox, 'periodInput', pp.reporting_period ?? '');
      setVal(sandbox, 'constantsVersionInput', pp.constants_version ?? '');
      sandbox.document.getElementById('isGsibInput').checked = pp.is_gsib ?? false;
      for (const k of ['cet1_capital_usd', 'additional_tier1_capital_usd', 'tier2_capital_usd', 'total_rwa_usd', 'total_leverage_exposure_usd', 'eslr_buffer_pct']) {
        setVal(sandbox, k, pp[k] === undefined || pp[k] === null ? '' : String(pp[k]));
      }
    },
  },
  'art-439-y14-capital-worksheet-rollforward': {
    // Nested pp groups (beginning_balances/additions/deductions/
    // published_scenario/cross_check) map one-to-one onto scalar controls;
    // every fixture member has a control, so the preimage can equal golden.
    run: 'runRollforward',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const num = (v) => (v === undefined || v === null ? '' : String(v));
      setVal(sandbox, 'entityIdInput', pp.entity_id ?? '');
      setVal(sandbox, 'periodInput', pp.reporting_period ?? '');
      setVal(sandbox, 'constVerInput', pp.constants_version ?? '');
      setVal(sandbox, 'beg_cet1', num(pp.beginning_balances?.cet1));
      setVal(sandbox, 'beg_at1', num(pp.beginning_balances?.at1));
      setVal(sandbox, 'beg_t2', num(pp.beginning_balances?.t2));
      setVal(sandbox, 'add_cet1', num(pp.additions?.cet1));
      setVal(sandbox, 'add_at1', num(pp.additions?.at1));
      setVal(sandbox, 'add_t2', num(pp.additions?.t2));
      setVal(sandbox, 'ded_cet1', num(pp.deductions?.cet1));
      setVal(sandbox, 'ded_at1', num(pp.deductions?.at1));
      setVal(sandbox, 'ded_t2', num(pp.deductions?.t2));
      setVal(sandbox, 'scenarioName', pp.published_scenario?.name ?? '');
      setVal(sandbox, 'scenarioCitation', pp.published_scenario?.citation ?? '');
      setVal(sandbox, 'scen_cet1', num(pp.published_scenario?.cet1_adjustment_usd));
      setVal(sandbox, 'scen_at1', num(pp.published_scenario?.at1_adjustment_usd));
      setVal(sandbox, 'scen_t2', num(pp.published_scenario?.t2_adjustment_usd));
      setVal(sandbox, 'ref_total_capital', num(pp.cross_check?.reported_total_capital_usd));
      setVal(sandbox, 'tolerance', num(pp.cross_check?.tolerance_usd));
    },
  },
  'art-444-collateral-haircut-engine': {
    // Table rows (up to 4), exposure and collateral items (up to 3) map onto
    // scalar controls; the page has no exposure-maturity control, so that
    // field stays out of the run-path pp (baselined).
    run: 'runCombined',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const num = (v) => (v === undefined || v === null ? '' : String(v));
      setVal(sandbox, 'tblVer', pp.haircut_table_version ?? '');
      setVal(sandbox, 'nr', num(pp.holding_period_days));
      setVal(sandbox, 'fxh', num(pp.fx_haircut_pct));
      setVal(sandbox, 'expAmt', num(pp.exposure?.amount));
      setVal(sandbox, 'expCcy', pp.exposure?.currency ?? '');
      setVal(sandbox, 'expClass', pp.exposure?.asset_class ?? '');
      for (let i = 0; i < 4; i++) {
        const r = (pp.haircut_table ?? [])[i];
        setVal(sandbox, `t${i}cls`, r?.asset_class ?? '');
        setVal(sandbox, `t${i}bkt`, r?.maturity_bucket ?? '');
        setVal(sandbox, `t${i}h`, num(r?.haircut_pct));
      }
      for (let i = 0; i < 3; i++) {
        const it = (pp.collateral_items ?? [])[i];
        setVal(sandbox, `c${i}cls`, it?.asset_class ?? '');
        setVal(sandbox, `c${i}bkt`, it?.maturity_bucket ?? '');
        setVal(sandbox, `c${i}mv`, num(it?.market_value));
        setVal(sandbox, `c${i}ccy`, it?.currency ?? '');
        setVal(sandbox, `c${i}ov`, num(it?.haircut_override_pct));
        setVal(sandbox, `c${i}rc`, it?.override_reason_code ?? '');
      }
      // The renderer writes the item table body through querySelector
      // ('#itemTbl tbody'); the harness document returns null for it.
      const realQuery = sandbox.document.querySelector.bind(sandbox.document);
      sandbox.document.querySelector = (sel) => (sel === '#itemTbl tbody' ? { innerHTML: '' } : realQuery(sel));
    },
  },
  'art-446-counterparty-internal-limit-check': {
    // The page reads counterparty rows OUT of the DOM (#cpRows children: one
    // text input, one select, three number inputs), so the adapter serves
    // fixture rows through a getElementById override. The fixture rows'
    // counterparty_name has no row control and stays out of the run-path pp
    // (baselined).
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const rows = (pp.counterparties ?? []).map((c) => ({
        querySelector(sel) {
          if (sel === 'input[type="text"]') return { value: c.counterparty_id ?? '' };
          return { value: c.limit_type ?? '' };
        },
        querySelectorAll(sel) {
          const vals = sel === 'input[type="number"]'
            ? [c.approved_limit_musd, c.current_exposure_musd, c.warning_threshold_pct]
            : [];
          return vals.map((v) => ({ value: v === null || v === undefined ? '' : String(v) }));
        },
      }));
      const realGet = sandbox.document.getElementById.bind(sandbox.document);
      sandbox.document.getElementById = (sel) => (sel === 'cpRows' ? { children: rows } : realGet(sel));
    },
  },
  'art-447-securitization-risk-retention-check': {
    // Amounts run through safe(..., 0); the three attestation flags flip
    // .checked; jurisdiction/method are raw control strings.
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'jurisdiction', pp.jurisdiction ?? '');
      setVal(sandbox, 'method', pp.retention_method ?? '');
      setVal(sandbox, 'totalExposure', pp.total_securitized_exposure_musd === undefined || pp.total_securitized_exposure_musd === null ? '' : String(pp.total_securitized_exposure_musd));
      setVal(sandbox, 'retained', pp.retained_amount_musd === undefined || pp.retained_amount_musd === null ? '' : String(pp.retained_amount_musd));
      sandbox.document.getElementById('qrm').checked = pp.all_exposures_qrm_qualified ?? false;
      sandbox.document.getElementById('solePurpose').checked = pp.retainer_is_sole_purpose_entity ?? false;
      sandbox.document.getElementById('hedged').checked = pp.retained_interest_hedged_or_sold ?? false;
    },
  },
  'art-452-build-ai-training-data-lineage-record': {
    // Scalar controls; the comma list re-splits on the page, retention_months
    // goes in as a control string and the kernel canonicalizes it to a number.
    run: 'runLineageRecord',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'datasetId', pp.dataset_id ?? '');
      setVal(sandbox, 'datasetVersion', pp.dataset_version ?? '');
      setVal(sandbox, 'sourceDatasetIds', (pp.source_dataset_ids ?? []).join(', '));
      setVal(sandbox, 'collectionMethod', pp.collection_method ?? '');
      setVal(sandbox, 'governanceNotes', pp.governance_notes ?? '');
      setVal(sandbox, 'receiptToolId', pp.referenced_receipt_tool_id ?? '');
      setVal(sandbox, 'receiptToolVersion', pp.referenced_receipt_tool_version ?? '');
      setVal(sandbox, 'receiptExecHash', pp.referenced_receipt_execution_hash ?? '');
      setVal(sandbox, 'receiptKernelDigest', pp.referenced_receipt_kernel_digest ?? '');
      setVal(sandbox, 'prevHash', pp.sha256_prev_lineage_hash ?? '');
      setVal(sandbox, 'retentionMonths', pp.retention_months === undefined || pp.retention_months === null ? '' : String(pp.retention_months));
      setVal(sandbox, 'operatorId', pp.operator_id ?? '');
    },
  },
  'art-454-globe-jurisdictional-etr': {
    // The page form is a fixed 3-entity grid; the fixture carries exactly 3
    // entities. Amounts run through the page's n(), names through s(), the
    // three elections flip .checked.
    run: 'runEtr',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'jurisdictionName', pp.jurisdiction_name ?? '');
      setVal(sandbox, 'minimumRate', pp.minimum_rate === undefined || pp.minimum_rate === null ? '' : String(pp.minimum_rate));
      const rows = [['e1', pp.entities && pp.entities[0]], ['e2', pp.entities && pp.entities[1]], ['e3', pp.entities && pp.entities[2]]];
      for (const [pfx, e] of rows) {
        setVal(sandbox, pfx + 'Name', (e && e.entity_name) ?? '');
        setVal(sandbox, pfx + 'Income', !e || e.net_income_or_loss === undefined || e.net_income_or_loss === null ? '' : String(e.net_income_or_loss));
        setVal(sandbox, pfx + 'Taxes', !e || e.covered_taxes === undefined || e.covered_taxes === null ? '' : String(e.covered_taxes));
      }
      sandbox.document.getElementById('deMinimisElection').checked = pp.de_minimis_election ?? false;
      sandbox.document.getElementById('sbcElection').checked = pp.stock_based_comp_election ?? false;
      sandbox.document.getElementById('aggregateDtaElection').checked = pp.aggregate_deferred_tax_adjustment ?? false;
    },
  },
  'art-461-control-test-evidence-composer': {
    // Scalar controls plus two line-per-item textareas: sample ids (one per
    // line) and test results ("item_id,result" per line).
    run: 'runControlTest',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const num = (v) => (v === undefined || v === null ? '' : String(v));
      setVal(sandbox, 'controlId', pp.control_id ?? '');
      setVal(sandbox, 'populationHash', pp.population_hash ?? '');
      setVal(sandbox, 'reportingPeriod', pp.reporting_period ?? '');
      setVal(sandbox, 'testerId', pp.tester_id ?? '');
      setVal(sandbox, 'tolerableExceptionCount', num(pp.tolerable_exception_count));
      setVal(sandbox, 'sampleIds', (pp.sample ?? []).map((x) => x.item_id).join('\n'));
      setVal(sandbox, 'testResults', (pp.test_results ?? []).map((r) => `${r.item_id},${r.result}`).join('\n'));
    },
  },
  'art-465-workpaper-bundle-composer': {
    // runCompose() reads the kernel-artifact and exception rows OUT of the DOM
    // (#artList .row-art, #excList .row-exc), so the adapter serves fixture
    // rows through querySelectorAll; the three role blocks are scalar controls.
    run: 'runCompose',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const str = (v) => (v === undefined || v === null ? '' : String(v));
      setVal(sandbox, 'procId', pp.procedure_id ?? '');
      setVal(sandbox, 'popHash', pp.population_hash ?? '');
      setVal(sandbox, 'prepRole', pp.preparer?.role ?? '');
      setVal(sandbox, 'prepStmt', pp.preparer?.statement ?? '');
      setVal(sandbox, 'revRole', pp.reviewer?.role ?? '');
      setVal(sandbox, 'revStmt', pp.reviewer?.statement ?? '');
      setVal(sandbox, 'partRole', pp.partner?.role ?? '');
      setVal(sandbox, 'partStmt', pp.partner?.statement ?? '');
      const artRows = (pp.kernel_artifacts ?? []).map((a) => ({
        querySelector: (sel) => ({ value: str(sel === '.a-tid' ? a.tool_id : a.execution_hash) }),
      }));
      const excRows = (pp.exceptions ?? []).map((e) => ({
        querySelector: (sel) => ({ value: str({ '.e-item': e.item_id, '.e-reason': e.reason_code, '.e-disp': e.disposition, '.e-role': e.disposed_by_role }[sel]) }),
      }));
      const realQuerySelectorAll = sandbox.document.querySelectorAll.bind(sandbox.document);
      sandbox.document.querySelectorAll = (sel) => {
        if (sel === '#artList .row-art') return artRows;
        if (sel === '#excList .row-exc') return excRows;
        return realQuerySelectorAll(sel);
      };
    },
  },
  'art-470-lookback-completeness-reconciler': {
    // runCheck() reads the period rows OUT of the DOM (#periodRows children:
    // one text input (label), three number inputs (source/extract/dedup
    // counts), one true/false select), so the adapter serves fixture periods
    // through synthetic rows — the same table a human builds per period.
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const rows = (pp.periods ?? []).map((p) => ({
        querySelector(sel) {
          const v = sel === 'input[type="text"]' ? p.period_label
            : sel === 'select' ? String(!!p.snapshot_available)
            : '';
          return { value: v === null || v === undefined ? '' : String(v) };
        },
        querySelectorAll(sel) {
          const vals = sel === 'input[type="number"]'
            ? [p.source_record_count, p.extract_record_count, p.dedup_record_count]
            : [];
          return vals.map((v) => ({ value: v === null || v === undefined ? '' : String(v) }));
        },
      }));
      const realGet = sandbox.document.getElementById.bind(sandbox.document);
      sandbox.document.getElementById = (sel) => (sel === 'periodRows' ? { children: rows } : realGet(sel));
    },
  },
  'art-474-validate-mt700-lc-fields': {
    // Every MT700 field is its own g() control; the fixture field map keys
    // one-to-one onto element ids, as_of_date lands in #asOf.
    run: 'runKernel',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const f = pp.fields ?? {};
      const map = { f20: 'field_20', f40a: 'field_40A', f31c: 'field_31C', f31d_date: 'field_31D_date', f31d_place: 'field_31D_place', f32b: 'field_32B', f41_bank: 'field_41_bank', f41_by: 'field_41_by', f42: 'field_42', f43p: 'field_43P', f43t: 'field_43T', f44a: 'field_44A', f44b: 'field_44B', f44c: 'field_44C', f45a: 'field_45A', f46a: 'field_46A', f48: 'field_48', f49: 'field_49', f50: 'field_50', f59: 'field_59' };
      for (const [id, key] of Object.entries(map)) setVal(sandbox, id, f[key] === undefined || f[key] === null ? '' : String(f[key]));
      setVal(sandbox, 'asOf', pp.as_of_date ?? '');
    },
  },
  'art-475-cfpb-1071-coverage-check': {
    // runCheck() reads the SBLAR record rows OUT of the DOM (#recRows
    // children: texts[0] = record id, texts[1] = comma list of present field
    // names rendered as {field: 'supplied'}), so the adapter serves fixture
    // records through synthetic rows; year counts run through safe(...).
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'reqFields', (pp.required_sblar_fields ?? []).join(','));
      setVal(sandbox, 'year1', pp.originations_year1_count === undefined || pp.originations_year1_count === null ? '' : String(pp.originations_year1_count));
      setVal(sandbox, 'year2', pp.originations_year2_count === undefined || pp.originations_year2_count === null ? '' : String(pp.originations_year2_count));
      const rows = (pp.sblar_records ?? []).map((r) => ({
        querySelectorAll(sel) {
          const vals = sel === 'input[type="text"]'
            ? [r.record_id ?? '', Object.keys(r.fields ?? {}).join(',')]
            : [];
          return vals.map((v) => ({ value: String(v) }));
        },
      }));
      const realGet = sandbox.document.getElementById.bind(sandbox.document);
      sandbox.document.getElementById = (sel) => (sel === 'recRows' ? { children: rows } : realGet(sel));
    },
  },
  'art-477-intraday-liquidity-monitoring': {
    // runCheck() reads three row groups OUT of the DOM (#txRows/#oblRows/
    // #srcRows children carry txrow<N>/oblrow<N>/srcrow<N> ids and the wrapper
    // then reads per-row inputs by global element id), so the adapter serves
    // fixture rows through synthetic children and id shims.
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const shim = (v) => ({ value: v === null || v === undefined ? '' : String(v) });
      const byId = {};
      const txRows = (pp.transactions ?? []).map((t, i) => {
        const m = i + 1;
        byId['txid' + m] = shim(t.tx_id);
        byId['txtime' + m] = shim(t.time_hhmm);
        byId['txflow' + m] = shim(t.flow_type);
        byId['txamt' + m] = shim(t.amount_musd);
        return { id: 'txrow' + m };
      });
      const oblRows = (pp.time_specific_obligations ?? []).map((o, i) => {
        const m = i + 1;
        byId['oblid' + m] = shim(o.obligation_id);
        byId['obldue' + m] = shim(o.due_time_hhmm);
        byId['oblsettled' + m] = shim(o.settled_time_hhmm);
        byId['oblamt' + m] = shim(o.amount_musd);
        return { id: 'oblrow' + m };
      });
      const srcRows = (pp.available_intraday_sources ?? []).map((s, i) => {
        const m = i + 1;
        byId['srcid' + m] = shim(s.source_id);
        byId['srcamt' + m] = shim(s.amount_musd);
        return { id: 'srcrow' + m };
      });
      setVal(sandbox, 'sodAvail', pp.start_of_day_available_musd === undefined || pp.start_of_day_available_musd === null ? '' : String(pp.start_of_day_available_musd));
      const realGet = sandbox.document.getElementById.bind(sandbox.document);
      sandbox.document.getElementById = (sel) => {
        if (byId[sel]) return byId[sel];
        if (sel === 'txRows') return { children: txRows };
        if (sel === 'oblRows') return { children: oblRows };
        if (sel === 'srcRows') return { children: srcRows };
        return realGet(sel);
      };
    },
  },
  'art-478-analyze-dc-vs-lc-cost-benefit': {
    // Flat scalar form; every fixture member is one g() control and the page
    // parses numerics itself.
    run: 'runKernel',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const map = { invoiceVal: 'invoiceValueUSD', sellerRisk: 'sellerCountryRisk', buyerRisk: 'buyerCountryRisk', buyerRel: 'buyerRelationship', paymentDays: 'paymentTermDays', goodsStatus: 'goodsStatus', lcType: 'lcType', lcIssuePct: 'lcIssuancePctPerQuarter', lcAdvisingFee: 'lcAdvisingFeeUSD', lcConfirmPct: 'lcConfirmationPctPerQuarter', lcNegotiatePct: 'lcNegotiationPct', lcAmendFee: 'lcAmendmentFeeUSD', lcAmendCount: 'lcExpectedAmendments', dcType: 'dcType', dcCollectPct: 'dcCollectingCommissionPct', dcRemitFee: 'dcRemittingFeeUSD', dcProtestFee: 'dcProtestFeeUSD', dcNonPayProb: 'dcNonPaymentProbabilityPct' };
      for (const [id, key] of Object.entries(map)) setVal(sandbox, id, pp[key] === undefined || pp[key] === null ? '' : String(pp[key]));
    },
  },
  'art-479-compare-receivables-finance-economics': {
    // Flat scalar form; every g() control is one fixture member except
    // forfaiting_commitment_fee_pct, which the page form does not carry (the
    // run wrapper's pp omits it, so leg 2 diverges from the fixture golden —
    // WARN-baselined, form-subset class).
    run: 'runKernel',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const map = { fv: 'invoice_value', tenor: 'tenor_days', cur: 'currency', obligor: 'obligor_quality', numDeb: 'num_debtors', forfDisc: 'forfaiting_discount_rate_pct', forfArr: 'forfaiting_arrangement_fee_pct', factAdv: 'factoring_advance_rate_pct', factSvc: 'factoring_service_fee_pct', factFin: 'factoring_finance_charge_pct', nrAdv: 'nr_factoring_advance_rate_pct', nrSvc: 'nr_factoring_service_fee_pct', nrFin: 'nr_factoring_finance_charge_pct', idAdv: 'id_advance_rate_pct', idDisc: 'id_discount_charge_pct', idSvc: 'id_service_fee_pct' };
      for (const [id, key] of Object.entries(map)) setVal(sandbox, id, pp[key] === undefined || pp[key] === null ? '' : String(pp[key]));
    },
  },
  'art-480-rdarr-aggregation-recompute': {
    // base currency + reported figure are scalars, two policy checkboxes flip
    // .checked, netting key is a select, and hierarchy/extract are JSON
    // textareas; rounding is hardcoded on the page ({decimal_places: 2, mode:
    // 'half_up'}), which fixture 0's aggregation_policy matches.
    run: 'runKernel',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'baseCur', pp.base_currency ?? '');
      setVal(sandbox, 'reportedFigure', pp.reported_figure === undefined || pp.reported_figure === null ? '' : String(pp.reported_figure));
      const pol = pp.aggregation_policy ?? {};
      sandbox.document.getElementById('excludeFlagged').checked = pol.exclude_flagged ?? false;
      sandbox.document.getElementById('nettingEnabled').checked = pol.netting?.enabled ?? false;
      setVal(sandbox, 'nettingBy', pol.netting?.by ?? '');
      setVal(sandbox, 'hierarchyJson', JSON.stringify(pp.hierarchy ?? [], null, 2));
      setVal(sandbox, 'extractJson', JSON.stringify(pp.extract ?? [], null, 2));
    },
  },
  'art-483-emir-break-ageing': {
    // Three JSON textareas with '[]'/'{}' fallbacks on the page; the wrapper
    // JSON.parses exactly what the adapter stringifies.
    run: 'runKernel',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'currentBreaks', JSON.stringify(pp.current_break_set ?? [], null, 2));
      setVal(sandbox, 'priorBreaks', JSON.stringify(pp.prior_sealed_break_set ?? [], null, 2));
      setVal(sandbox, 'policyInput', JSON.stringify(pp.policy ?? {}, null, 2));
    },
  },
  'art-486-cscf-control-applicability': {
    // Two scalar selects plus three JSON textareas (array/array/object); the
    // wrapper's generatedAt stamp never enters the hash preimage.
    run: 'runKernel',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'archType', pp.architecture_type ?? '');
      setVal(sandbox, 'cscfVer', pp.cscf_version ?? '');
      setVal(sandbox, 'componentInv', JSON.stringify(pp.component_inventory ?? [], null, 2));
      setVal(sandbox, 'matrix', JSON.stringify(pp.control_matrix ?? [], null, 2));
      setVal(sandbox, 'implStatus', JSON.stringify(pp.implementation_status ?? {}, null, 2));
    },
  },
  'art-487-assessor-independence-check': {
    // Route/architecture are scalar selects, six certification/identity sets
    // are JSON textareas, and the two dates land as plain strings.
    run: 'runKernel',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'archType', pp.architecture_type ?? '');
      setVal(sandbox, 'route', pp.assessment_route ?? '');
      setVal(sandbox, 'permittedRoutes', JSON.stringify(pp.permitted_routes ?? [], null, 2));
      setVal(sandbox, 'requiredCerts', JSON.stringify(pp.required_certifications ?? [], null, 2));
      setVal(sandbox, 'claimedCerts', JSON.stringify(pp.claimed_assessor_certifications ?? [], null, 2));
      setVal(sandbox, 'identitySet', JSON.stringify(pp.identity_set ?? [], null, 2));
      setVal(sandbox, 'implementerIds', JSON.stringify(pp.implementer_person_ids ?? [], null, 2));
      setVal(sandbox, 'assessorIds', JSON.stringify(pp.assessor_person_ids ?? [], null, 2));
      setVal(sandbox, 'assessDate', pp.assessment_date ?? '');
      setVal(sandbox, 'deadline', pp.attestation_deadline ?? '');
    },
  },
  'art-488-model-replication-diff': {
    // The page splits model_spec/tolerance into per-field controls: version
    // and date go through s() (empty string -> null), intercept through
    // safe(v, 0), tolerances through safe(v, null) with '' -> null, and the
    // coefficient map + records are JSON textareas.
    run: 'runReplication',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const spec = pp.model_spec ?? {};
      const tol = pp.tolerance ?? {};
      setVal(sandbox, 'specVersion', spec.version ?? '');
      setVal(sandbox, 'specAsOf', spec.as_of_date ?? '');
      setVal(sandbox, 'transform', spec.transform ?? '');
      setVal(sandbox, 'intercept', spec.intercept === undefined || spec.intercept === null ? '' : String(spec.intercept));
      setVal(sandbox, 'absTolerance', tol.abs_tolerance === undefined || tol.abs_tolerance === null ? '' : String(tol.abs_tolerance));
      setVal(sandbox, 'relTolerance', tol.rel_tolerance === undefined || tol.rel_tolerance === null ? '' : String(tol.rel_tolerance));
      setVal(sandbox, 'coefficients', JSON.stringify(spec.coefficients ?? {}, null, 2));
      setVal(sandbox, 'records', JSON.stringify(pp.records ?? [], null, 2));
    },
  },
  'art-489-model-test-battery': {
    // Same safe()-family encoding as art-488: threshold fields are '' -> null
    // numeric controls, dates go through s(), and the four bin groups are
    // JSON textareas the wrapper nests into discrimination/stability/backtest.
    run: 'runBattery',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const th = pp.thresholds ?? {};
      setVal(sandbox, 'asOfDate', pp.as_of_date ?? '');
      setVal(sandbox, 'thresholdVersion', pp.threshold_version ?? '');
      setVal(sandbox, 'giniMin', th.gini_min === undefined || th.gini_min === null ? '' : String(th.gini_min));
      setVal(sandbox, 'ksMin', th.ks_min === undefined || th.ks_min === null ? '' : String(th.ks_min));
      setVal(sandbox, 'psiMax', th.psi_max === undefined || th.psi_max === null ? '' : String(th.psi_max));
      setVal(sandbox, 'csiMax', th.csi_max === undefined || th.csi_max === null ? '' : String(th.csi_max));
      setVal(sandbox, 'calMax', th.calibration_max_diff === undefined || th.calibration_max_diff === null ? '' : String(th.calibration_max_diff));
      setVal(sandbox, 'scoredOutcomes', JSON.stringify(pp.discrimination?.scored_outcomes ?? [], null, 2));
      setVal(sandbox, 'populationBins', JSON.stringify(pp.stability?.population_bins ?? [], null, 2));
      setVal(sandbox, 'characteristicBins', JSON.stringify(pp.stability?.characteristic_bins ?? [], null, 2));
      setVal(sandbox, 'backtestBins', JSON.stringify(pp.backtest?.bins ?? [], null, 2));
    },
  },
  'art-490-fatca-crs-submission-check': {
    // Suppressed codes arrive as a comma list the page re-splits; rules and
    // records are plain JSON textareas (no fallback on the page), the rest
    // are scalar strings.
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'suppressedCodes', (pp.suppressed_rule_codes ?? []).join(','));
      setVal(sandbox, 'rulesJson', JSON.stringify(pp.mandatory_element_rules ?? [], null, 2));
      setVal(sandbox, 'recordsJson', JSON.stringify(pp.records ?? [], null, 2));
      setVal(sandbox, 'submissionId', pp.submission_id ?? '');
      setVal(sandbox, 'schemaVersion', pp.schema_version ?? '');
      setVal(sandbox, 'certPeriod', pp.certification_period ?? '');
    },
  },
  'art-491-ro-remediation-closure': {
    // Two JSON textareas (notifications, remediation records) plus three
    // scalar date/period strings; the wrapper assembles pp directly.
    run: 'runTrack',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'notificationsJson', JSON.stringify(pp.notifications ?? [], null, 2));
      setVal(sandbox, 'remediationJson', JSON.stringify(pp.remediation_records ?? [], null, 2));
      setVal(sandbox, 'certPeriod', pp.certification_period ?? '');
      setVal(sandbox, 'cutoffAt', pp.cutoff_at ?? '');
      setVal(sandbox, 'evaluatedAt', pp.evaluated_at ?? '');
    },
  },
  'art-496-l1-continuous-fee-runway': {
    // buildPolicyParameters() reads eight numeric controls through fieldNum:
    // empty -> key absent, numbers -> Number(raw). Fixture 0 omits
    // horizon_months, so the adapter leaves that control empty to keep the pp
    // key set identical; as_of is a numeric epoch, not a date string.
    run: 'runRunwayModel',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const map = { validatorCount: 'validator_count', feeRate: 'fee_rate_avax_per_validator_month', feeGrowthPct: 'fee_growth_rate_annual_pct', infraCostAnnual: 'infra_cost_annual', currentBalance: 'current_balance', asOf: 'as_of', targetRunwayMonths: 'target_runway_months', horizonMonths: 'horizon_months' };
      for (const [id, key] of Object.entries(map)) setVal(sandbox, id, pp[key] === undefined || pp[key] === null ? '' : String(pp[key]));
    },
  },
  'art-498-reward-flow-related-party': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'rulesetVersion', pp.ruleset_version ?? '');
      setVal(sandbox, 'issuerRef', pp.issuer_ref ?? '');
      setVal(sandbox, 'issuerParentRef', pp.issuer_ultimate_parent_ref ?? '');
      setVal(sandbox, 'periodRef', pp.period_ref ?? '');
      setVal(sandbox, 'asOf', pp.as_of ?? '');
      setVal(sandbox, 'currency', pp.currency ?? '');
      setVal(sandbox, 'materialityThreshold', pp.materiality_threshold === undefined || pp.materiality_threshold === null ? '' : String(pp.materiality_threshold));
      setVal(sandbox, 'consortiumRefs', (pp.consortium_member_refs ?? []).join(','));
      // The two struct controls are CSV-line textareas, not JSON: ownership rows
      // are entity,parent[,member] and recipient rows are recipient,entity,amount.
      const ownLines = (pp.ownership_map ?? []).map((r) => `${r.entity_ref ?? ''},${r.ultimate_parent_ref ?? ''}${r.consortium_member ? ',member' : ''}`);
      setVal(sandbox, 'ownershipMap', ownLines.join('\n'));
      const recLines = (pp.recipients ?? []).map((r) => `${r.recipient_ref ?? ''},${r.entity_ref ?? ''},${r.reward_amount ?? ''}`);
      setVal(sandbox, 'recipients', recLines.join('\n'));
    },
  },
  'art-502-bind-attested-subject': {
    run: 'runBind',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'producerInputs', pp.producer_inputs === undefined ? '' : JSON.stringify(pp.producer_inputs, null, 2));
      setVal(sandbox, 'inputsDigest', pp.inputs_digest ?? '');
      setVal(sandbox, 'trToolId', pp.tool_ref?.tool_id ?? '');
      setVal(sandbox, 'trToolVersion', pp.tool_ref?.tool_version ?? '');
      setVal(sandbox, 'trEntry', pp.tool_ref?.entry ?? '');
      setVal(sandbox, 'trManifestDigest', pp.tool_ref?.manifest_digest ?? '');
      setVal(sandbox, 'afContentType', pp.artifact?.content_type ?? '');
      setVal(sandbox, 'afContentDigest', pp.artifact?.content_digest ?? '');
    },
  },
  'art-503-build-dual-control-certification': {
    run: 'runCertification',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'regimeLabel', pp.regime_label ?? '');
      setVal(sandbox, 'certRef', pp.certification_ref ?? '');
      setVal(sandbox, 'subjectHash', pp.subject_hash ?? '');
      setVal(sandbox, 'subjectClass', pp.subject_class ?? '');
      setVal(sandbox, 'requiredRole', pp.required_role ?? '');
      setVal(sandbox, 'asOfDate', pp.as_of_date ?? '');
      setVal(sandbox, 'thresholdN', pp.threshold_n === undefined || pp.threshold_n === null ? '' : String(pp.threshold_n));
      setVal(sandbox, 'preparedBy', pp.prepared_by === undefined ? '' : JSON.stringify(pp.prepared_by, null, 2));
      setVal(sandbox, 'signatoryRecords', pp.signatory_records === undefined ? '' : JSON.stringify(pp.signatory_records, null, 2));
    },
  },
  'art-504-classify-carf-reportable': {
    run: 'runClassify',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'jurisdiction', pp.reporting_jurisdiction ?? '');
      setVal(sandbox, 'schemaVersion', pp.schema_version ?? '');
      setVal(sandbox, 'period', pp.reporting_period ?? '');
      setVal(sandbox, 'judgmentOwner', pp.judgment_owner_role ?? '');
      setVal(sandbox, 'residences', (pp.reportable_residence_jurisdictions ?? []).join(','));
      setVal(sandbox, 'classes', (pp.reportable_transaction_classes ?? []).join(','));
      setVal(sandbox, 'rulesJson', JSON.stringify(pp.due_diligence_rules ?? [], null, 2));
      setVal(sandbox, 'suppressed', (pp.suppressed_rule_codes ?? []).join(','));
      setVal(sandbox, 'recordsJson', JSON.stringify(pp.records ?? [], null, 2));
    },
  },
  'art-505-dispose-carf-status-message': {
    run: 'runDispose',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'submissionRef', pp.submission_ref ?? '');
      setVal(sandbox, 'jurisdiction', pp.reporting_jurisdiction ?? '');
      setVal(sandbox, 'schemaVersion', pp.schema_version ?? '');
      setVal(sandbox, 'cycleRef', pp.cycle_ref ?? '');
      sandbox.document.getElementById('returnDeclared').checked = pp.status_message_return_declared ?? false;
      setVal(sandbox, 'returnChannel', pp.status_message_channel ?? '');
      setVal(sandbox, 'suppressed', (pp.suppressed_error_codes ?? []).join(','));
      setVal(sandbox, 'statusJson', JSON.stringify(pp.status_message ?? {}, null, 2));
      setVal(sandbox, 'recordsJson', JSON.stringify(pp.submitted_records ?? [], null, 2));
      setVal(sandbox, 'dispJson', JSON.stringify(pp.dispositions ?? [], null, 2));
      setVal(sandbox, 'priorJson', JSON.stringify(pp.prior_dispositions ?? [], null, 2));
    },
  },
  'art-506-classify-t1-posttrade-timing': {
    run: 'runClassify',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'tradeRef', pp.trade_ref ?? '');
      setVal(sandbox, 'targetCycle', pp.target_cycle ?? '');
      setVal(sandbox, 'baselineCycle', pp.baseline_cycle ?? '');
      setVal(sandbox, 'tzOffset', pp.time_zone_offset_minutes === undefined || pp.time_zone_offset_minutes === null ? '' : String(pp.time_zone_offset_minutes));
      setVal(sandbox, 'atRisk', pp.at_risk_margin_seconds === undefined || pp.at_risk_margin_seconds === null ? '' : String(pp.at_risk_margin_seconds));
      setVal(sandbox, 'tradeTs', pp.trade_timestamp ?? '');
      setVal(sandbox, 'venueCutoff', pp.venue_cutoff ?? '');
      setVal(sandbox, 'stepsJson', JSON.stringify(pp.steps ?? [], null, 2));
    },
  },
  'art-507-determine-deposit-insurance-coverage': {
    run: 'runDetermination',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'institutionRef', pp.institution_ref ?? '');
      setVal(sandbox, 'asOfDate', pp.as_of_date ?? '');
      setVal(sandbox, 'currency', pp.currency ?? '');
      setVal(sandbox, 'smdia', pp.smdia === undefined || pp.smdia === null ? '' : String(pp.smdia));
      setVal(sandbox, 'minorUnitScale', pp.minor_unit_scale === undefined || pp.minor_unit_scale === null ? '' : String(pp.minor_unit_scale));
      setVal(sandbox, 'declaredCount', pp.declared_deposit_account_count === undefined || pp.declared_deposit_account_count === null ? '' : String(pp.declared_deposit_account_count));
      setVal(sandbox, 'certAssertion', pp.certification_assertion === undefined ? '' : JSON.stringify(pp.certification_assertion, null, 2));
      setVal(sandbox, 'accountRecords', pp.account_records === undefined ? '' : JSON.stringify(pp.account_records, null, 2));
    },
  },
  'art-509-recompute-payment-waterfall': {
    run: 'runWaterfall',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'periodLabel', pp.period_label ?? '');
      setVal(sandbox, 'dealRef', pp.deal_ref ?? '');
      setVal(sandbox, 'currency', pp.currency ?? '');
      const lr = pp.ladder_ref ?? {};
      setVal(sandbox, 'ladderDoc', lr.document_ref ?? '');
      setVal(sandbox, 'ladderSection', lr.section_ref ?? '');
      setVal(sandbox, 'ladderVersion', `${lr.version ?? ''}|${lr.dated ?? ''}`);
      setVal(sandbox, 'fundsJson', pp.available_funds === undefined ? '' : JSON.stringify(pp.available_funds, null, 2));
      setVal(sandbox, 'ladderJson', pp.priority_ladder === undefined ? '' : JSON.stringify(pp.priority_ladder, null, 2));
      setVal(sandbox, 'testsJson', pp.tests === undefined ? '' : JSON.stringify(pp.tests, null, 2));
      setVal(sandbox, 'assertedJson', pp.asserted_allocations === undefined ? '' : JSON.stringify(pp.asserted_allocations, null, 2));
    },
  },
  'art-510-build-art5-diligence-evidence': {
    run: 'runRecord',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'positionRef', pp.position_ref ?? '');
      setVal(sandbox, 'dealRef', pp.deal_ref ?? '');
      setVal(sandbox, 'investorRef', pp.investor_ref ?? '');
      const per = pp.period ?? {};
      setVal(sandbox, 'periodLabel', per.label ?? '');
      setVal(sandbox, 'periodStart', per.start_date ?? '');
      setVal(sandbox, 'periodEnd', per.end_date ?? '');
      setVal(sandbox, 'dutiesJson', pp.duty_declarations === undefined ? '' : JSON.stringify(pp.duty_declarations, null, 2));
      setVal(sandbox, 'recordsJson', pp.accountability_records === undefined ? '' : JSON.stringify(pp.accountability_records, null, 2));
    },
  },
  'art-512-check-mica-reserve-disclosure': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'issuer_id', pp.issuer_id ?? '');
      setVal(sandbox, 'disclosure_ref', pp.disclosure_ref ?? '');
      setVal(sandbox, 'rules_version', pp.rules_version ?? '');
      setVal(sandbox, 'as_of', pp.as_of ?? '');
      setVal(sandbox, 'token_type', pp.token_type ?? '');
      setVal(sandbox, 'tokens_in_circulation', pp.tokens_in_circulation ?? '');
      setVal(sandbox, 'reserve_components', pp.reserve_components === undefined ? '' : JSON.stringify(pp.reserve_components, null, 2));
      const rules = pp.declared_rules ?? {};
      setVal(sandbox, 'eligible_asset_classes', (rules.eligible_asset_classes ?? []).join(','));
      setVal(sandbox, 'acceptable_custodian_types', (rules.acceptable_custodian_types ?? []).join(','));
      setVal(sandbox, 'concentration_limits', rules.concentration_limits === undefined ? '' : JSON.stringify(rules.concentration_limits, null, 2));
      setVal(sandbox, 'cadence_days', rules.cadence_days === undefined || rules.cadence_days === null ? '' : String(rules.cadence_days));
      setVal(sandbox, 'min_segregated_pct', rules.min_segregated_pct === undefined || rules.min_segregated_pct === null ? '' : String(rules.min_segregated_pct));
      setVal(sandbox, 'disclosure_dates', (pp.disclosure_dates ?? []).join(','));
      setVal(sandbox, 'window_start', pp.window_start ?? '');
      setVal(sandbox, 'window_end', pp.window_end ?? '');
      setVal(sandbox, 'decimal_places', pp.rounding?.decimal_places === undefined || pp.rounding?.decimal_places === null ? '' : String(pp.rounding.decimal_places));
      setVal(sandbox, 'rounding_mode', pp.rounding?.mode ?? '');
    },
  },
  'art-513-public-money-settlement-receipt': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'paymentRef', pp.payment_ref ?? '');
      setVal(sandbox, 'payerClass', pp.payer_class ?? '');
      setVal(sandbox, 'declaredRevenueCode', pp.declared_revenue_code ?? '');
      setVal(sandbox, 'revenueCodeTable', (pp.revenue_code_table ?? []).map((r) => [r.code, r.ministry].join('|')).join('\n'));
      setVal(sandbox, 'treasuryAccount', pp.treasury_account_credited ?? '');
      setVal(sandbox, 'currency', pp.currency ?? '');
      setVal(sandbox, 'amountCollected', pp.amount_collected === undefined || pp.amount_collected === null ? '' : String(pp.amount_collected));
      setVal(sandbox, 'amountCredited', pp.amount_credited === undefined || pp.amount_credited === null ? '' : String(pp.amount_credited));
      setVal(sandbox, 'fees', (pp.fees ?? []).map((f) => [f.type, f.amount].join('|')).join('\n'));
      setVal(sandbox, 'rails', (pp.rails ?? []).map((r) => [r.rail, r.settlement_ref, r.declared_finality_basis, r.settled].join('|')).join('\n'));
      setVal(sandbox, 'reconciliationWindow', pp.reconciliation_window ?? '');
      setVal(sandbox, 'asOf', pp.as_of ?? '');
    },
  },
  'art-514-conditional-relief-collateral-receipt': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const cs = pp.condition_set ?? {};
      setVal(sandbox, 'reliefRegime', pp.relief_regime ?? '');
      setVal(sandbox, 'reliedOnVersion', pp.relied_on_version ?? '');
      setVal(sandbox, 'conditionSetVersion', cs.version ?? '');
      setVal(sandbox, 'conditions', (cs.conditions ?? []).map((c) => [c.condition_id, c.description, c.evidence_status].join('|')).join('\n'));
      setVal(sandbox, 'assetClass', pp.asset_class ?? '');
      setVal(sandbox, 'issuerPermittedStatus', pp.issuer_permitted_status === undefined || pp.issuer_permitted_status === null ? '' : String(pp.issuer_permitted_status));
      setVal(sandbox, 'declaredValuation', pp.declared_valuation === undefined || pp.declared_valuation === null ? '' : String(pp.declared_valuation));
      setVal(sandbox, 'declaredHaircutPct', pp.declared_haircut_pct === undefined || pp.declared_haircut_pct === null ? '' : String(pp.declared_haircut_pct));
      setVal(sandbox, 'reportingCadence', pp.declared_reporting_cadence ?? '');
      setVal(sandbox, 'lastReportRef', pp.last_report_ref ?? '');
      setVal(sandbox, 'positionSize', pp.position_size === undefined || pp.position_size === null ? '' : String(pp.position_size));
      setVal(sandbox, 'chargeTable', (pp.capital_charge_table ?? []).map((r) => [r.asset_class, r.charge_pct].join('|')).join('\n'));
      setVal(sandbox, 'revocationChargePct', pp.revocation_charge_pct === undefined || pp.revocation_charge_pct === null ? '' : String(pp.revocation_charge_pct));
      setVal(sandbox, 'revocationEligible', pp.revocation_eligible_without_relief === undefined || pp.revocation_eligible_without_relief === null ? '' : String(pp.revocation_eligible_without_relief));
      setVal(sandbox, 'asOf', pp.as_of ?? '');
    },
  },
  'art-515-build-allocation-decision-receipt': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'obligation_ref', pp.obligation_ref ?? '');
      setVal(sandbox, 'as_of', pp.as_of ?? '');
      setVal(sandbox, 'obligation_amount', pp.obligation_amount === undefined || pp.obligation_amount === null ? '' : String(pp.obligation_amount));
      setVal(sandbox, 'eligibility_schedule_ref', pp.eligibility_schedule_ref ?? '');
      setVal(sandbox, 'inventory_ref', pp.inventory_ref ?? '');
      setVal(sandbox, 'haircut_table_version', pp.haircut_table_version ?? '');
      setVal(sandbox, 'objective', pp.objective ?? '');
      setVal(sandbox, 'eligibility_schedule', pp.eligibility_schedule === undefined ? '' : JSON.stringify(pp.eligibility_schedule, null, 2));
      setVal(sandbox, 'inventory_snapshot', pp.inventory_snapshot === undefined ? '' : JSON.stringify(pp.inventory_snapshot, null, 2));
      setVal(sandbox, 'allocation_chosen', pp.allocation_chosen === undefined ? '' : JSON.stringify(pp.allocation_chosen, null, 2));
      const rd = pp.rounding ?? {};
      setVal(sandbox, 'decimal_places', rd.decimal_places === undefined || rd.decimal_places === null ? '' : String(rd.decimal_places));
      setVal(sandbox, 'rounding_mode', rd.mode ?? '');
    },
  },
  'art-517-audit-trail-completeness': {
    // runCheck gates its pp assembly on the #mechanism select: sequence_number
    // members (seqStart/seqEnd/seqObserved), hash_chain (chainLinks) or
    // control_total (periods) — the adapter fills the fixture mechanism's own
    // branch controls; the other branch textareas are set but not read.
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'mechanism', pp.continuity_mechanism ?? 'sequence_number');
      setVal(sandbox, 'winStart', pp.window_start ?? '');
      setVal(sandbox, 'winEnd', pp.window_end ?? '');
      setVal(sandbox, 'retDeclared', pp.declared_retention_period_days === undefined || pp.declared_retention_period_days === null ? '' : String(pp.declared_retention_period_days));
      setVal(sandbox, 'retRequired', pp.required_retention_period_days === undefined || pp.required_retention_period_days === null ? '' : String(pp.required_retention_period_days));
      setVal(sandbox, 'seqStart', pp.sequence_start === undefined || pp.sequence_start === null ? '' : String(pp.sequence_start));
      setVal(sandbox, 'seqEnd', pp.sequence_end === undefined || pp.sequence_end === null ? '' : String(pp.sequence_end));
      setVal(sandbox, 'seqObserved', pp.observed_sequence_numbers === undefined ? '' : JSON.stringify(pp.observed_sequence_numbers));
      setVal(sandbox, 'chainLinks', pp.chain_links === undefined ? '' : JSON.stringify(pp.chain_links, null, 2));
      setVal(sandbox, 'periods', pp.periods === undefined ? '' : JSON.stringify(pp.periods, null, 2));
      setVal(sandbox, 'eventCounts', pp.observed_event_counts_by_type === undefined ? '{}' : JSON.stringify(pp.observed_event_counts_by_type));
      setVal(sandbox, 'gapCandidates', pp.gap_candidates === undefined ? '[]' : JSON.stringify(pp.gap_candidates));
    },
  },
  'art-518-bulk-disbursement-integrity': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const act = pp.authorized_control_total ?? {};
      setVal(sandbox, 'runRef', pp.run_reference ?? '');
      setVal(sandbox, 'asOf', pp.as_of ?? '');
      setVal(sandbox, 'currency', pp.currency ?? '');
      setVal(sandbox, 'authCount', act.payee_count === undefined || act.payee_count === null ? '' : String(act.payee_count));
      setVal(sandbox, 'authTotal', act.total_minor_units === undefined || act.total_minor_units === null ? '' : String(act.total_minor_units));
      setVal(sandbox, 'perPayeeLimit', pp.per_payee_limit_minor_units === undefined || pp.per_payee_limit_minor_units === null ? '' : String(pp.per_payee_limit_minor_units));
      setVal(sandbox, 'perRunLimit', pp.per_run_limit_minor_units === undefined || pp.per_run_limit_minor_units === null ? '' : String(pp.per_run_limit_minor_units));
      setVal(sandbox, 'recordsJson', pp.payee_records === undefined ? '' : JSON.stringify(pp.payee_records, null, 2));
      setVal(sandbox, 'exclusionsJson', pp.declared_exclusions === undefined ? '' : JSON.stringify(pp.declared_exclusions, null, 2));
      setVal(sandbox, 'priorJson', pp.prior_run_payee_refs === undefined ? '' : JSON.stringify(pp.prior_run_payee_refs, null, 2));
      setVal(sandbox, 'dupKeyScheme', pp.duplicate_key_commitment_scheme ?? '');
    },
  },
  'art-519-payment-data-migration-completeness': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'migId', pp.migration_id ?? '');
      setVal(sandbox, 'asOf', pp.as_of ?? '');
      setVal(sandbox, 'currency', pp.currency ?? '');
      setVal(sandbox, 'tolerance', pp.reconciliation_tolerance_minor_units === undefined || pp.reconciliation_tolerance_minor_units === null ? '' : String(pp.reconciliation_tolerance_minor_units));
      setVal(sandbox, 'partitionsJson', pp.partitions === undefined ? '[]' : JSON.stringify(pp.partitions));
      setVal(sandbox, 'rulesJson', pp.declared_transformation_rules === undefined ? '[]' : JSON.stringify(pp.declared_transformation_rules));
      setVal(sandbox, 'observedJson', pp.observed_changed_fields === undefined ? '[]' : JSON.stringify(pp.observed_changed_fields));
    },
  },
  'art-521-settlement-asset-backing-invariant': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const n = (v) => (v === undefined || v === null ? '' : String(v));
      setVal(sandbox, 'asOf', pp.as_of ?? '');
      setVal(sandbox, 'backingModel', pp.backing_model ?? '');
      setVal(sandbox, 'circulation', n(pp.value_in_circulation_minor_units));
      setVal(sandbox, 'ratioBps', n(pp.backing_ratio_bps));
      setVal(sandbox, 'idleBps', n(pp.idle_cost_bps));
      setVal(sandbox, 'crossCost', n(pp.cost_per_crossing_minor_units));
      setVal(sandbox, 'buffersJson', pp.buffers === undefined ? '[]' : JSON.stringify(pp.buffers));
      setVal(sandbox, 'movementsJson', pp.movements === undefined ? '[]' : JSON.stringify(pp.movements));
    },
  },
  'art-528-cross-ccp-pqd-comparator': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const th = pp.threshold ?? {};
      setVal(sandbox, 'ccpA', pp.entity_a?.ccp ?? '');
      setVal(sandbox, 'divA', pp.entity_a?.division ?? '');
      setVal(sandbox, 'ccpB', pp.entity_b?.ccp ?? '');
      setVal(sandbox, 'divB', pp.entity_b?.division ?? '');
      setVal(sandbox, 'fieldsJson', pp.fields === undefined ? '[]' : JSON.stringify(pp.fields));
      setVal(sandbox, 'thFieldId', th.field_id ?? '');
      setVal(sandbox, 'thOperator', th.operator ?? '');
      setVal(sandbox, 'thValuePct', th.value_pct_of_default_fund === undefined || th.value_pct_of_default_fund === null ? '' : String(th.value_pct_of_default_fund));
    },
  },
  'art-520-operator-exit-data-portability': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const esc = pp.escrow_arrangements ?? {};
      setVal(sandbox, 'asOf', pp.as_of ?? '');
      setVal(sandbox, 'contractualOperator', pp.contractual_operator === undefined || pp.contractual_operator === null ? '' : String(pp.contractual_operator));
      setVal(sandbox, 'categoriesJson', pp.data_categories === undefined ? '' : JSON.stringify(pp.data_categories, null, 2));
      setVal(sandbox, 'componentsJson', pp.declared_components === undefined ? '' : JSON.stringify(pp.declared_components, null, 2));
      setVal(sandbox, 'dependenciesJson', pp.dependencies === undefined ? '' : JSON.stringify(pp.dependencies, null, 2));
      setVal(sandbox, 'escrowExists', esc.exists === undefined || esc.exists === null ? '' : String(esc.exists));
      setVal(sandbox, 'escrowDescription', esc.description ?? '');
      setVal(sandbox, 'noticePeriod', pp.notice_period_days === undefined || pp.notice_period_days === null ? '' : String(pp.notice_period_days));
      setVal(sandbox, 'transitionTerms', pp.transition_assistance_terms ?? '');
    },
  },
  'art-524-source-arrival-freshness-register': {
    // The page reads source rows OUT of the DOM (#sourceRows .source-row with
    // .f-id/.f-exp/.f-thr/.f-obs inputs), so the adapter serves the fixture
    // expected_sources/observed_arrivals through querySelectorAll — the same
    // rows a human builds with addSourceRow (art-619 class).
    run: 'runRegisterCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'referenceAsOf', pp.reference_as_of === undefined || pp.reference_as_of === null ? '' : String(pp.reference_as_of));
      const arrivedById = new Map((pp.observed_arrivals ?? []).map((o) => [o.source_id, o]));
      const row = (e) => ({
        querySelector(sel) {
          const o = arrivedById.get(e.source_id);
          const v = sel === '.f-id' ? e.source_id
            : sel === '.f-exp' ? e.expected_as_of
            : sel === '.f-thr' ? e.freshness_threshold_hours
            : (o && o.arrived ? o.observed_as_of : '');
          return { value: v === undefined || v === null ? '' : String(v) };
        },
      });
      const rows = (pp.expected_sources ?? []).map(row);
      const realQuerySelectorAll = sandbox.document.querySelectorAll.bind(sandbox.document);
      sandbox.document.querySelectorAll = (sel) => {
        if (sel === '#sourceRows .source-row') return rows;
        return realQuerySelectorAll(sel);
      };
    },
  },
  'art-525-nway-balance-closure-check': {
    run: 'runClosure',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'measureInput', pp.measure_label ?? '');
      setVal(sandbox, 'authInput', pp.authoritative_system_id ?? '');
      setVal(sandbox, 'systemsInput', pp.systems === undefined ? '' : JSON.stringify(pp.systems, null, 2));
      setVal(sandbox, 'diffsInput', pp.declared_differences === undefined ? '' : JSON.stringify(pp.declared_differences, null, 2));
      setVal(sandbox, 'tolInput', pp.closure_tolerance_minor === undefined || pp.closure_tolerance_minor === null ? '' : String(pp.closure_tolerance_minor));
    },
  },
  'art-526-report-gl-reconciliation': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'asOf', pp.as_of ?? '');
      setVal(sandbox, 'currency', pp.currency ?? '');
      setVal(sandbox, 'apxVersion', pp.appendix_schedule_version ?? '');
      setVal(sandbox, 'apxSource', pp.appendix_schedule_source ?? '');
      setVal(sandbox, 'reportCadence', pp.reporting_cadence ?? '');
      setVal(sandbox, 'scheduleCadence', pp.schedule_cadence ?? '');
      setVal(sandbox, 'glClosed', pp.gl_closed === undefined || pp.gl_closed === null ? '' : String(pp.gl_closed));
      setVal(sandbox, 'glAsOf', pp.gl_as_of === undefined || pp.gl_as_of === null ? '' : String(pp.gl_as_of));
      setVal(sandbox, 'tolDefault', pp.tolerance_minor_units === undefined || pp.tolerance_minor_units === null ? '' : String(pp.tolerance_minor_units));
      setVal(sandbox, 'accountsJson', pp.accounts === undefined ? '' : JSON.stringify(pp.accounts, null, 2));
    },
  },
  'art-530-default-fund-cover2-sizing': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'asOf', pp.as_of ?? '');
      setVal(sandbox, 'fundSize', pp.fund_size_minor_units === undefined || pp.fund_size_minor_units === null ? '' : String(pp.fund_size_minor_units));
      setVal(sandbox, 'membersJson', JSON.stringify(pp.members ?? [], null, 2));
      setVal(sandbox, 'scenariosJson', JSON.stringify(pp.stress_scenarios ?? [], null, 2));
    },
  },
  'art-532-client-porting-check': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'clientRef', pp.client_ref ?? '');
      setVal(sandbox, 'backupMember', pp.backup_member_id ?? '');
      setVal(sandbox, 'consentStatus', pp.backup_member_consent_status ?? '');
      setVal(sandbox, 'defaultEventAt', pp.default_event_at ?? '');
      setVal(sandbox, 'evaluatedAt', pp.evaluated_at ?? '');
      setVal(sandbox, 'windowHours', pp.porting_window_hours === undefined || pp.porting_window_hours === null ? '' : String(pp.porting_window_hours));
      setVal(sandbox, 'positionsJson', JSON.stringify(pp.positions ?? [], null, 2));
      setVal(sandbox, 'collateralJson', JSON.stringify(pp.collateral ?? [], null, 2));
    },
  },
  'art-533-mra-remediation-closure-register': {
    run: 'runRegister',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'registerId', pp.register_id ?? '');
      setVal(sandbox, 'evaluatedAt', pp.evaluated_at ?? '');
      setVal(sandbox, 'graceDays', pp.overdue_grace_days === undefined || pp.overdue_grace_days === null ? '' : String(pp.overdue_grace_days));
      setVal(sandbox, 'commitmentScheme', pp.issue_id_commitment_scheme ?? '');
      setVal(sandbox, 'issuesJson', JSON.stringify(pp.issues ?? [], null, 2));
      setVal(sandbox, 'remediationJson', JSON.stringify(pp.remediation_status ?? [], null, 2));
    },
  },
  'art-534-aml-lookback-disposition-rollup': {
    run: 'runRollup',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'lbIdInput', pp.lookback_id ?? '');
      setVal(sandbox, 'closeDateInput', pp.lookback_close_date ?? '');
      setVal(sandbox, 'asOfInput', pp.as_of ?? '');
      setVal(sandbox, 'popInput', pp.population_size === undefined || pp.population_size === null ? '' : String(pp.population_size));
      setVal(sandbox, 'framePopInput', pp.sample_frame_population_size === undefined || pp.sample_frame_population_size === null ? '' : String(pp.sample_frame_population_size));
      setVal(sandbox, 'frameSizeInput', pp.sample_frame_size === undefined || pp.sample_frame_size === null ? '' : String(pp.sample_frame_size));
      setVal(sandbox, 'itemsInput', JSON.stringify(pp.sampled_items ?? [], null, 2));
    },
  },
  'art-535-fdic370-output-file-validator': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'asOf', pp.as_of_date ?? '');
      setVal(sandbox, 'instRef', pp.institution_ref ?? '');
      setVal(sandbox, 'rowsJson', JSON.stringify(pp.file_records ?? [], null, 2));
      setVal(sandbox, 'art507Json', pp.art507_result === undefined || pp.art507_result === null ? '' : JSON.stringify(pp.art507_result, null, 2));
    },
  },
  'art-536-reg-w-affiliate-transaction-tester': {
    // runRegWCheck() reads transaction rows OUT of the DOM (#txnRows .txn-row
    // with .f-aff/.f-txnid/.f-type/.f-amt/.f-coll inputs and the .f-mkt
    // checkbox), so the adapter serves fixture transactions through
    // querySelectorAll — the same table a human builds with addTxnRow
    // (art-619 class).
    run: 'runRegWCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'policyVintage', pp.policy_vintage ?? '');
      setVal(sandbox, 'capitalBase', pp.capital_base === undefined || pp.capital_base === null ? '' : String(pp.capital_base));
      setVal(sandbox, 'singleLimitPct', pp.single_affiliate_limit_pct === undefined || pp.single_affiliate_limit_pct === null ? '' : String(pp.single_affiliate_limit_pct));
      setVal(sandbox, 'aggregateLimitPct', pp.aggregate_affiliate_limit_pct === undefined || pp.aggregate_affiliate_limit_pct === null ? '' : String(pp.aggregate_affiliate_limit_pct));
      setVal(sandbox, 'collateralPct', pp.collateral_coverage_required_pct === undefined || pp.collateral_coverage_required_pct === null ? '' : String(pp.collateral_coverage_required_pct));
      const rows = (pp.transactions ?? []).map((t) => ({
        querySelector(sel) {
          if (sel === '.f-aff') return { value: t.affiliate_id ?? '' };
          if (sel === '.f-txnid') return { value: t.transaction_id ?? '' };
          if (sel === '.f-type') return { value: t.transaction_type ?? '' };
          if (sel === '.f-amt') return { value: t.amount === undefined || t.amount === null ? '' : String(t.amount) };
          if (sel === '.f-coll') return { value: t.collateral_value === undefined || t.collateral_value === null ? '' : String(t.collateral_value) };
          return { value: '', checked: Boolean(t.market_terms_substantially_same) };
        },
      }));
      const realQuerySelectorAll = sandbox.document.querySelectorAll.bind(sandbox.document);
      sandbox.document.querySelectorAll = (sel) => {
        if (sel === '#txnRows .txn-row') return rows;
        return realQuerySelectorAll(sel);
      };
    },
  },
  'art-537-qfc-recordkeeping-file-validator': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'asOf', pp.as_of_date ?? '');
      setVal(sandbox, 'instRef', pp.institution_ref ?? '');
      setVal(sandbox, 'rowsJson', JSON.stringify(pp.file_records ?? [], null, 2));
      setVal(sandbox, 'controlJson', pp.control_totals === undefined || pp.control_totals === null ? '' : JSON.stringify(pp.control_totals, null, 2));
    },
  },
  'art-539-asset-liability-coverage': {
    // runCoverageCheck() reads asset/liability rows OUT of the DOM
    // (#assetRows/#liabilityRows .source-row with .f-class/.f-amt inputs), so
    // the adapter serves fixture rows through querySelectorAll — the same
    // tables a human builds with addAssetRow/addLiabilityRow (art-619 class).
    run: 'runCoverageCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const row = (r) => ({
        querySelector(sel) {
          const v = sel === '.f-class' ? (r.asset_class ?? r.liability_class) : r.amount_musd;
          return { value: v === undefined || v === null ? '' : String(v) };
        },
      });
      const assetRows = (pp.assets ?? []).map(row);
      const liabRows = (pp.liabilities ?? []).map(row);
      const realQuerySelectorAll = sandbox.document.querySelectorAll.bind(sandbox.document);
      sandbox.document.querySelectorAll = (sel) => {
        if (sel === '#assetRows .source-row') return assetRows;
        if (sel === '#liabilityRows .source-row') return liabRows;
        return realQuerySelectorAll(sel);
      };
    },
  },
  'art-543-csdr-penalty-recompute': {
    run: 'runRecompute',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'recomputeId', pp.recompute_id ?? '');
      setVal(sandbox, 'rateTableVersion', pp.rate_table_version ?? '');
      setVal(sandbox, 'failsJson', JSON.stringify(pp.open_fails ?? [], null, 2));
    },
  },
  'art-549-g20-corridor-cost-gap': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'targetYear', pp.target_year === undefined || pp.target_year === null ? '' : String(pp.target_year));
      setVal(sandbox, 'asOf', pp.as_of ?? '');
      setVal(sandbox, 'sendCountry', pp.corridor_pair?.send_country ?? '');
      setVal(sandbox, 'receiveCountry', pp.corridor_pair?.receive_country ?? '');
      setVal(sandbox, 'observedBps', pp.observed_cost_bps === undefined || pp.observed_cost_bps === null ? '' : String(pp.observed_cost_bps));
      setVal(sandbox, 'basketBasis', pp.send_amount_basis ?? '');
    },
  },
  // WEBMCP-WIRE-ART620-809-1: the SOLVENCY chain's verify-only MST inclusion
  // checker, newly direct-eligible (render cure: renderResults is now the page's
  // zero-arg painter reading _lastArtifact; the two export helpers carry their
  // download inline so the render probe elects exactly one painter). Fixture 0
  // round-trips through the page's own controls: root/leaf/max-balance scalars
  // plus the proof path rows the page reads OUT of the DOM (#pathBody tr with
  // .side/.shash/.ssum - the art-619 class). The page's note constants use
  // hyphens where the kernel/fixture goldens use em-dashes, so the re-hashed
  // preimage cannot equal the golden on either leg; those mismatches are
  // baselined with a measured reason (down-only ratchet).
  'art-620-summa-mst-inclusion-checker': {
    run: 'run',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'rootHash', pp.root?.hash ?? '');
      setVal(sandbox, 'rootSum', pp.root?.sum === undefined || pp.root?.sum === null ? '' : String(pp.root.sum));
      setVal(sandbox, 'leafId', pp.proof?.leaf?.id ?? '');
      setVal(sandbox, 'leafBalance', pp.proof?.leaf?.balance === undefined || pp.proof?.leaf?.balance === null ? '' : String(pp.proof.leaf.balance));
      setVal(sandbox, 'maxBalance', pp.max_balance === undefined || pp.max_balance === null ? '' : String(pp.max_balance));
      const rows = (pp.proof?.path ?? []).map((s) => ({
        querySelector(sel) {
          const v = sel === '.side' ? s.side : sel === '.shash' ? s.sibling_hash : s.sibling_sum;
          return { value: v === undefined || v === null ? '' : String(v) };
        },
      }));
      const realQuerySelectorAll = sandbox.document.querySelectorAll.bind(sandbox.document);
      sandbox.document.querySelectorAll = (sel) => {
        if (sel === '#pathBody tr') return rows;
        return realQuerySelectorAll(sel);
      };
    },
  },
  // WEBMCP-FN-SHAPE-LEG-7F-1-RESUME-1: leg 7F repoints (art-550/563/568/569/570/
  // 571/573/574/575/576). Fixture-0 policy_parameters are {} on all ten pages, so
  // every prefill lands the empty-form defaults; each mapping follows that page's
  // own run-wrapper pp assembly for future fixtures. Checkbox (.checked) and
  // post-pp controls stay at their HTML defaults.
  'art-550-reg-e-remittance-disclosure-check': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'asOf', pp.as_of ?? '');
      setVal(sandbox, 'sendCents', pp.send_amount_cents === undefined || pp.send_amount_cents === null ? '' : String(pp.send_amount_cents));
      setVal(sandbox, 'feesCents', pp.total_fees_disclosed_cents === undefined || pp.total_fees_disclosed_cents === null ? '' : String(pp.total_fees_disclosed_cents));
      setVal(sandbox, 'rateE6', pp.exchange_rate_disclosed_e6 === undefined || pp.exchange_rate_disclosed_e6 === null ? '' : String(pp.exchange_rate_disclosed_e6));
      setVal(sandbox, 'recipCents', pp.amount_recipient_disclosed_cents === undefined || pp.amount_recipient_disclosed_cents === null ? '' : String(pp.amount_recipient_disclosed_cents));
    },
  },
  'art-563-mt9xx-camt-statement-migration-mapper': {
    run: 'runMap',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'msgText', pp.message_text ?? '');
      setVal(sandbox, 'declaredType', pp.declared_mt_type ?? '');
      setVal(sandbox, 'targetOverride', pp.target ?? '');
    },
  },
  'art-568-securitization-trustee-report-recompute': {
    run: 'runWaterfall',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'dealRef', pp.deal_ref ?? '');
      setVal(sandbox, 'periodLabel', pp.period_label ?? '');
      setVal(sandbox, 'currency', pp.currency ?? '');
      setVal(sandbox, 'indDoc', pp.indenture_ref?.document_ref ?? '');
      setVal(sandbox, 'indSection', pp.indenture_ref?.section_ref ?? '');
      setVal(sandbox, 'indVersion', (pp.indenture_ref?.version ?? '') + '|' + (pp.indenture_ref?.dated ?? ''));
      setVal(sandbox, 'collectionsJson', JSON.stringify(pp.period_collections ?? [], null, 2));
      setVal(sandbox, 'tiersJson', JSON.stringify(pp.tiers ?? [], null, 2));
    },
  },
  'art-569-muni-arbitrage-spending-exception-checker': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'expJson', JSON.stringify(pp.expenditure_schedule ?? [], null, 2));
      setVal(sandbox, 'deMinimis', pp.de_minimis_minor === undefined || pp.de_minimis_minor === null ? '' : String(pp.de_minimis_minor));
      setVal(sandbox, 'electedException', pp.elected_exception ?? '');
      setVal(sandbox, 'issueDate', pp.issue_date ?? '');
      setVal(sandbox, 'asOfDate', pp.as_of_date ?? '');
      setVal(sandbox, 'grossProceeds', pp.gross_proceeds_minor === undefined || pp.gross_proceeds_minor === null ? '' : String(pp.gross_proceeds_minor));
      setVal(sandbox, 'reasonableRetainage', pp.reasonable_retainage === undefined || pp.reasonable_retainage === null ? '' : String(pp.reasonable_retainage));
    },
  },
  'art-570-ucp600-document-examination-assembler': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'draftsJson', JSON.stringify(pp.documents?.drafts ?? [], null, 2));
      setVal(sandbox, 'bankHolidays', JSON.stringify(pp.bank_holidays ?? [], null, 2));
      setVal(sandbox, 'lcAmount', pp.lc?.amount_minor === undefined || pp.lc?.amount_minor === null ? '' : String(pp.lc?.amount_minor));
      setVal(sandbox, 'lcAmountAbout', pp.lc?.amount_tolerance_about === undefined || pp.lc?.amount_tolerance_about === null ? '' : String(pp.lc?.amount_tolerance_about));
      setVal(sandbox, 'lcQtyValue', pp.lc?.quantity?.value === undefined || pp.lc?.quantity?.value === null ? '' : String(pp.lc?.quantity?.value));
      setVal(sandbox, 'lcQtyUnit', pp.lc?.quantity?.unit ?? '');
      setVal(sandbox, 'lcQtyAbout', pp.lc?.quantity?.tolerance_about === undefined || pp.lc?.quantity?.tolerance_about === null ? '' : String(pp.lc?.quantity?.tolerance_about));
      setVal(sandbox, 'lcExpiry', pp.lc?.expiry_date ?? '');
      setVal(sandbox, 'lcLatestShip', pp.lc?.latest_shipment_date ?? '');
      setVal(sandbox, 'lcPresentPeriod', pp.lc?.presentation_period_days === undefined || pp.lc?.presentation_period_days === null ? '' : String(pp.lc?.presentation_period_days));
      setVal(sandbox, 'lcPortLoad', pp.lc?.named_ports?.loading ?? '');
      setVal(sandbox, 'lcPortDisch', pp.lc?.named_ports?.discharge ?? '');
      setVal(sandbox, 'lcInsReq', pp.lc?.insurance_required === undefined || pp.lc?.insurance_required === null ? '' : String(pp.lc?.insurance_required));
      setVal(sandbox, 'lcMinInsPct', pp.lc?.min_insurance_pct_of_cif === undefined || pp.lc?.min_insurance_pct_of_cif === null ? '' : String(pp.lc?.min_insurance_pct_of_cif));
      setVal(sandbox, 'lcTenor', pp.lc?.tenor_requirement === undefined || pp.lc?.tenor_requirement === null ? '' : JSON.stringify(pp.lc.tenor_requirement));
      setVal(sandbox, 'presentDate', pp.presentation_date ?? '');
      setVal(sandbox, 'examDate', pp.examination_date ?? '');
      setVal(sandbox, 'invAmount', pp.documents?.invoice?.amount_minor === undefined || pp.documents?.invoice?.amount_minor === null ? '' : String(pp.documents?.invoice?.amount_minor));
      setVal(sandbox, 'invQtyValue', pp.documents?.invoice?.quantity?.value === undefined || pp.documents?.invoice?.quantity?.value === null ? '' : String(pp.documents?.invoice?.quantity?.value));
      setVal(sandbox, 'invGoods', pp.documents?.invoice?.goods_description ?? '');
      setVal(sandbox, 'invDate', pp.documents?.invoice?.invoice_date ?? '');
      setVal(sandbox, 'tdShipDate', pp.documents?.transport_doc?.shipment_date ?? '');
      setVal(sandbox, 'tdPortLoad', pp.documents?.transport_doc?.port_of_loading ?? '');
      setVal(sandbox, 'tdPortDisch', pp.documents?.transport_doc?.port_of_discharge ?? '');
      setVal(sandbox, 'insAmount', pp.documents?.insurance?.amount_minor === undefined || pp.documents?.insurance?.amount_minor === null ? '' : String(pp.documents?.insurance?.amount_minor));
      setVal(sandbox, 'insCif', pp.documents?.insurance?.cif_cip_value_minor === undefined || pp.documents?.insurance?.cif_cip_value_minor === null ? '' : String(pp.documents?.insurance?.cif_cip_value_minor));
      setVal(sandbox, 'insEffDate', pp.documents?.insurance?.effective_date ?? '');
      setVal(sandbox, 'conformsTransport', pp.goods_description_conforms?.invoice_vs_transport === undefined || pp.goods_description_conforms?.invoice_vs_transport === null ? '' : String(pp.goods_description_conforms?.invoice_vs_transport));
      setVal(sandbox, 'conformsInsurance', pp.goods_description_conforms?.invoice_vs_insurance === undefined || pp.goods_description_conforms?.invoice_vs_insurance === null ? '' : String(pp.goods_description_conforms?.invoice_vs_insurance));
    },
  },
  'art-571-lease-schedule-recompute-asc842-ifrs16': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'paymentsJson', JSON.stringify(pp.payment_schedule ?? [], null, 2));
      setVal(sandbox, 'discRate', pp.discount_rate_annual === undefined || pp.discount_rate_annual === null ? '' : String(pp.discount_rate_annual));
      setVal(sandbox, 'timing', pp.timing ?? '');
      setVal(sandbox, 'commDate', pp.lease_term?.commencement_date ?? '');
      setVal(sandbox, 'endDate', pp.lease_term?.end_date ?? '');
      setVal(sandbox, 'idc', pp.initial_direct_costs_minor === undefined || pp.initial_direct_costs_minor === null ? '' : String(pp.initial_direct_costs_minor));
      setVal(sandbox, 'incentives', pp.lease_incentives_minor === undefined || pp.lease_incentives_minor === null ? '' : String(pp.lease_incentives_minor));
      setVal(sandbox, 'ownership', pp.classification_inputs?.ownership_transfers === undefined || pp.classification_inputs?.ownership_transfers === null ? '' : String(pp.classification_inputs?.ownership_transfers));
      setVal(sandbox, 'purchOpt', pp.classification_inputs?.purchase_option_reasonably_certain === undefined || pp.classification_inputs?.purchase_option_reasonably_certain === null ? '' : String(pp.classification_inputs?.purchase_option_reasonably_certain));
      setVal(sandbox, 'special', pp.classification_inputs?.specialized_asset === undefined || pp.classification_inputs?.specialized_asset === null ? '' : String(pp.classification_inputs?.specialized_asset));
      setVal(sandbox, 'majorInput', pp.classification_inputs?.economic_life_years === undefined || pp.classification_inputs?.economic_life_years === null ? String(pp.classification_inputs?.major_part_declared ?? '') : String(pp.classification_inputs.economic_life_years));
      setVal(sandbox, 'substInput', pp.classification_inputs?.fair_value_minor === undefined || pp.classification_inputs?.fair_value_minor === null ? String(pp.classification_inputs?.substantially_all_declared ?? '') : String(pp.classification_inputs.fair_value_minor));
      setVal(sandbox, 'compareRegime', pp.compare_regime ?? '');
      setVal(sandbox, 'diffTol', pp.diff_tolerance_minor === undefined || pp.diff_tolerance_minor === null ? '' : String(pp.diff_tolerance_minor));
    },
  },
  'art-573-section16b-short-swing-profit-recompute': {
    run: 'runSec16bRecompute',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'transactionsJson', JSON.stringify(pp.transactions ?? [], null, 2));
      setVal(sandbox, 'insiderRef', pp.insider_ref ?? '');
      setVal(sandbox, 'issuerRef', pp.issuer_ref ?? '');
      setVal(sandbox, 'currency', pp.currency ?? '');
      setVal(sandbox, 'officerOrDirector', pp.insider_status?.officer_or_director === undefined || pp.insider_status?.officer_or_director === null ? '' : String(pp.insider_status?.officer_or_director));
      setVal(sandbox, 'tenPctOwner', pp.insider_status?.ten_pct_owner === undefined || pp.insider_status?.ten_pct_owner === null ? '' : String(pp.insider_status?.ten_pct_owner));
      setVal(sandbox, 'foreignPrivateIssuer', pp.insider_status?.foreign_private_issuer === undefined || pp.insider_status?.foreign_private_issuer === null ? '' : String(pp.insider_status?.foreign_private_issuer));
    },
  },
  'art-574-certified-payroll-prevailing-wage-recompute': {
    run: 'runPwaRecompute',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'wdJson', JSON.stringify(pp.wage_determination ?? [], null, 2));
      setVal(sandbox, 'payrollJson', JSON.stringify(pp.payroll_rows ?? [], null, 2));
      setVal(sandbox, 'projectRef', pp.project_ref ?? '');
      setVal(sandbox, 'weekEndingLabel', pp.week_ending_label ?? '');
      setVal(sandbox, 'currency', pp.currency ?? '');
    },
  },
  'art-497-validator-change-control-receipt': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'validatorRef', pp.validator_ref ?? '');
      setVal(sandbox, 'changeType', pp.change_type ?? '');
      setVal(sandbox, 'priorWeight', String(pp.prior_weight ?? ''));
      setVal(sandbox, 'posteriorWeight', String(pp.posterior_weight ?? ''));
      setVal(sandbox, 'totalStakeWeight', String(pp.total_stake_weight ?? ''));
      setVal(sandbox, 'authIdentities', (pp.authorizing_identities ?? []).join(','));
      setVal(sandbox, 'quorumRequired', String(pp.quorum_required ?? ''));
      setVal(sandbox, 'quorumAchieved', String(pp.quorum_achieved ?? ''));
      setVal(sandbox, 'effectiveEpoch', String(pp.effective_epoch ?? ''));
      setVal(sandbox, 'asOf', pp.as_of ?? '');
    },
  },
  'art-538-custody-segregation-ratio': {
    // runSegregationCheck() reads the segregated-asset and customer-claim rows
    // out of the DOM (#segRows/#claimRows .source-row), so the adapter serves
    // fixture rows through querySelectorAll (art-539 class).
    run: 'runSegregationCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'ceiling', pp.over_segregation_ceiling === undefined || pp.over_segregation_ceiling === null ? '' : String(pp.over_segregation_ceiling));
      const val = (v) => ({ value: v === undefined || v === null ? '' : String(v) });
      const segRows = (pp.segregated_assets ?? []).map((r) => ({
        querySelector(sel) {
          if (sel === '.f-class') return val(r.asset_class);
          if (sel === '.f-loc') return val(r.custody_location_type);
          return val(r.amount_musd);
        },
      }));
      const claimRows = (pp.customer_claims ?? []).map((r) => ({
        querySelector(sel) {
          return sel === '.f-class' ? val(r.asset_class) : val(r.amount_musd);
        },
      }));
      const realQuerySelectorAll = sandbox.document.querySelectorAll.bind(sandbox.document);
      sandbox.document.querySelectorAll = (sel) => {
        if (sel === '#segRows .source-row') return segRows;
        if (sel === '#claimRows .source-row') return claimRows;
        return realQuerySelectorAll(sel);
      };
    },
  },
  'art-540-por-liabilities-composer': {
    run: 'runComposite',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const por = pp.por_input;
      setVal(sandbox, 'porSupplied', por ? 'yes' : 'no');
      setVal(sandbox, 'inclusionVerified', por && por.inclusion_verified ? 'true' : 'false');
      setVal(sandbox, 'computedRootSum', por ? String(por.computed_root?.sum ?? '') : '');
      setVal(sandbox, 'reportedLiabilities', pp.reported_total_liabilities_musd === undefined || pp.reported_total_liabilities_musd === null ? '' : String(pp.reported_total_liabilities_musd));
      setVal(sandbox, 'attestationSource', pp.liabilities_attestation_source ?? '');
    },
  },
  'art-589-redline-round-classifier': {
    // runClassification() reads segments out of the DOM (#segmentRows .seg-row),
    // so the adapter serves fixture segments through querySelectorAll.
    run: 'runClassification',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'ppDocId', pp.document_id ?? '');
      setVal(sandbox, 'ppRoundNumber', pp.round?.number === undefined || pp.round?.number === null ? '' : String(pp.round.number));
      setVal(sandbox, 'ppRoundLabel', pp.round?.label ?? '');
      setVal(sandbox, 'ppPriorDigest', pp.prior_round_digest ?? '');
      const segRows = (pp.segments ?? []).map((g) => ({
        querySelector(sel) {
          const v = sel === '.seg-id-input' ? g.segment_id : sel === '.seg-baseline' ? g.baseline_text : sel === '.seg-prior' ? g.prior_text : g.current_text;
          return { value: v === undefined || v === null ? '' : String(v) };
        },
      }));
      const realQuerySelectorAll = sandbox.document.querySelectorAll.bind(sandbox.document);
      sandbox.document.querySelectorAll = (sel) => (sel === '#segmentRows .seg-row' ? segRows : realQuerySelectorAll(sel));
    },
  },
  'art-575-tmpg-fails-charge-recompute': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'failsJson', JSON.stringify(pp.fails ?? [], null, 2));
      setVal(sandbox, 'tolerance', pp.diff_tolerance_minor === undefined || pp.diff_tolerance_minor === null ? '' : String(pp.diff_tolerance_minor));
    },
  },
  'art-576-emir3-active-account-representativeness-classifier': {
    run: 'runEmir3Classifier',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'tradesJson', JSON.stringify(pp.trades ?? [], null, 2));
      setVal(sandbox, 'designationsJson', JSON.stringify(pp.subcategory_designations ?? [], null, 2));
      setVal(sandbox, 'counterpartyRef', pp.counterparty_ref ?? '');
      setVal(sandbox, 'asOfDate', pp.as_of_date ?? '');
      setVal(sandbox, 'acctCcpName', pp.active_account?.ccp_name ?? '');
      setVal(sandbox, 'threshIrd', pp.clearing_threshold_exceeded?.eur_pln_ird ?? '');
      setVal(sandbox, 'threshStir', pp.clearing_threshold_exceeded?.eur_stir ?? '');
      setVal(sandbox, 'acctEstablished', pp.active_account?.established ?? '');
      setVal(sandbox, 'acctAuthorised', pp.active_account?.ccp_article14_authorised ?? '');
    },
  },
  'art-577-exchange-fee-tier-recompute': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'periodStart', pp.invoice_period?.start_date ?? '');
      setVal(sandbox, 'periodEnd', pp.invoice_period?.end_date ?? '');
      setVal(sandbox, 'tolerance', pp.recompute_tolerance_micros === undefined || pp.recompute_tolerance_micros === null ? '' : String(pp.recompute_tolerance_micros));
      setVal(sandbox, 'advShares', pp.prior_period_adv_shares === undefined || pp.prior_period_adv_shares === null ? '' : String(pp.prior_period_adv_shares));
      setVal(sandbox, 'claimedInvoice', pp.claimed_invoice_micros === undefined || pp.claimed_invoice_micros === null ? '' : String(pp.claimed_invoice_micros));
      setVal(sandbox, 'scheduleId', pp.fee_schedule?.schedule_id ?? '');
      setVal(sandbox, 'scheduleEffective', pp.fee_schedule?.effective_date ?? '');
      setVal(sandbox, 'quotesGe1', String(pp.fee_schedule?.quotes_priced_ge_1usd === true));
      setVal(sandbox, 'tiersJson', JSON.stringify(pp.fee_schedule?.tiers ?? [], null, 2));
      setVal(sandbox, 'linesJson', JSON.stringify(pp.volume_lines ?? [], null, 2));
    },
  },
  'art-578-etf-pcf-basket-verification': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const num = (v) => (v === undefined || v === null ? '' : String(v));
      setVal(sandbox, 'txnType', pp.transaction_type ?? '');
      setVal(sandbox, 'unitsRequested', num(pp.units_requested));
      setVal(sandbox, 'creationUnitSize', num(pp.creation_unit_size));
      setVal(sandbox, 'pcfAsOf', pp.pcf?.as_of ?? '');
      setVal(sandbox, 'balancingAmount', num(pp.pcf?.balancing_amount_per_unit_minor));
      setVal(sandbox, 'cashTolerance', num(pp.cash_tolerance_minor));
      setVal(sandbox, 'pcfLinesJson', JSON.stringify(pp.pcf?.lines ?? [], null, 2));
      setVal(sandbox, 'basketLinesJson', JSON.stringify(pp.basket?.lines ?? [], null, 2));
      setVal(sandbox, 'cilJson', JSON.stringify(pp.basket?.cash_in_lieu ?? [], null, 2));
      setVal(sandbox, 'cashDeposited', num(pp.basket?.cash_deposited_minor));
    },
  },
  'art-579-stock-loan-rebate-recompute': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'periodStart', pp.statement_period?.start_date ?? '');
      setVal(sandbox, 'periodEnd', pp.statement_period?.end_date ?? '');
      setVal(sandbox, 'tolerance', pp.diff_tolerance_minor === undefined || pp.diff_tolerance_minor === null ? '' : String(pp.diff_tolerance_minor));
      setVal(sandbox, 'marginPct', pp.required_margin_pct === undefined || pp.required_margin_pct === null ? '' : String(pp.required_margin_pct));
      setVal(sandbox, 'loansJson', JSON.stringify(pp.loans ?? [], null, 2));
    },
  },
  'art-580-15c3-3a-note-h-margin-debit': {
    run: 'runNoteH',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const tri = (v) => (v === undefined || v === null ? 'unstated' : String(v));
      setVal(sandbox, 'bdRef', pp.broker_dealer_ref ?? '');
      setVal(sandbox, 'compDate', pp.computation_date_label ?? '');
      setVal(sandbox, 'currency', pp.currency ?? '');
      setVal(sandbox, 'clearingAgency', pp.clearing_agency_name ?? '');
      setVal(sandbox, 'conditionsJson', JSON.stringify(pp.clearing_agency_conditions ?? {}, null, 2));
      setVal(sandbox, 'marginSource', pp.margin_source ?? '');
      setVal(sandbox, 'marginRequired', pp.margin_required_minor_units === undefined || pp.margin_required_minor_units === null ? '' : String(pp.margin_required_minor_units));
      setVal(sandbox, 'marginOnDeposit', pp.margin_on_deposit_minor_units === undefined || pp.margin_on_deposit_minor_units === null ? '' : String(pp.margin_on_deposit_minor_units));
      setVal(sandbox, 'custInsufficient', tri(pp.customer_insufficient_assets_declared));
      setVal(sandbox, 'recoupedNextDay', tri(pp.margin_called_and_received_next_business_day));
    },
  },
  'art-594-tempo-mpp-voucher-receipt-verifier': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const ids = { inProtocolVersion: 'protocolVersion', inDomainName: 'domainName', inDomainVersion: 'domainVersion', inDomainChainId: 'domainChainId', inDomainVerifyingContract: 'domainVerifyingContract', inChannelId: 'channelId', inCumulativeAmount: 'cumulativeAmount', inSignature: 'signature', inR: 'r', inS: 's', inV: 'v', inYParity: 'yParity', inChannelAuthorizedSigner: 'channelAuthorizedSigner', inChannelPayer: 'channelPayer', inChannelSettled: 'channelSettled', inChannelDeposit: 'channelDeposit', inChannelCloseRequestedAt: 'channelCloseRequestedAt', inMinVoucherDelta: 'minVoucherDelta', inMemoValue: 'memoValue', inMemoExpectedReferenceHash: 'memoExpectedReferenceHash', inMemoExpectedEncoding: 'memoExpectedEncoding', inChallengeId: 'challengeId', inChallengeRealm: 'challengeRealm', inChallengeIntent: 'challengeIntent', inChallengeAmount: 'challengeAmount', inChallengeCurrency: 'challengeCurrency', inChallengeRecipient: 'challengeRecipient', inChallengeEscrowContract: 'challengeEscrowContract', inChallengeChannelId: 'challengeChannelId', inChallengeMinVoucherDelta: 'challengeMinVoucherDelta', inChallengeChainId: 'challengeChainId', inChallengeExpires: 'challengeExpires', inSubjectExecutionHash: 'subjectExecutionHash', inNow: 'now' };
      for (const [id, key] of Object.entries(ids)) {
        setVal(sandbox, id, pp[key] === undefined || pp[key] === null ? '' : String(pp[key]));
      }
    },
  },
  'art-780-solana-pda-ata-audit': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      setVal(sandbox, 'program_id', pp.program_id ?? '');
      setVal(sandbox, 'seeds', JSON.stringify(pp.seeds ?? [], null, 2));
      setVal(sandbox, 'bump', pp.bump === undefined || pp.bump === null ? '' : String(pp.bump));
      setVal(sandbox, 'claimed_address', pp.claimed_address ?? '');
      setVal(sandbox, 'wallet', pp.wallet ?? '');
      setVal(sandbox, 'mint', pp.mint ?? '');
      setVal(sandbox, 'token_program_id', pp.token_program_id ?? '');
    },
  },
  'art-612-erc2612-permit-binding-verifier': {
    run: 'runCheck',
    prefill(sandbox, fx) {
      const pp = fx.policy_parameters;
      const ids = { domName: 'name', domVersion: 'version', domChainId: 'chainId', domVerifyingContract: 'verifyingContract', permOwner: 'owner', permSpender: 'spender', permValue: 'value', permNonce: 'nonce', permDeadline: 'deadline', sigR: 'r', sigS: 's', sigYParity: 'yParity' };
      for (const [id, key] of Object.entries(ids)) {
        setVal(sandbox, id, pp[key] === undefined || pp[key] === null ? '' : String(pp[key]));
      }
    },
  },
  // art-809 (ocg-private-input@1): the fixture's policy_parameters hold only the
  // two commitments, so the run path is prefilled from the TEST-ONLY out-of-band
  // disclosure row (pointer /witness) of the same-named vector, the way a human
  // would type the private witness into the form.
  'art-809-check-reserves-cover-outstanding-private': {
    run: 'runCompute',
    prefill(sandbox, fx) {
      const disc = JSON.parse(readFileSync(join(REPO, 'chaingraph', 'kernels', 'fixtures', 'art-809-check-reserves-cover-outstanding-private.disclosure.json'), 'utf8'));
      const row = disc.vectors.find((r) => r.name === fx.name && r.pointer === '/witness');
      if (!row) throw new Error(`no /witness disclosure row for vector '${fx.name}'`);
      const w = row.input_value;
      w.reserves.forEach((r, i) => {
        setVal(sandbox, 'cat' + i, r.category);
        setVal(sandbox, 'amt' + i, r.amount_minor);
      });
      setVal(sandbox, 'outstanding', w.outstanding.outstanding_minor);
      setVal(sandbox, 'saltR', w.reserves_salt);
      setVal(sandbox, 'saltO', w.outstanding_salt);
      setVal(sandbox, 'unit', w.unit);
      setVal(sandbox, 'asOf', w.as_of);
    },
  },
};

function setVal(sandbox, id, v) {
  sandbox.document.getElementById(id).value = v;
}

/**
 * Drive one page's run wrapper. Returns
 *   { ok, error?, executionHash?, resultGlobal? } — ok=false only for HARNESS
 * failures (no adapter, wrapper missing, script threw at load, run exceeded
 * the timeout, result global unset or unhashable); the hash verdict is the
 * caller's (same golden comparison as leg 1).
 */
export async function runDirectRunPath(toolId, pageAbs, pageRel, fixture, resGlobal) {
  const adapter = RUN_PATH_ADAPTERS[toolId];
  if (!adapter) {
    return { ok: false, error: 'no run-path adapter wired for this page — add a RUN_PATH_ADAPTERS entry naming its no-arg run wrapper (fail-closed: a new direct page cannot silently skip leg 2)' };
  }
  const html = readFileSync(pageAbs, 'utf8');
  const { scripts, seedElements } = extractInlineScripts(html);
  if (scripts.length === 0) return { ok: false, error: 'no inline scripts found' };
  const { sandbox, warns } = makeExecuteSandbox(seedElements);
  augmentForDirectPaint(sandbox);
  const context = vm.createContext(sandbox);
  for (let i = 0; i < scripts.length; i++) {
    try {
      new vm.Script(scripts[i], { filename: `${pageRel}#script-${i}` }).runInContext(context);
    } catch (e) {
      return { ok: false, error: `inline script ${i} threw at load: ${e.message}` };
    }
  }
  if (typeof sandbox[adapter.run] !== 'function') {
    const why = warns.filter((w) => w.length).join(' | ') || 'no diagnostic emitted';
    return { ok: false, error: `run wrapper ${adapter.run}() not found on the page (${why})` };
  }
  try {
    adapter.prefill(sandbox, fixture);
  } catch (e) {
    return { ok: false, error: `run-path prefill threw (adapter drift vs the page's controls): ${e.message}` };
  }
  const ran = await new Promise((resolveOutcome) => {
    const timer = setTimeout(() => resolveOutcome({ ok: false, error: `run wrapper ${adapter.run}() did not settle within ${LEG2_TIMEOUT_MS}ms — a wedging form path wedges the human too` }), LEG2_TIMEOUT_MS);
    (async () => {
      try {
        await sandbox[adapter.run]();
      } catch (e) {
        return { ok: false, error: `run wrapper ${adapter.run}() threw: ${e.message}` };
      }
      return { ok: true };
    })().then((r) => {
      clearTimeout(timer);
      resolveOutcome(r);
    });
  });
  if (!ran.ok) return ran;
  // The result global may be a top-level `let`/`const` (lexical — invisible on
  // the sandbox object), so read it INSIDE the context, exactly how a
  // same-origin console would.
  let rg;
  try {
    rg = new vm.Script(resGlobal, { filename: `${pageRel}#result-global` }).runInContext(context);
  } catch {
    rg = sandbox[resGlobal];
  }
  if (!rg || typeof rg !== 'object') {
    const why = warns.filter((w) => w.length).join(' | ') || 'no diagnostic emitted';
    return { ok: false, error: `result global ${resGlobal} was not set to an artifact by the run path (${why})` };
  }
  const pp = rg.policy_parameters ?? rg.pp;
  if (!pp || typeof pp !== 'object') return { ok: false, error: `result global ${resGlobal} carries no policy_parameters/pp` };
  if (rg.output_payload === undefined) return { ok: false, error: `result global ${resGlobal} carries no output_payload` };
  let hash;
  try {
    hash = await executionHash(pp, readOutcome(rg));
  } catch (e) {
    return { ok: false, error: `execution_hash recomputation over the run-path result failed: ${e.message}` };
  }
  return { ok: true, executionHash: String(hash), resultGlobal: rg };
}

/* ── same-change rule: the pieces a direct-eligible page must ship together ── */

/**
 * The pieces a direct-eligible page lacks. `leg1` is runDirectExecute's result:
 * an empty modelContext capture means the page carries no direct block; a missing
 * RUN_PATH_ADAPTERS entry is read straight from the table.
 */
export function missingDirectPieces(toolId, leg1, adapters = RUN_PATH_ADAPTERS) {
  const missing = [];
  if (!leg1.ok && /^page registered no WebMCP tool/.test(leg1.error || '')) {
    missing.push('the direct registration block on the page (generator: node scripts/gen-webmcp-registrations.mjs --direct)');
  }
  if (!adapters[toolId]) {
    missing.push(`a RUN_PATH_ADAPTERS entry for '${toolId}' in scripts/check-webmcp-direct-execute.mjs naming the page's no-arg run wrapper`);
  }
  return missing;
}

export function sameChangeFinding(manifestFile, missing) {
  return `manifest ${manifestFile} makes this page direct-eligible, but the same change must also ship: ${missing.join('; and ')}`;
}

/* ── main ─────────────────────────────────────────────────────────────────── */

async function collectFailures() {
  const { cleared, manifestIndex, mcpNameByTool } = deriveTargets(REPO);
  const problems = [];
  const perPage = [];
  let checked = 0;
  for (const id of cleared) {
    if (ONLY && id !== ONLY) continue;
    // Direct mode is FALLBACK-only, exactly the generator's probe: a page the
    // prefill adjudication clears belongs to the wrapper gate, never here.
    const prefill = adjudicateTool(id, REPO, manifestIndex, mcpNameByTool);
    if (prefill.ok) continue;
    const v = await directAdjudication(id, manifestIndex, mcpNameByTool, REPO);
    if (!v.eligible) continue;
    const { page, resGlobal } = v.detail;
    const pageAbs = resolve(REPO, page);
    checked++;
    const fixturePath = join(REPO, 'chaingraph', 'kernels', 'fixtures', `${id}.fixtures.json`);
    if (!existsSync(fixturePath)) { problems.push(`${page}: leg 1 (execute): no fixture file chaingraph/kernels/fixtures/${id}.fixtures.json — cannot drive the direct execute`); problems.push(`${page}: leg 2 (run-path): no fixture file chaingraph/kernels/fixtures/${id}.fixtures.json — cannot prefill the run path`); continue; }
    let fixture;
    try { fixture = JSON.parse(readFileSync(fixturePath, 'utf8')); } catch (e) { problems.push(`${page}: leg 1 (execute): fixture unparseable: ${e.message}`); problems.push(`${page}: leg 2 (run-path): fixture unparseable: ${e.message}`); continue; }
    const fx = (fixture.vectors || fixture.fixtures || [])[0];
    if (!fx || !fx.policy_parameters || !fx.golden_hash) { problems.push(`${page}: leg 1 (execute): fixture 0 lacks policy_parameters/golden_hash`); problems.push(`${page}: leg 2 (run-path): fixture 0 lacks policy_parameters/golden_hash`); continue; }

    // Leg 1 — the registered tool's execute() settles with the golden hash.
    const leg1 = await runDirectExecute(pageAbs, page, fx.policy_parameters);
    const v1 = await judgeDirectExecute(leg1, fx.golden_hash, fx.policy_parameters);

    // Same-change rule: a page that is direct-eligible must carry its direct
    // block AND its RUN_PATH_ADAPTERS entry. One finding names the manifest and
    // every missing piece, instead of two leg messages a repointer must decode.
    const missing = missingDirectPieces(id, leg1);
    if (missing.length) {
      problems.push(`${page}: leg 1 (execute): ${sameChangeFinding(v.detail.manifest, missing)}`);
      continue;
    }
    if (!v1.ok) {
      problems.push(`${page}: leg 1 (execute): ${v1.problem}`);
    } else if (JSONMODE) {
      console.log(JSON.stringify({ page, leg: 1, tool: leg1.toolName, hash: stripHash(leg1.executionHash ?? fx.golden_hash) }));
    }

    // Leg 2 — the page's own run path settles with the same computation.
    const leg2 = await runDirectRunPath(id, pageAbs, page, fx, resGlobal);
    let v2 = { ok: true };
    if (!leg2.ok) {
      v2 = { ok: false, problem: leg2.error };
    } else if (stripHash(leg2.executionHash) !== stripHash(fx.golden_hash)) {
      v2 = { ok: false, problem: `run-path execution_hash mismatch — the page's own run wrapper produced ${stripHash(leg2.executionHash).slice(0, 16)}…, fixture golden_hash is ${stripHash(fx.golden_hash).slice(0, 16)}…` };
    }
    if (!v2.ok) {
      problems.push(`${page}: leg 2 (run-path): ${v2.problem}`);
    } else if (JSONMODE) {
      console.log(JSON.stringify({ page, leg: 2, hash: stripHash(leg2.executionHash) }));
    }
    perPage.push({ id, page, leg1: v1.ok, leg2: v2.ok, hash: stripHash(fx.golden_hash) });
  }
  return { problems, checked, perPage };
}

/* ── BASELINE + DOWNWARD RATCHET (check-webmcp-wrapper-execute pattern) ──── */

const BASELINE_PATH = join(HERE, 'webmcp-direct-execute-baseline.json');

/**
 * Pre-existing direct-mode divergences surfaced by this gate — a defect that
 * pre-dates the gate and whose fix needs page or generator bytes (fenced to
 * another row) — are baselined in scripts/webmcp-direct-execute-baseline.json
 * with a reason and WARN. They can never silence a NEW failure (a different
 * problem text on the same page:leg is fresh), and a baseline entry whose
 * page:leg no longer fails is STALE and FAILS the gate until removed
 * (down-only ratchet — deleting an entry is always safe, it only tightens).
 * Keyed by `<page>: <leg N (leg-name)>` so a healed leg cannot hide behind a
 * sibling's entry.
 */
function baselineKey(problem) {
  const m = problem.match(/^(chaingraph\/[^:]+): (leg \d+ \([^)]*\)): /);
  return m ? `${m[1]}: ${m[2]}` : null;
}

function loadBaseline() {
  if (!existsSync(BASELINE_PATH)) return new Map();
  const parsed = JSON.parse(readFileSync(BASELINE_PATH, 'utf8'));
  return new Map(Object.entries(parsed));
}

async function main() {
  const baseline = loadBaseline();
  const { problems, checked, perPage } = await collectFailures();
  const fresh = [];
  const warned = [];
  const failingKeys = new Set();
  for (const p of problems) {
    const key = baselineKey(p);
    failingKeys.add(key ?? p);
    if (key && baseline.has(key)) warned.push(p);
    else fresh.push(p);
  }
  const stale = [...baseline.keys()].filter((key) => {
    if (ONLY) {
      const page = key.slice(0, key.indexOf(':'));
      if (!page.endsWith(`${ONLY}.html`)) return false;
    }
    return !failingKeys.has(key);
  });
  if (fresh.length || stale.length) {
    console.error(`✗ check-webmcp-direct-execute FAILED (${fresh.length} NEW problem(s), ${stale.length} STALE baseline entr${stale.length === 1 ? 'y' : 'ies'} over ${checked} direct-mode page(s); ${warned.length} baselined WARN):`);
    fresh.forEach((p) => console.error('    ' + p));
    stale.forEach((key) => console.error(`    STALE baseline entry — ${key} no longer fails the direct-execute gate; remove it from ${BASELINE_PATH} (down-only ratchet)`));
    console.error('  Direct-mode pages are adjudicated live by scripts/gen-webmcp-registrations.mjs --direct; both legs must settle with the fixture execution_hash on every one. Pre-existing direct-path divergences belong in scripts/webmcp-direct-execute-baseline.json with a reason — never silence, never a fix-forward.');
    process.exitCode = 1;
    return;
  }
  console.log(`✓ check-webmcp-direct-execute clean — ${checked} direct-mode page(s), both legs: the registered tool's execute(fixture-0 policy_parameters) settles with the fixture execution_hash AND the page's own run wrapper on the same fixture re-hashes to the same golden (WEBMCP-DIRECT-EXECUTE-VM-GATE-1). ${warned.length} leg(s) WARN on the documented baseline (downward ratchet — follow-up rows shrink it).`);
  perPage.forEach((r) => console.log(`  ${r.page} leg1=${r.leg1 ? 'OK' : 'WARN'} leg2=${r.leg2 ? 'OK' : 'WARN'} golden=${r.hash.slice(0, 16)}…`));
  warned.forEach((p) => console.log('  WARN ' + p));
}

/* ── --self-test: in-script RED/GREEN controls on a synthetic direct page ── */

async function selfTest() {
  const fails = [];
  const reg = (computeBody, runBody) => '<html><body><div class="results-panel"></div></body><script>\n' +
    'var _lastResult = null;\n' +
    `function compute(p) { ${computeBody} }\n` +
    'function runCheck() {\n' +
    `  ${runBody}\n` +
    '}\n' +
    "const mc = document.modelContext;\n" +
    "if (mc) { mc.registerTool({ name: 'selftest_tool', description: 'self test', inputSchema: { type: 'object' }, annotations: { readOnlyHint: true }, execute: async function(params) { try { var echo = document.createElement('pre'); document.body.insertBefore(echo, document.body.firstChild); var r = await compute(params); _lastResult = { pp: params, output_payload: r.output_payload, compliance_flags: [] }; return _lastResult; } catch (err) { return { error: 'compute_failed', detail: String((err && err.message) || err) }; } } }); }\n" +
    '</script></html>';
  const greenRun = "_lastResult = { pp: { x: 'a' }, output_payload: compute({ x: 'a' }).output_payload, compliance_flags: [] };";
  const pp0 = { x: 'a' };
  const realGolden = await executionHash(pp0, readOutcome({ output_payload: { echo: 'a' } }));

  // temp page on disk (the drivers read files)
  const { mkdtempSync, writeFileSync, rmSync } = await import('node:fs');
  const { tmpdir } = await import('node:os');
  const dir = mkdtempSync(join(tmpdir(), 'direct-exec-selftest-'));
  const pageAbs = join(dir, 'selftest.html');
  try {
    // GREEN control, leg 1: execute settles with the golden hash.
    writeFileSync(pageAbs, reg('return { output_payload: { echo: p.x } };', greenRun));
    const l1g = await runDirectExecute(pageAbs, 'selftest.html', pp0);
    const v1g = await judgeDirectExecute(l1g, realGolden, pp0);
    if (!v1g.ok) fails.push(`self-test leg 1 GREEN control expected clean, got: ${v1g.problem}`);

    // GREEN control, leg 2: the run wrapper settles with the same golden.
    RUN_PATH_ADAPTERS.selftest_tool = { run: 'runCheck', prefill(sandbox) { setVal(sandbox, 'x', 'a'); } };
    writeFileSync(pageAbs, reg('return { output_payload: { echo: p.x } };', "var xv = document.getElementById('x').value; _lastResult = { pp: { x: xv }, output_payload: compute({ x: xv }).output_payload, compliance_flags: [] };"));
    const l2g = await runDirectRunPath('selftest_tool', pageAbs, 'selftest.html', { policy_parameters: pp0 }, '_lastResult');
    if (!l2g.ok) fails.push(`self-test leg 2 GREEN control expected clean, got: ${l2g.error}`);
    else if (stripHash(l2g.executionHash) !== stripHash(realGolden)) fails.push(`self-test leg 2 GREEN control hash mismatch: ${l2g.executionHash} vs ${realGolden}`);

    // RED, leg 1: execute returns a WRONG-hash artifact.
    writeFileSync(pageAbs, reg('return { output_payload: { echo: p.x, tampered: true } };', greenRun));
    const l1r = await runDirectExecute(pageAbs, 'selftest.html', pp0);
    const v1r = await judgeDirectExecute(l1r, realGolden, pp0);
    if (v1r.ok) fails.push('self-test leg 1 RED control expected a hash-mismatch problem, got clean');

    // RED, leg 1: execute that never settles (the wedge class).
    writeFileSync(pageAbs, reg('return new Promise(function(){});', greenRun));
    const l1w = await runDirectExecute(pageAbs, 'selftest.html', pp0);
    const v1w = await judgeDirectExecute(l1w, realGolden, pp0);
    if (v1w.ok) fails.push('self-test leg 1 wedge control expected a never-settles problem, got clean');

    // RED, leg 2: the run path throws.
    writeFileSync(pageAbs, reg('return { output_payload: { echo: p.x } };', "throw new Error('selftest run-path mutation');"));
    const l2r = await runDirectRunPath('selftest_tool', pageAbs, 'selftest.html', { policy_parameters: pp0 }, '_lastResult');
    if (l2r.ok) fails.push('self-test leg 2 RED control expected the run-wrapper throw, got clean');
    else if (!l2r.error.includes('run wrapper runCheck() threw')) fails.push(`self-test leg 2 RED control named the wrong failure: ${l2r.error}`);

    // RED, leg 2: the run path settles with a WRONG-hash result global.
    writeFileSync(pageAbs, reg('return { output_payload: { echo: p.x } };', "_lastResult = { pp: { x: 'a' }, output_payload: { echo: 'TAMPERED' }, compliance_flags: [] };"));
    const l2h = await runDirectRunPath('selftest_tool', pageAbs, 'selftest.html', { policy_parameters: pp0 }, '_lastResult');
    if (l2h.ok && stripHash(l2h.executionHash) === stripHash(realGolden)) fails.push('self-test leg 2 wrong-hash control unexpectedly reproduced the golden');

    // RED, fail-closed: a derived page with no adapter can never skip leg 2.
    const l2u = await runDirectRunPath('unwired_tool', pageAbs, 'selftest.html', { policy_parameters: pp0 }, '_lastResult');
    if (l2u.ok || !l2u.error.includes('no run-path adapter wired')) fails.push('self-test fail-closed control expected the unwired-adapter RED');

    // Same-change rule. RED: no direct block and no adapter => ONE finding naming
    // the manifest and both pieces. GREEN: block + adapter present => nothing.
    const noBlock = { ok: false, error: 'page registered no WebMCP tool (modelContext capture empty)' };
    const redMissing = missingDirectPieces('unwired_tool', noBlock);
    const redText = sameChangeFinding('manifests/unwired_tool.manifest.json', redMissing);
    if (redMissing.length !== 2 || !redText.includes('manifests/unwired_tool.manifest.json') || !redText.includes('direct registration block') || !redText.includes('RUN_PATH_ADAPTERS')) {
      fails.push(`same-change RED control expected one finding naming the manifest and both missing pieces, got: ${redText}`);
    }
    if (missingDirectPieces('selftest_tool', { ok: true })[0]) fails.push('same-change GREEN control (block + adapter present) expected no missing piece');

    // fn-exec probe. GREEN: returns a hashable object. RED: sync helper that returns nothing.
    const execGreen = await probeFunctionExecutes('<script>function compute(p) { return { output_payload: { echo: p.x } }; }</script>', 'compute', pp0, 2000);
    if (execGreen !== null) fails.push(`fn-exec GREEN control expected null, got: ${execGreen}`);
    const execRed = await probeFunctionExecutes('<script>function exportIt(p) { document.body.appendChild({}); }</script>', 'exportIt', pp0, 2000);
    if (execRed === null || !execRed.includes('returned undefined')) fails.push(`fn-exec RED control (returns nothing) expected a returned-undefined reason, got: ${execRed}`);

    // removeChild stub, leg 1: an execute path that removes a created node (the
    // export-helper pattern) must settle GREEN with the golden hash, not throw.
    writeFileSync(pageAbs, reg("var a = document.createElement('span'); document.body.removeChild(a); return { output_payload: { echo: p.x } };", greenRun));
    const l1rc = await runDirectExecute(pageAbs, 'selftest.html', pp0);
    const v1rc = await judgeDirectExecute(l1rc, realGolden, pp0);
    if (!v1rc.ok) fails.push(`self-test leg 1 removeChild control expected clean, got: ${v1rc.problem}`);
  } finally {
    delete RUN_PATH_ADAPTERS.selftest_tool;
    rmSync(dir, { recursive: true, force: true });
  }

  if (fails.length) {
    console.error(`✗ check-webmcp-direct-execute --self-test FAILED (${fails.length}):`);
    fails.forEach((f) => console.error('    ' + f));
    process.exitCode = 1;
    return;
  }
  console.log('✓ check-webmcp-direct-execute --self-test clean — leg-1 GREEN + hash-mismatch RED + never-settles RED; leg-2 GREEN + run-throw RED + wrong-hash RED + unwired-adapter fail-closed RED; same-change RED + GREEN; fn-exec RED + GREEN.');
}

const invokedAsMain = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (invokedAsMain) {
  (SELFTEST ? selfTest() : main()).catch((e) => { console.error('✗ harness exception:', e); process.exitCode = 1; });
}
