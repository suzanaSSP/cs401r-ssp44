# Pricing and Value for Northstar Platform

## 1. Metric Pyramid

### System 1: Churn Prediction Model Pyramid (Champion v13)

#### Model / System

| Metric | Current / Measured Value | Calculation Method | Owner | Update Frequency | Decision Informed (Threshold → Action) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **AUC-ROC (Validation)** | `0.7855` (lift 95% CI `[0.0455, 0.0839]`) | Area under ROC curve on held-out 3,000-customer validation set (`models/churn/churn_model.py` / SageMaker Pipeline evaluation) | Chief Data Officer (Maya Chen) | Per CI/CD training run & weekly retraining | If `AUC-ROC < 0.75` or 95% lift CI includes `0` → block model package approval in Model Registry and investigate feature/data regressions. |
| **p95 Inference Latency (`ModelLatency`)** | `5.28 ms` (CloudWatch Nov 27) | `p95` of `AWS/SageMaker` `ModelLatency` (`EndpointName=northstar-churn-prod`, `VariantName=champion`)| VP of Technology (James Wu) | Every 5 minutes (CloudWatch) | If `p95 > 20 ms` (`20,000 µs`) for 3 consecutive 5-min periods → page on-call (P2) and freeze deployments; if `p95 > 200 ms` (`200,000 µs`) on canary → trigger automatic canary rollback. |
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

### 2.a Published AWS Rate Card

* **Date Pulled:** December 1, 2026 (`2026-12-02T00:03:39Z` UTC)
* **AWS Price List Effective Date:** `2026-11-01T00:00:00Z` | **Region:** `us-east-1` (US East — N. Virginia)

1. **Amazon SageMaker — Real-Time Endpoint Hosting (`ml.t2.medium`, `northstar-churn-prod`)**
   ```bash
   aws pricing get-products --region us-east-1 \
     --service-code AmazonSageMaker \
     --filters \
       Type=TERM_MATCH,Field=regionCode,Value=us-east-1 \
       Type=TERM_MATCH,Field=instanceName,Value=ml.t2.medium \
       Type=TERM_MATCH,Field=component,Value=Hosting
   ```
   * `unit`: `Hrs` | `pricePerUnit.USD`: `0.0560000000` (`$0.056 / hr`)
   * `description`: `"$0.056 per Hosting ml.t2.medium hour in US East (N. Virginia)"`

2. **Amazon SageMaker — Training & Auto-Scaling Hosting (`ml.m5.large`)**
   ```bash
   aws pricing get-products --region us-east-1 \
     --service-code AmazonSageMaker \
     --filters \
       Type=TERM_MATCH,Field=regionCode,Value=us-east-1 \
       Type=TERM_MATCH,Field=instanceName,Value=ml.m5.large \
       Type=TERM_MATCH,Field=component,Value=Training
   ```
   * `unit`: `Hrs` | `pricePerUnit.USD`: `0.1150000000` (`$0.115 / hr`)
   * `description`: `"$0.115 per Training ml.m5.large hour in US East (N. Virginia)"`
   *(Note: `Field=component,Value=Hosting` returns the same rate: `"$0.115 per Hosting ml.m5.large hour in US East (N. Virginia)"`.)*

3. **Amazon SageMaker — Processing Job (`ml.t3.medium`, Evidently Drift Monitoring)**
   ```bash
   aws pricing get-products --region us-east-1 \
     --service-code AmazonSageMaker \
     --filters \
       Type=TERM_MATCH,Field=regionCode,Value=us-east-1 \
       Type=TERM_MATCH,Field=instanceName,Value=ml.t3.medium \
       Type=TERM_MATCH,Field=component,Value=Processing
   ```
   * `unit`: `Hrs` | `pricePerUnit.USD`: `0.0500000000` (`$0.05 / hr`)
   * `description`: `"$0.05 per Processing ml.t3.medium hour in US East (N. Virginia)"`

4. **Amazon SageMaker — Feature Store Online Store Reads (`USE1-FeatureStore:ReadRequestUnits`)**
   ```bash
   aws pricing get-products --region us-east-1 \
     --service-code AmazonSageMaker \
     --filters \
       Type=TERM_MATCH,Field=regionCode,Value=us-east-1 \
       Type=TERM_MATCH,Field=productFamily,Value="FeatureStore PayPerRequestThroughput" \
       Type=TERM_MATCH,Field=usagetype,Value="USE1-FeatureStore:ReadRequestUnits"
   ```
   * `unit`: `ReadRequestUnits` | `pricePerUnit.USD`: `0.0000002500` (`$0.25 / 1M RRUs`)
   * `description`: `"$0.25 per million SageMaker Feature Store read request units in US East (N. Virginia)"`

5. **Amazon Bedrock — Claude Haiku 4.5 On-Demand Inference (`us.anthropic.claude-haiku-4-5-20251001-v1:0`, Track C Agent)**
   ```bash
   aws pricing get-products --region us-east-1 \
     --service-code AmazonBedrockFoundationModels \
     --filters \
       Type=TERM_MATCH,Field=regionCode,Value=us-east-1 \
       Type=TERM_MATCH,Field=model,Value="Claude Haiku 4.5" \
       Type=TERM_MATCH,Field=feature,Value="On-demand Inference"
   ```
   * **Input (`USE1-MP:USE1_InputTokenCount-Units`):** `unit`: `1M tokens` | `pricePerUnit.USD`: `1.1000000000` (`$1.10 / 1M` tokens) | `description`: `"AWS Marketplace software usage|us-east-1|Million Input Tokens Regional"`
   * **Output (`USE1-MP:USE1_OutputTokenCount-Units`):** `unit`: `1M tokens` | `pricePerUnit.USD`: `5.5000000000` (`$5.50 / 1M` tokens) | `description`: `"AWS Marketplace software usage|us-east-1|Million Response Tokens Regional"`

6. **AWS Glue — ETL Job & Crawler Compute (`northstar-dev-transform`, `northstar-dev-feature-engineer`, `northstar-dev-raw-crawler`)**
   ```bash
   aws pricing get-products --region us-east-1 \
     --service-code AWSGlue \
     --filters \
       Type=TERM_MATCH,Field=regionCode,Value=us-east-1 \
       Type=TERM_MATCH,Field=usagetype,Value=USE1-ETL-DPU-Hour
   ```
   * `unit`: `DPU-Hour` | `pricePerUnit.USD`: `0.4400000000` (`$0.44 / DPU-Hour`; 1 DPU = 4 vCPUs + 16 GB RAM)
   * `description`: `"$0.44 per Data Processing Unit-Hour for AWS Glue ETL job"`
   * *(Crawler rate `USE1-Crawler-DPU-Hour` is identical: `"$0.44 per Data Processing Unit-Hour for AWS Glue crawler"`. Formula: `Job Cost = DPUs × (Runtime seconds / 3600) × $0.44`.)*

---

### 2.b Fully-Loaded Cost per Prediction — Churn Model (Production Scale)

* **Production Volume:** `2,100,000` active customers scored daily = **`2,100` thousand-prediction units/day** (`63,000,000` predictions per 30-day month).
* **Throughput Check:** `2,100,000 / 86,400 s = 24.3 requests/sec` average. At the champion model's measured `p95 = 5.28 ms` (~190 req/s single-threaded), a single instance handles steady-state load.

#### Component 1: Inference Compute (Persistent Real-Time Endpoint, as Architected in Labs 5–6)
* **Setup:** Persistent `northstar-churn-prod` endpoint running `1 × ml.t2.medium` 24/7 at `$0.056 / hr`.
* **Daily cost:** `1 × $0.056/hr × 24 hrs = $1.344 / day` (`$40.32 / month`)
* **Cost per 1,000 predictions:** `$1.344 ÷ 2,100 = $0.000640` per 1,000 predictions
* *(Auto-scaling production alternative: Because `ml.t2.medium` is burstable and cannot register as an Application Auto Scaling target — as observed in Lab 5 — deploying `1 × ml.m5.large` at `$0.115 / hr` costs `$2.760 / day` → `$0.001314` per 1,000 predictions.)*

#### Component 2: Amortized Training (`Training Cost ÷ Predictions Over Model Lifetime`)
* **Setup:** SageMaker Pipeline trains XGBoost on `ml.m5.large` (`$0.115 / hr` on-demand; conservative vs. managed Spot used in Lab 4).
* **Runtime & Lifetime:** Lab 4 completed in `210 s` on 10K customers; scaling conservatively to `2.1M` rows ≈ `1.0 hour` per weekly retrain (`$0.115` per run). Over a **7-day model lifetime**, the model serves `2,100,000 × 7 = 14,700,000` predictions (`14,700` thousands).
* **Daily amortized cost:** `$0.115 ÷ 7 = $0.0164 / day` (`$0.49 / month`)
* **Cost per 1,000 predictions:** `$0.115 ÷ 14,700 = $0.000008` per 1,000 predictions
* *(With monthly 30-day retraining across `63M` predictions, amortized training drops to `$0.000002` per 1,000.)*

#### Component 3: Feature Store Online Reads (1 Read per Prediction)
* **Setup:** Each prediction fetches 1 customer feature vector (11 numeric features, `< 4 KB` = `1 RRU`) from SageMaker Feature Store Online Store at `$0.25 / 1,000,000 RRUs` (`$0.00000025 / read`).
* **Daily cost:** `2,100,000 × $0.00000025 = $0.525 / day` (`$15.75 / month`)
* **Cost per 1,000 predictions:** `1,000 × $0.00000025 = $0.000250` per 1,000 predictions

#### Component 4: Data Pipeline Allocated to Churn (Glue ETL + Crawler ÷ Models Served)
* **Setup:** Daily Glue refresh scaled from Lab 6's 10K-row runtime (`120 s` transform + `214 s` feature-engineer) to `2.1M` active customers:
  * Raw Crawler (`northstar-dev-raw-crawler`): `2 DPUs × 6 min (0.10 hr) = 0.20 DPU-hrs`
  * Transform ETL (`northstar-dev-transform`): `8 DPUs × 12 min (0.20 hr) = 1.60 DPU-hrs`
  * Feature Engineering (`northstar-dev-feature-engineer`): `8 DPUs × 16.5 min (0.275 hr) = 2.20 DPU-hrs`
  * **Total Glue compute:** `4.0 DPU-hrs/day × $0.44 / DPU-Hour = $1.760 / day` (`$52.80 / month`)
* **Allocation across models served:** The Glue customer/transaction feature pipeline serves **2 models** (**System 1: Churn Prediction** and **System 2: Offer Generation**; System 3 Customer Service Agent queries live order/policy tools instead) → **50% allocated to Churn**:
  * Churn share: `$1.760 ÷ 2 = $0.880 / day` (`$26.40 / month`)
* **Cost per 1,000 predictions:** `$0.880 ÷ 2,100 = $0.000419` per 1,000 predictions

#### Fully-Loaded Churn Unit Cost Summary

| Cost Component | Daily Cost (2.1M preds) | Monthly Cost (30d) | Cost per 1,000 Predictions | Share of Total |
| :--- | ---: | ---: | ---: | ---: |
| **1. Inference Compute** (`1× ml.t2.medium`, 24/7) | `$1.344` | `$40.32` | `$0.000640` | 48.6% |
| **2. Amortized Training** (`1 hr ml.m5.large` / 7d) | `$0.016` | `$0.49` | `$0.000008` | 0.6% |
| **3. Feature Store Online Reads** (`$0.25 / 1M RRUs`) | `$0.525` | `$15.75` | `$0.000250` | 19.0% |
| **4. Glue Pipeline Allocated to Churn** (50% of 4 DPU-hrs/day) | `$0.880` | `$26.40` | `$0.000419` | 31.8% |
| **Fully-Loaded Total (`ml.t2.medium`, Lab 5–6 arch)** | **`$2.765`** | **`$82.96`** | **`$0.001317` (`$0.001` / 1,000)** | **100.0%** |
| *Production auto-scaling variant (`1× ml.m5.large`)* | *`$4.181`* | *`$125.44`* | *`$0.001991` (`$0.002` / 1,000)* | — |

**Result:** **`$0.001` per 1,000 predictions** (`$0.001317` exact) under the Lab 5–6 `ml.t2.medium` architecture, or **`$0.002` per 1,000 predictions** (`$0.001991` exact) using an auto-scaling-capable `ml.m5.large` endpoint. Inference compute (`48.6%`) and the shared Glue pipeline (`31.8%`) dominate total cost, while amortized XGBoost training (`0.6%`) is negligible.

---

### 2.c Full NorthStar Platform Monthly Cost Estimate (All Three AI Systems)

*Taxonomy note: All AWS Glue ETL & Crawler compute (`$52.80/mo`, 100% of the shared pipeline) is placed **once** in Row 3 (**Data pipeline, storage and transfer**) — not in either compute row. All rates reconcile directly to Section 2.a (pulled December 1, 2026) and Section 2.b.*

| Category | Monthly Cost ($) | Share of Total | Stated Assumption |
| :--- | ---: | ---: | :--- |
| **Compute (training)** | `$5.09` | 0.0% | Churn weekly XGBoost retrain on `ml.m5.large` (`1 hr/wk × 30/7 × $0.115/hr = $0.49`, matching 2.b) + `40 hrs/mo` of experimentation, hyperparameter sweeps, and offline eval runs on `ml.m5.large` (`$4.60`). Claude Haiku 4.5 is consumed via API (Row 4), not fine-tuned. |
| **Compute (inference)** | `$3,332.48` | 9.0% | **System 1 (Churn):** `1× ml.t2.medium` 24/7 (`$40.32/mo`, matching 2.b; upgrading to `2× ml.m5.large` HA would add only `+$125/mo`). **System 2 (Offer RAG):** OpenSearch Serverless vector index (`4 OCUs × $0.24/hr × 720 hrs = $691.20/mo`) + Lambda/API Gateway (`$20/mo`). **System 3 (CS Agent):** Bedrock AgentCore runtime at Lab 3 measured `$0.0033/turn × 781,200 turns/mo` (`260,400` routine contacts/mo = `62%` of `14,000/day × 30d`, averaging `3` turns/contact) = `$2,577.96/mo` + `northstar-tools` Lambda (`~687K` tool calls ≈ `$3.00/mo`). |
| **Data pipeline, storage and transfer** | `$206.12` | 0.6% | **AWS Glue ETL & Crawler (100% counted here only):** `4.0 DPU-hrs/day × $0.44 × 30d = $52.80/mo` (2.b allocates 50% = `$26.40/mo` to Churn). **SageMaker Feature Store:** Online reads (`$15.75/mo` Churn + `$0.23/mo` Offer Gen) + daily writes (`2.1M/day × 30d × $1.25/1M = $78.75/mo`) + Online storage (`~1.1 GB × $0.45 = $0.50/mo`). **S3 & Streaming:** `500 GB` S3 Standard (`$11.50/mo`) + Kinesis clickstream (`2 shards × $0.015/hr × 720 = $21.60/mo`) + data transfer (`$25.00/mo`). |
| **Third-party APIs and services (Bedrock)** | `$7,428.12` | 20.0% | **Claude Haiku 4.5 Regional (`$1.10/1M` in, `$5.50/1M` out):** **System 2 (Offer Gen):** `900,000` offers/mo (`~210K/wk` top-10% cohort) × (`1,500` in + `200` out tokens) = `$2,475.00/mo`. **System 3 (CS Agent):** `781,200` turns/mo × Lab 3 measured average (`4,344` in + `284` out tokens = `$0.006340/turn`) = `$4,953.12/mo`. |
| **Human labor (estimate at `$80/hr`)** | `$25,600.00` | 68.8% | `320 hrs/month` (`2.0 FTEs` across all 3 systems): `140 hrs` ML Engineering (retraining, prompt/RAG tuning, drift triage, A/B experiments) + `120 hrs` Data & Platform Engineering (Glue/Feature Store, CI/CD, on-call) + `60 hrs` Human QA & Governance (weekly 100-chat agent QA audits, Cedar policy reviews, executive reporting). |
| **Platform and tooling** | `$658.75` | 1.8% | SageMaker Studio (`2` engineers × `80 hrs/mo × $0.05/hr` on `ml.t3.medium` = `$8.00/mo`) + Evidently drift processing (`30 min/day × 30d × $0.05/hr = $0.75/mo`) + Managed SageMaker MLflow tracking server (`~$350.00/mo`) + CloudWatch logs/dashboards/alarms, CodeBuild/CodePipeline CI/CD, KMS, SNS/PagerDuty (`~$300.00/mo`). |
| **Total** | **`$37,230.56`** | **100.0%** | **Total non-labor AWS & tooling spend = `$11,630.56/mo` (`13.7%` of budget); total fully-loaded spend = `$37,230.56/mo` (`43.8%` of budget).** |

#### Budget Comparison & Strategic Implications (vs. `$85,000/month` Budget)

At **`$37,231/month`** (**43.8%** of NorthStar's `$85,000/month` AI platform budget — and only **`$11,631/month`**, or **13.7%**, in AWS cloud and API spend), the full three-system platform sits **`$47,769/month` under budget**. That large gap is a **key architectural finding**, not a modeling error, and it tells NorthStar exactly which decisions actually matter:

1. **Stop micro-optimizing tabular ML infrastructure:** All Churn compute (`$40.32/mo` endpoint + `$5.09/mo` training) and Glue ETL (`$52.80/mo`) combined total `< $100/month` (`< 0.3%` of total spend). Spending even 20 hours of `$80/hr` engineering time (`$1,600`) to shave `$50/month` off SageMaker instances has a 32-month payback. NorthStar should immediately upgrade `northstar-churn-prod` from burstable `ml.t2.medium` to `2× ml.m5.large` (`+$125/mo`) to gain Application Auto Scaling and high availability.
2. **Engineering productivity (`68.8%` of total cost) is the #1 cost lever:** Human labor (`$25,600/mo`) exceeds the entire AWS + Bedrock bill by more than 2×. Decisions that reduce ongoing manual toil — automated CI/CD gates, automated drift/canary rollback, and unified logging — create far greater economic return than cloud instance tuning.
3. **LLM token efficiency & model routing are the only cloud costs that can blow the budget:** Bedrock (`$7,428/mo`) plus AgentCore runtime (`$2,578/mo`) already represent **86.0%** of all cloud spend while using Claude Haiku 4.5. Switching to a 5–10× more expensive frontier model, allowing unbounded conversation history (`4,344` input tokens/turn today), or permitting extra tool retries (like the BM25 `TC-002` retry) could swing monthly cloud spend by `$20K–$50K/month`. Prompt caching, concise retrieval chunks, and routing simple lookups to smaller models or deterministic APIs are high-leverage decisions.
4. **Invest the `$47.8K/month` budget headroom in causal validation and risk controls:** NorthStar's real financial exposure is not AWS spend — it is **giving 20% retention discounts to non-churners** (margin erosion) and **unauthorized split-credit payouts** in the customer service agent. Using a fraction of the budget headroom to build proper randomized holdout tracking, upgrade `query_policy` from BM25 to vector search, and add a DynamoDB stateful credit ledger protects millions in margin against a few hundred dollars of compute.

---

### 2.d One Cost Optimization — Quantified Impact, Operational Tradeoffs & Lab 6 SLO Check

#### Optimization: Replace the Persistent Real-Time Churn Endpoint with Daily SageMaker Batch Transform
Replace the 24/7 `northstar-churn-prod` real-time endpoint (`1× ml.t2.medium`) and per-prediction SageMaker Feature Store Online Store reads with a **daily SageMaker Batch Transform job on `1 × ml.m5.large`** (`USE1-Tsform:ml.m5.large`, `$0.115 / hr` per AWS Pricing API pulled December 1, 2026: `"$0.115 per BatchTransform Job ml.m5.large hour in US East (N. Virginia)"`), reading the daily Glue feature table directly from S3 Offline Store and writing scored customer probabilities back to S3/CRM.

#### Quantified Savings & Arithmetic (at 2.1M Customers Scored Daily)

* **Current monthly cost (serving + online reads, from Section 2.b):**
  * Persistent `1× ml.t2.medium` endpoint (24/7): `1 × $0.056/hr × 24 hrs × 30 days = $40.32 / month`
  * Feature Store Online Store reads (`1 RRU/pred`): `2,100,000 × 30 × ($0.25 / 1,000,000) = $15.75 / month`
  * **Current serving + read subtotal:** **`$56.07 / month`** *(or `$98.55 / month` on `1× ml.m5.large`)*
  * **Current fully-loaded Churn total (incl. `$0.49` training + `$26.40` Glue share):** **`$82.96 / month`** (`$0.001317` per 1,000 predictions)
* **Optimized monthly cost (Daily Batch Transform):**
  * Daily Batch Transform on `1× ml.m5.large` (`~15 min = 0.25 hr/day` to score 2.1M rows): `0.25 hr/day × 30 days × $0.115/hr = 7.5 hrs × $0.115 = $0.86 / month`
  * Feature Store Online Store reads: **`$0.00 / month`** (reads offline Parquet directly from S3)
  * **Optimized serving + read subtotal:** **`$0.86 / month`**
  * **Optimized fully-loaded Churn total (training `$0.49` + Glue `$26.40` unchanged):** **`$27.76 / month`** (`$0.000441` per 1,000 predictions)

| Scope | Current Cost | Optimized Cost | Dollar Saving | % Saving |
| :--- | ---: | ---: | ---: | ---: |
| **Churn Serving + Feature Reads (monthly)** | `$56.07` | `$0.86` | **`$55.21 / mo`** (`$662 / yr`) | **`98.5%`** |
| **Fully-Loaded Churn Total (monthly)** | `$82.96` | `$27.76` | **`$55.21 / mo`** (`$662 / yr`) | **`66.5%`** |
| **Fully-Loaded Cost per 1,000 Predictions** | `$0.001317` | `$0.000441` | **`$0.000876 / 1k`** | **`66.5%`** |
| *Sensitivity: vs. `1× ml.m5.large` endpoint* | *`$98.55`* | *`$0.86`* | *`$97.69 / mo` (`$1,172 / yr`)* | *`99.1%`* |

#### Operational Tradeoffs Accepted
1. **Up to 24-hour score staleness (loss of event-driven re-scoring):** Predictions are refreshed once per day rather than on demand. NorthStar can no longer re-score a customer mid-session after a real-time negative event (e.g., a damaged delivery or frustrated Track C customer service chat, which was the rationale for real-time serving in `docs/lab5-deployment-plan.md`).
2. **Monitoring & Data Capture re-engineering:** SageMaker Real-Time Data Capture (`datacapture/northstar-churn-prod/`) no longer runs. Both `monitoring/evidently_drift.py` and `monitoring/publish_metrics.py` must be repointed to read daily Batch Transform inputs/outputs in S3, and endpoint CloudWatch alarms (`Invocation5XXErrors`, `ModelLatency`) must be replaced with batch job-failure and freshness alarms.
3. **Loss of live canary traffic splitting:** Instant 90/10 canary splits and zero-downtime weight rollbacks (`update-endpoint-weights-and-capacities`) are no longer possible; challenger models must instead run as parallel shadow batch jobs before swapping the scheduled production transform job.

#### Check Against All Four Lab 6 SLOs (`docs/lab6-runbook.md`, Task 4)

| Lab 6 SLO | Lab 6 Target | Survives Batch Transform? | Operational Impact |
| :--- | :--- | :--- | :--- |
| **1. Availability** | `99.5%` successful requests / total requests (`216 min/mo` budget) | **INVALIDATED (must be rewritten)** | There is no persistent HTTP endpoint serving synchronous requests. The SLI must be replaced with **batch job completion reliability** (e.g., 100% of daily/weekly scoring jobs finish before the Monday 6 AM ET campaign cutoff, with automated retries). |
| **2. Latency (`p95`)** | `< 20 ms` (`ModelLatency ≤ 20,000 µs`) | **INVALIDATED** | A `~15-minute` daily batch job with up to 24-hour score staleness fundamentally violates a `< 20 ms` per-request latency commitment; `northstar-churn-latency-p95-p2` and `northstar-churn-rollback-latency` alarms no longer apply. |
| **3. Prediction Quality** | `Recall@10% ≥ 0.25` on weekly sample | **SURVIVES** | Batch Transform runs the exact same champion XGBoost v13 artifact on the same 11-feature schema, producing identical scores and top-10% recall. |
| **4. Fairness** | Recall gap `≤ 10pp` across loyalty tiers | **SURVIVES** | Loyalty-tier slice parity depends on training data and model weights, not serving mode; weekly slice audits continue unchanged. |

**Architectural takeaway (connecting back to Section 2.c):** Catching these two invalidated SLOs before implementation is essential. Although Batch Transform eliminates **98.5%** of churn serving cost (`66.5%` of churn unit cost), `$55.21/month` is only **`0.15%`** of NorthStar's `$37,231/month` platform spend. NorthStar should only adopt Batch Transform if Marketing confirms it solely needs scheduled Monday 6 AM ET batch lists (as stated in `northstar-scenario-overview.md`) **and** formally retires the Lab 6 real-time Latency and Availability SLOs in favor of a batch-freshness SLA — not merely to save `$55/month`.


## 3. Executive Value Scorecard

### NorthStar AI Platform — Q4 2026 Value Scorecard

#### Platform Summary
Platform includes a model that predicts customer churn and an agent for customer service. Because 18% of customers churn yearly, the Customer Churn Prediction model was built to enable proactive outreach before churn occurs, targeting the top 10% highest-risk customers with retention offers. To automate 50% of routine customer service contacts, the agent for customer service was built. Estimated full-platform cost is $37.2K/month (43.8% of the $85K/month budget), while live business impact remains unmeasured for both systems.

#### Systems in Production
| System | Business Metric | Current Performance | vs. Target | Status |
|--------|----------------|---------------------|------------|--------|
| Churn Prediction |12-Month Customer Churn Rate (and Incremental Retained LTV) | Unmeasured in prod (18% pre-AI baseline; no live campaign cohort yet). Proxy: Champion v13 AUC 0.7855, Precision@10% 71.67%, Recall@10% 32.58%, p95 5.28 ms, 0 drift violations. |	Target: 14% (-4 pp / up to $28.56M gross LTV saved). Not yet measurable — requires 90-day/12-month holdout test. |  Watch |
| Customer Service Agent |Routine Contact Automation Rate (and Support Cost per Resolved Contact / CSAT) |Not deployed (0% live automation; live CSAT & AHT unmeasured). Offline Lab 3 proxy: 66.7% deflection (8/12), 100% eval & escalation accuracy, $0.0096/turn, p95 8.26 s. |	Target: Automate 50% of routine contacts (~4,340/day) & -30% escalated AHT. Offline deflection (66.7%) is above 50%, but blocked by stateless split-credit loophole (2 × $40 = $80) | Action Required|

#### Can We Hit the Stated Target?
Currently, the model has a recall@10% of 0.3258, which means it catches 32.58% of true churners, which is 123,152 out of the 378000. To hit the state target of moving churning customers from 18% to 14%, the Churn predictor model would have to save 84000 customers from churning per year. From the customers the model is catching, 84000 is 68.2% (84000/123152), so it would need to save 68.2% of predicted customers. 

Currently, the method to save churning customers is by sending offers. In the optimist target redemption of 12%, 14778 customers are saved (123,152 * 0.12) which is far from the 84000 customers needed to be saved, and that only decreases the churning percentage from 18% to 17.3%. 

In summary, the model cannot hit the goal. Closing that gap would require targeting beyond the top 10%, running multiple non-overlapping 90-day intervention waves across the year, or pairing offers with stronger retention levers.

In spite of missing the 14% goal, saving 14778 customers saves ~$5 million, which dwarfs the ~$447k/yr platform cost. The problem may be unrealistic target rather than a bad model. 

#### Attribution
- Churn: Randomly hold out 10%–20% of the top-10% flagged customers (score >= 0.73) from receiving retention offers and compare 90-day / 12-month retention and net LTV (treatment − holdout).

- Customer Service Agent: Randomly route eligible routine contacts (50/50) to northstar_agent vs. human agents over the same window and compare cost per resolved contact, CSAT, and 72-hr repeat-contact rate.

Currently, I have low confidence because all 6 causal links in section 1 are assumed. Agent hasn't been deployed yet and zero holdout experiments have run. 

#### Investment Recommendation
| System | Recommendation | Rationale |
|--------|----------------|-----------|
| Churn Prediction | **Expand** *(gated on 90-day holdout)* | Champion v13 is strong technically and still strongly ROI-positive (`~$5M` gross LTV at `12%` redemption vs. `~$447K/yr` platform cost), but a single top-10% pass caps reachable churners at `123,152`. First run the 90-day randomized holdout to validate incremental retention and retrain to close the Gold (`15.4%`) / Silver (`19.5%`) slice recall gap; once validated, expand targeting beyond the top 10% (e.g., top 20–30%) and integrate personalized offer targeting (System 2) to lift conversion. |
| Customer Service Agent | **Redesign** *(targeted fixes before pilot)* | Offline evals are promising (`100%` pass/escalation accuracy, `66.7%` deflection, `$0.0096/turn`) and automating `50%` of routine contacts (`~4,340/day`) offers substantial support-labor savings, not just churn impact. Add a DynamoDB 24-hour stateful credit ledger to close the stateless Cedar split-credit loophole (`2 × $40 = $80 > $50` cap) and upgrade `query_policy` from BM25 to vector embeddings to remove `TC-002` retries, then run a randomized `5% → 25%` canary pilot. |

#### Open Questions
- Measure the impact of Customer service agent, whether it's saving cost, labor, and whether it's useful for customers. A/B testing would be ideal for this case, where one group speaks with a human agent while the other group speaks with the AI agent, and user experience questions evaluate the experience. 

## 4. Value Methodology Note
### Churn Prediction Model

| Field | Value |
|-------|-------|
| 1. System name | Prediction Model|
| 2. Business objective | Reduce customer churn from 18% to 14%|
| 3. Value dimension (efficiency / revenue / risk / experience) | Revenue: $340 LTV for every retained customer |
| 4. Primary metric | 12-Month Customer Churn Rate / Incremental Retention Rate |
| 5. Guardrail metrics (>=2) | (1) Retention campaign unsubscribe/opt-out rate (`< 2.0%` per weekly send) to catch false-positive fatigue. (2) Loyalty-tier fairness recall gap (`<= 10pp` across tiers) and discount margin erosion on non-churners. |
| 6. Attribution method | Randomized controlled trial (intent-to-treat holdout) splitting the top-10% flagged cohort  into treatment (retention offer) vs. control (no offer)|
| 7. Counterfactual | What the 90-day and 12-month churn rate of the top-10% flagged customers would have been without AI-triggered retention offers. Estimated directly by a `10%–20%` randomly held-out control group from the same top-decile cohort. |
| 8. Measurement window | Continuous 12-month cohort tracking with rolling 90-day checkpoints aligned to the model's 90-day churn prediction horizon. |
| 9. Time to observe outcome | `90 days` for the first realized churn read (matching the 90-day inactivity definition) and `12 months` to verify the full annual churn target (`18% → 14%`). |
| 10. Confidence level (Low / Medium / High) | Currently Low. Rises to High once the proposed 10%–20% randomized holdout completes its 90-day/12-month window. |
| 11. Known confounders | Retail seasonality (Q4 holiday spikes vs. Q1 slumps), store-wide promotions, competitor pricing, and promo-code sharing between treatment and holdout groups. Randomization controls for seasonality and macro shifts, while single-use customer-locked offer codes limit spillover. |
| 12. Financial conversion logic | `Net Value = (Incremental Retained Customers × $340 LTV) − (Offer Discount Cost on All Redeemers + Campaign & ML Platform Cost)`. Reconciles directly to NorthStar's `$128.5M` churn baseline (`2.1M × 18% × $340`) and Section 2 platform costs (`$83/mo` churn share; `$37.2K/mo` full platform). |
| 13. Metric owner and review cadence | **VP of Marketing (David Park)** owns `12-Month Customer Churn Rate` (reviewed monthly), and **CFO (Robert Hess)** owns `Incremental Retained LTV` (reviewed quarterly alongside **CDO Maya Chen**). |

## 5. Measurement Reflection

The two weakest measurement assumptions in my metric pyramid are 
- **(1) Churn `User Experience → Business Outcome`** (*Offer Redemption → 12-Month Churn Rate & Net LTV*), which assumes offer redeemers would have churned without an offer rather than cannibalizing margin as "sure things.

- **(2) Customer Service Agent `Model/Output → User Experience`** (*Autonomous Deflection → CSAT & FCR*), which assumes non-escalation means resolution rather than abandonment or repeat contact ("false deflection").

 To test the **Churn link**, I would run a **90-day randomized intent-to-treat holdout** on the `210,000` top-decile (`score >= 0.73`) customers (`~41.4%` baseline 90-day retention). Detecting a `+2 pp` retention lift (`α = 0.05`, `80%` power) requires **`n ≈ 9,600` per arm** (`19,200` total); holding out `10%` (`21,000` control vs. `189,000` treatment) is well powered. We measure 90-day realized retention (`treatment − control`) and net LTV minus discount cost; success requires `>= +2 pp` lift (`p < 0.05`) and positive net margin (`saved × $340 > discount cost`).

To test the **Agent link**, I would run a **14-to-30-day randomized A/B routing test** on eligible routine contacts (`8,680/day`), assigning customers to `northstar_agent` vs. human agents. At `80%` baseline 72-hour First-Contact Resolution (FCR), detecting a `3 pp` drop (`α = 0.05`, `80%` power) requires **`n ≈ 3,000` per arm** (`6,000` total — ~2 weeks at a 5%–10% canary ramp). We measure post-chat CSAT (`1–5`) and 72-hour repeat-contact rate; success requires CSAT `>= 4.0` (within `0.2` pts of humans) and repeat-contact rate `< 20%`.

The least observed layer as built is **Layer 4: Business Outcome** (alongside Layer 3), with zero live pipelines — only Layers 1–2 are instrumented. Missing data includes persisted weekly `customer_id` holdout logs, Salesforce redemption/unsubscribe events, 90-day POS/Shopify orders, and post-chat CSAT/re-contact logs. Capturing it requires logging scored cohorts to S3/Iceberg, building a Glue attribution join across CRM and POS/Shopify data, adding a `session_id` CSAT webhook, and publishing KPIs to CloudWatch — roughly **2–4 weeks of engineering** (1 Data + 1 ML Engineer), plus **90 days of observation lag** for the first churn readout.