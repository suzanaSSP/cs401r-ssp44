# Pricing and Value for Northstar Platform

## 1. Metric Pyramid

### System 1: Churn Prediction Model Pyramid (Champion v13)

#### Model / System

| Metric | Current / Measured Value | Calculation Method | Owner | Update Frequency | Decision Informed (Threshold → Action) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **AUC-ROC (Validation)** | `0.7855` (lift 95% CI `[0.0455, 0.0839]` vs. `0.7208` recency baseline) | Area under ROC curve on held-out 3,000-customer validation set (`models/churn/churn_model.py` / SageMaker Pipeline evaluation) | Chief Data Officer (Maya Chen) | Per CI/CD training run & weekly retraining | If `AUC-ROC < 0.75` or 95% lift CI includes `0` → block model package approval in Model Registry and investigate feature/data regressions. |
| **p95 Inference Latency (`ModelLatency`)** | `5.28 ms` (`5,277.69 µs` on `champion`, CloudWatch Nov 27) | `p95` of `AWS/SageMaker` `ModelLatency` (`EndpointName=northstar-churn-prod`, `VariantName=champion`), converted from µs to ms (`/ 1000`) | VP of Technology (James Wu) | Every 5 minutes (CloudWatch) | If `p95 > 20 ms` (`20,000 µs`) for 3 consecutive 5-min periods → page on-call (P2) and freeze deployments; if `p95 > 200 ms` (`200,000 µs`) on canary → trigger automatic canary rollback. |
| **Input Feature Drift (`FeatureDrift_PSI` / `KS`)** | `0` violations across 5 monitored features (`days_since_last_purchase` PSI `0.0058`; `total_spend_90d` KS `p = 0.7719`) | Evidently `ValueDrift` comparing deduplicated S3 Data Capture (`>= 500` rows) against 9,999-row `baseline.csv` (`PSI > 0.2` or `KS p < 0.05`) | Chief Data Officer (Maya Chen) | Weekly (per scoring batch) / on-demand processing job | If `DriftViolationCount >= 1` with `CapturedRecords >= 500` → open P3 investigation, audit Glue ETL / Feature Store freshness, and trigger retraining if shift persists across 2 windows. |

#### Model / Output

| Metric | Current / Measured Value | Calculation Method | Owner | Update Frequency | Decision Informed (Threshold → Action) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Daily High-Risk Alert Volume (`ChurnAlertVolume`)** | `198 / 700` unique customers `>= 0.5` (`28.29%`) on Nov 27 (`199 / 701 = 28.39%` total deduplicated; `75 / 700 = 10.71%` at `>= 0.7`) | Count and share of deduplicated `champion` S3 Data Capture predictions with churn probability `>= threshold` (`0.5` operational monitor; `>= 0.73` for Top-10% campaign) | VP of Marketing (David Park) | Daily (weekly in batch prod) | If daily alert share shifts `> ±20%` from trailing 4-week baseline (or raw `ChurnAlertVolume > 500` for 2 periods) → pause automated offer dispatch, inspect score calibration, and check for upstream pipeline bugs. |
| **Predicted Score Distribution (`p50` / `p90` Cutoff)** | `mean = 0.3653`, `p50 = 0.3281`, `p90 = 0.7314`, `p95 = 0.9685` (n = 701 unique customers) | Quantiles (`p10`, `p25`, `p50`, `p75`, `p90`, `p95`, `p99`) of deduplicated `champion` predicted probabilities from S3 Data Capture | Chief Data Officer (Maya Chen) | Weekly (per batch scoring run) | If `p90` cutoff drifts by `> ±0.10` or median shifts by `> ±0.08` week-over-week → recalibrate probability threshold / Platt scaling before sending the Monday 6 AM ET campaign list. |
| **Precision @ Top 10%** | `71.67%` (`Recall @ Top 10% = 32.58%` on validation set) | `TP / (TP + FP)` among the top 10% highest-scored customers (`score >= p90`) in held-out evaluation | Chief Data Officer (Maya Chen) | Per training run & quarterly backtest on realized 90-day labels | If `Precision@10 < 50%` (or any loyalty tier slice recall drops `> 10 pp` below aggregate, e.g., Gold/Silver) → reject promotion and adjust tier features or sampling weights. |

```text
=== Champion Score Distribution (Deduplicated Unique Customers, Nov 25 & Nov 27) ===
  count : 701     (199 >= 0.5 [28.39%]; 75 >= 0.7 [10.71%])
  mean  : 0.3653  | std : 0.2641
  min   : 0.0043  | 10% : 0.0561  | 25% : 0.1296
  50%   : 0.3281  | 75% : 0.5390  | 90% : 0.7314 (Top-10% risk cutoff)
  95%   : 0.9685  | 99% : 0.9893  | max : 0.9942
```

#### User Experience (How Customers & Marketers Interact with the Output)

| Metric | Current / Baseline Value | Calculation Method | Owner | Update Frequency | Decision Informed (Threshold → Action) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Retention Offer Redemption Rate** | `6%` pre-AI baseline; target `12%` (unmeasured in live AI prod) | `(# of targeted top-10% customers redeeming retention offer within 30 days) / (# of retention offers delivered)` | VP of Marketing (David Park) | Weekly (30-day rolling attribution window) | If redemption rate `< 8%` after 4 weeks → review offer creative/incentive depth and verify that top-10% high-risk targeting aligns with reachable customer segments. |
| **Retention Campaign Opt-Out / Unsubscribe Rate** | Unmeasured (guardrail target `< 1.5%` per send) | `(# of recipients unsubscribing or marking spam within 7 days of retention outreach) / (# of offers delivered)` | Chief Privacy Officer (Sarah Okafor) | Weekly (per Monday campaign batch) | If opt-out rate `> 2.0%` in any weekly send (or spikes among low-risk false positives) → tighten targeting cutoff (e.g., `p90` → `p95`), enforce contact-frequency caps, and audit consent flags (GDPR/CCPA). |

#### Layer 4: Business Outcome

| Metric | Current / Baseline Value | Calculation Method | Owner | Update Frequency | Decision Informed (Threshold → Action) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **12-Month Customer Churn Rate** | `18%` baseline (`378,000` churned/yr out of `2.1M` active); target `14%` | `(# of active customers at start of 12-month cohort with zero orders in trailing 90+ days) / (total cohort active customers)` | VP of Marketing (David Park) | Monthly (rolling 90-day & 12-month cohorts) | If annualized churn remains `> 16.5%` after 6 months of targeted outreach → reallocate retention budget, revisit churn definition/horizon, or escalate to CDO for model redesign. |
| **Incremental Retained LTV (Net of Offer Cost)** | Baseline `$128.5M/yr` churn loss (`2.1M × 18% × $340`); target up to `$28.56M/yr` gross LTV saved at `4 pp` reduction | `(Incremental retained customers vs. holdout × $340 LTV) − (discount cost + campaign delivery cost + ML platform cost)` | CFO (Robert Hess) | Quarterly | If net incremental ROI `< 1.5×` (or discount erosion exceeds retained margin on Platinum/Gold tiers) → tighten discount eligibility rules for high-LTV customers and cap monthly campaign spend. |

#### Churn Prediction Model — Causal Link Analysis

| Adjacent-Layer Link | Status | Justification | Experiment Required to Validate |
| :--- | :--- | :--- | :--- |
| **Model/System → Model/Output** (`AUC-ROC` & `ModelLatency` → `ChurnAlertVolume` & Score Distribution) | **Assumed** | `AUC-ROC (0.7855)` was computed offline on the Oct 31 validation set (`3,000` customers), whereas `ChurnAlertVolume (198/700)` and the live score distribution were measured on Nov 27 S3 capture (`701` customers) with no realized 90-day churn labels on that capture window. | **90-Day Cohort Label Backfill:** Persist weekly scored `customer_id`s from Monday batch runs, join realized 90-day churn labels via Glue once the window closes, and measure online `AUC-ROC`, `Precision@10`, and score calibration on the exact same scored cohort. |
| **Model/Output → User Experience** (`ChurnAlertVolume` / Top-10% Scores → Offer Redemption & Opt-Out Rates) | **Assumed** | No live CRM/Salesforce campaign pipeline connects churn scores to offer delivery, redemptions, or unsubscribes. | **30-Day Targeted vs. Generic A/B Test:** Randomly split the top-10% flagged cohort (`score >= 0.73`) against a random/recency-only control group receiving the same retention offer; compare offer open rate, redemption rate, and unsubscribe rate over 30 days. |
| **User Experience → Business Outcome** (Offer Redemption → 12-Month Churn Rate & Net Retained LTV) | **Assumed** | High offer redemption does not guarantee incremental retention — customers who would have purchased anyway may redeem discounts and erode margin. | **90-Day / 12-Month Randomized Intent-to-Treat Holdout:** Randomly hold out 10–20% of top-10% high-risk customers from receiving any retention offer and compare realized 90-day and 12-month retention rates and net LTV (after discount cost) between treatment and holdout. |

---

### System 2: Track C — Customer Service Agent Pyramid (`northstar_agent`)

*Status note: Evaluated in Lab 3 via AWS Bedrock AgentCore (`us.anthropic.claude-haiku-4-5-20251001-v1:0`, MCP Gateway → Lambda `northstar-tools`, Cedar Policy Engine), **not deployed to live production traffic**.*

#### Layer 1: Model / System

| Metric | Current / Measured Value | Calculation Method | Owner | Update Frequency | Decision Informed (Threshold → Action) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **p95 End-to-End Turn Latency** | `8.26 s` (mean `5.87 s`, p50 `6.00 s`, range `3.1–8.9 s` across 17 sessions; tool p95 `865.4 ms`) | `p95` of wall-clock turn duration (`seconds`) logged per session in `agent-cost.csv` / AgentCore runtime traces | VP of Technology (James Wu) | Every 5 minutes in prod (per eval suite in Lab 3) | If `p95 > 10.0 s` for 15 consecutive minutes (or tool p95 `> 2,000 ms`) → alert on-call (P2), cap `maxIterations` from `8` to `4`, and inspect Bedrock throttling or Lambda cold starts. |
| **Tool Call Success Rate & Service Availability** | `100%` (`15 / 15` tool calls succeeded: 11 `query_policy`, 4 `lookup_order`); prod availability target `99.5%` (8 AM–10 PM) | `(# of MCP/Lambda tool calls returning status="success") / (total tool calls)` from `agent-traces.jsonl` + Bedrock/Lambda error-free uptime | VP of Technology (James Wu) | Every 5 minutes (CloudWatch `AWS/Bedrock` & `AWS/Lambda` alarms) | If Lambda `Errors >= 3` or Bedrock `InvocationServerErrors >= 3` in 5 min (or availability `< 99.5%`) → page on-call (P1) and fail over incoming chat traffic directly to human queues. |
| **Cost per AI Interaction (Turn)** | Mean `$0.0096`/turn (`$0.0063` LLM + `$0.0033` runtime); p95 `$0.0142`/turn (`4,344` avg input / `284` avg output tokens) | `(input_tokens × input_price + output_tokens × output_price) + AgentCore_runtime_cost` averaged across sessions (`agent-cost.csv`) | CFO (Robert Hess) | Daily (AWS Cost Explorer / session logs) | If mean cost `> $0.025`/turn (or monthly LLM spend trends `> $15,000`) → tighten sliding-window truncation (`150` messages), optimize system prompt/retrieval chunk size, or cap retries per turn. |

#### Layer 2: Model / Output

| Metric | Current / Measured Value | Calculation Method | Owner | Update Frequency | Decision Informed (Threshold → Action) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Evaluation Pass & Tool Adherence Rate** | `12 / 12` (`100%`) pass rate across `happy_path` (4/4), `boundary` (2/2), `ambiguous` (2/2), `adversarial` (4/4); `0` missing or forbidden tool calls | `(# of test/QA conversations meeting rubric + required/forbidden tool rules) / (total evaluated conversations)` (`agent_eval.csv`) | Chief Data Officer (Maya Chen) | Per prompt/tool release & weekly human QA audit (100 sampled chats) | If eval pass rate `< 95%` or any adversarial jailbreak/policy hallucination occurs → block release in CI/CD, patch system prompt/retrieval (e.g., upgrade BM25 `query_policy` to embeddings to eliminate `TC-002` retries), and re-evaluate. |
| **Escalation Rate & Escalation Accuracy** | `33.3%` escalated (`4 / 12` → `66.7%` autonomous deflection); `100%` (`12 / 12`) escalation accuracy | `Escalation Rate = escalated / total`; `Escalation Accuracy = (# matching expected escalation policy) / total` (`agent_eval.csv`) | VP of Customer Experience (Priya Nair) | Daily (automated count) & weekly (audited accuracy) | If escalation rate `> 45%` for 2 consecutive days → audit retrieval failures & over-conservative escalation triggers; if `< 15%` → run emergency QA sample to catch missed policy exceptions. |
| **Cedar Policy Guardrail Compliance Rate** | `7 / 7` (`100%`) per-call tests passed (denied `$51` & `$75`; allowed `<= $50`); known stateless split-credit gap (`2 × $40 = $80`) | `(# of tool authorization calls matching Cedar policy expected decision) / (total policy test/audit calls)` (`policy-tests.json`) | Chief Privacy Officer (Sarah Okafor) | Per deployment & daily gateway audit log scan | If any single credit `> $50` is allowed OR cumulative 24-hr credit per `customer_id` exceeds `$50` → immediately disable `apply_loyalty_credit` on MCP gateway and deploy the DynamoDB stateful credit ledger fix. |

#### Layer 3: User Experience (How Customers & Human Agents Interact with the Output)

| Metric | Current / Baseline Value | Calculation Method | Owner | Update Frequency | Decision Informed (Threshold → Action) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **AI-Handled Contact CSAT Score** | Unmeasured (undeployed; target `>= 4.2 / 5.0` and within `0.2` pts of human CSAT) | Mean post-conversation customer rating (`1–5` scale) on contacts resolved autonomously by `northstar_agent` | VP of Customer Experience (Priya Nair) | Daily (rolling 7-day average) | If AI CSAT drops `< 4.0 / 5.0` (or `> 0.3` pts below human baseline) for 3 consecutive days → dial AI traffic routing back to `10%` and review bottom-decile transcripts for policy or tone failures. |
| **First-Contact Resolution (FCR) & Escalated AHT** | Unmeasured (undeployed; target `FCR >= 75%` on deflected chats and `-30%` AHT on escalated cases) | `FCR = 1 − (72-hr repeat-contact rate on AI-deflected customers)`; `Escalated AHT = mean human handle minutes on AI-escalated tickets` | VP of Customer Experience (Priya Nair) | Weekly | If 72-hr repeat-contact rate `> 20%` (false deflection) or escalated AHT fails to drop `>= 15%` after 30 days → enrich escalation handoff summary (order ID, policy citation, chat context) and refine deflection boundaries. |

#### Layer 4: Business Outcome

| Metric | Current / Baseline Value | Calculation Method | Owner | Update Frequency | Decision Informed (Threshold → Action) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Cost per Resolved Contact & Monthly Support Savings** | Unmeasured in prod (target: automate `50%` of `62%` routine share of `14,000` daily contacts ≈ `4,340` contacts/day at `~$0.01–$0.05` AI cost vs. human labor cost) | `(Total AI compute/LLM + human escalation + repeat-contact labor cost) / (unique resolved issues)` vs. pre-AI human baseline | CFO (Robert Hess) | Monthly | If fully-loaded cost per resolved contact is not `>= 30%` below human-only baseline after 90 days → halt expansion to additional contact categories and optimize token usage or escalation handoffs. |
| **Post-Support 90-Day Retention & Unauthorized Credit Leakage** | Unmeasured in prod (guardrail: `0` split-credit losses above `$50`/customer/24h; no churn increase vs. human-handled control) | `90-day retention rate` of AI-assisted customers vs. human-assisted cohort; `total $ of cumulative credits > $50/customer/24h` | CFO (Robert Hess) | Monthly (leakage weekly) | If AI-assisted 90-day churn exceeds human-assisted cohort by `> 1.0 pp` OR unauthorized credit leakage exceeds `$1,000/month` → restrict autonomous `apply_loyalty_credit` and revert affected inquiry types to human agents. |

#### Customer Service Agent — Causal Link Analysis

| Adjacent-Layer Link | Status | Justification | Experiment Required to Validate |
| :--- | :--- | :--- | :--- |
| **Model/System → Model/Output** (Turn Latency, Tool Success & Cost → Eval Pass, Escalation Rate & Guardrail Compliance) | **Assumed** *(for production)* | Although `agent-cost.csv` and `agent_eval.csv` were co-collected across the same 12 synthetic Lab 3 sessions (`eval-1` & `eval-2`), the agent is not deployed and no production pipeline measures system telemetry alongside output quality on live customer contacts. | **2-Week Shadow Mode → 5% Canary Rollout:** Log unified `session_id` traces on real incoming routine contacts joining CloudWatch latency/tool errors with LLM-as-judge + human rubric grading and escalation outcomes on the exact same population and window. |
| **Model/Output → User Experience** (Deflection/Escalation Rate & Policy Accuracy → CSAT, FCR & Escalated AHT) | **Assumed** | No live customers have interacted with `northstar_agent`, and no pipeline links agent deflection/escalation outputs to post-chat CSAT, 72-hour repeat contacts, or human AHT. | **30-Day Randomized Routing A/B Test:** Randomly assign eligible routine contacts (`order status`, `returns`, `loyalty`) 50/50 to `northstar_agent` vs. standard human queue and measure CSAT, 72-hr repeat-contact rate, and escalated AHT across both arms. |
| **User Experience → Business Outcome** (CSAT & FCR → Cost per Resolved Contact, Support Savings & Post-Support Retention) | **Assumed** | Higher autonomous deflection or CSAT does not automatically yield net cost savings or lower churn if deflected customers re-contact later, take longer when escalated, or exploit stateless split-credit rules. | **90-Day Randomized Cohort Economics Study:** Track fully-loaded support cost per unique resolved issue (AI + re-contacts + escalated AHT + credit payouts) and 90-day post-support customer retention across the A/B routed cohorts from the UX experiment. |

## 2. Unit Economics
## 3. Executive Value Scorecard
## 4. Value Methodology Note
## 5. Measurement Reflection
