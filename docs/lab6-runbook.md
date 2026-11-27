## Lab 6: Monitoring & Drift Detection Runbook — NorthStar Retail Churn

## Task 2:
### 1. Drift Types Most Likely for This Domain

For NorthStar's retail customer churn prediction (90-day inactivity holdout window), **data drift** and **concept drift** are both highly likely, while **model degradation** is the downstream symptom when either goes unaddressed (or when upstream feature pipelines break).

1. **Data Drift (Most Likely — Immediate & Continuous):**
   * The input feature distribution $P(X)$ changes relative to the training baseline.
   * **NorthStar business drivers:**
     * **Seasonal promotions:** Flash sales, holiday campaigns, and discount events create temporary spikes in `purchase_frequency_30d`, `avg_order_value`, and `total_spend_90d`, and compress `days_since_last_purchase`.
     * **Catalog & channel changes:** Introducing new product lines, discontinuing SKUs, or shifting marketing toward e-commerce alters `category_diversity_score`, `avg_basket_size_6m`, and `online_to_store_ratio`.
     * **Economic shifts:** Inflation or discretionary spending pullbacks reduce basket sizes (`avg_order_value`) and purchase frequency across cohorts.

2. **Concept Drift (High Risk — Structural & Seasonal):**
   * **What shifts:** Even though the churn definition (no purchase in 90 days) stays constant, the conditional relationship $P(y \mid X)$ between observed features and actual churn changes.
   * **NorthStar business drivers:**
     * **Economic shifts:** Tighter household budgets can cause loyal customers to space out purchases (`days_since_last_purchase` rises from 20 to 55 days) *without* churning—or cause historically high-LTV shoppers (`total_lifetime_value`) to churn abruptly at thresholds that previously signaled retention.
     * **Seasonal promotions:** A high `purchase_frequency_30d` or `avg_order_value` during a November–December promo window carries a much higher post-holiday drop-off risk than the same feature values in a non-promotional month.
     * **Catalog changes:** Removing or repricing a core category can cause previously sticky, single-category buyers (`category_diversity_score` low, high `purchase_frequency_90d`) to leave even though their historical features look healthy.

3. **Model Degradation (Downstream Outcome):**
   * **What shifts:** Predictive performance (AUC-ROC, Precision@Top10, Recall@Top10) drops in production.
   * **Root causes:** Static model weights do not degrade on their own; degradation occurs because data drift pushes inputs into poorly calibrated regions, concept drift invalidates learned feature-to-churn splits, or upstream ETL/feature engineering jobs (`northstar-dev-transform`, `northstar-dev-feature-engineer`) emit stale or malformed features.

---

### 2. Statistical Tests Chosen & Baseline Configuration

Feature drift is evaluated in `monitoring/evidently_drift.py` (launched via `monitoring/run_evidently_job.py` on `ml.t3.medium`) against the `champion` variant of endpoint `northstar-churn-prod` (90% traffic split vs. 10% `canary`).

* **Baseline window:** The 9,999-row reference snapshot in `monitoring/baseline/baseline.csv` (matching the 11 endpoint `FEATURE_COLUMNS` from the training/reference distribution).
* **Comparison window guard:** Capture is deduplicated (`drop_duplicates()`) to remove repeated smoke-test/canary-split payloads and requires `--min-records 500` before results are considered statistically reliable (`underpowered_window: false`).
* **Dataset-level gate:** `DriftedColumnsCount(drift_share=0.3)` (flags dataset-level shift when $\ge 30\%$ of evaluated features drift).

#### Per-Feature Drift Plan (`DRIFT_PLAN`)

| Monitored Feature | Test | Baseline Window | Alert Threshold & Direction | Rationale |
| :--- | :--- | :--- | :--- | :--- |
| `days_since_last_purchase` | **PSI** | `baseline.csv` (9,999 rows) | `value > 0.2` | Primary recency signal; PSI quantifies magnitude of bin-level shifts across customer recency cohorts without over-triggering on large samples. |
| `purchase_frequency_30d` | **PSI** | `baseline.csv` (9,999 rows) | `value > 0.2` | Discrete/skewed short-term count heavily affected by seasonal promotions; PSI measures practical shift magnitude (`0.2` warning / drift trigger). |
| `avg_order_value` | **PSI** | `baseline.csv` (9,999 rows) | `value > 0.2` | Right-skewed spend metric sensitive to promotions and inflation; PSI avoids false alarms from minor noise on 9,999 baseline rows. |
| `category_diversity_score` | **KS** | `baseline.csv` (9,999 rows) | `value < 0.05` | Bounded continuous distribution ($[0, 1]$) tied to catalog changes; two-sample KS detects subtle shifts in empirical CDF shape. |
| `total_spend_90d` | **KS** | `baseline.csv` (9,999 rows) | `value < 0.05` | Continuous 90-day spend aggregate; KS detects shifts anywhere in the CDF (e.g., macro spend contraction across mid-tier buyers). |

> **Implementation note (`drift_direction`):** PSI is a distance statistic (drifts when `value > 0.2`), whereas KS returns a $p$-value (drifts when `value < 0.05`). `monitoring/evidently_drift.py::drift_direction()` handles each test's direction explicitly so KS violations do not fail silently.

*(Note: `monitoring/evidently_drift.py` also defines `customer_tenure_days`, `purchase_frequency_90d`, `purchase_frequency_180d`, `total_lifetime_value`, `avg_basket_size_6m`, and `online_to_store_ratio` in `FEATURE_COLUMNS`; if added to `DRIFT_PLAN`, continuous spend/ratio features should use KS `< 0.05` or PSI `> 0.2` depending on sensitivity needs.)*

---

### 3. Concept Drift Detection During the 90-Day Label Blind Spot

Because NorthStar defines churn using a **90-day holdout window**, true labels for predictions made today are unavailable for 3 months. To detect concept drift (and severe calibration shift) before ground truth arrives, we monitor layered proxy signals with shorter observation lags:

1. **Primary Proxy — Predicted Churn Score & `ChurnAlertVolume` Shift (Lag: Near real-time / 0–24 hours)**
   * **What we measure:** `monitoring/publish_metrics.py` computes `ChurnAlertVolume` (count of captured predictions with churn probability $\ge 0.5$) and publishes it to CloudWatch (`NorthStar/Monitoring`).
   * **How it signals concept drift:** Compare daily `ChurnAlertVolume` (and the share of scored traffic $\ge 0.5$) against historical baselines. If predicted churn rate spikes or collapses **without** a matching shift in the 5 monitored input features—or diverges sharply from observed order volume—the model's learned feature-to-score mapping is misaligned with current customer behavior.

2. **Secondary Proxy — 30-Day Early Inactivity & Repeat-Purchase Rate by Risk Decile (Lag: 14–30 days)**
   * **What we measure:** Group scored customers into predicted risk deciles (especially top 10% high-risk vs. low-risk cohorts) and measure the **30-day non-purchase rate** (or drop in `purchase_frequency_30d`) before the full 90-day window closes.
   * **How it signals concept drift:** If top-decile "high-risk" customers keep buying at near-normal rates at day 30 (e.g., holiday shoppers returning in January), or "low-risk" customers stop buying within 30 days (e.g., after a catalog/pricing change), the rank-ordering and $P(y \mid X)$ relationship have drifted 60 days before the 90-day label matures.

3. **Tertiary Proxy — Retention & Support Engagement Signals (Lag: 1–7 days)**
   * **What we measure:** Email/SMS retention-offer unsubscribe rates, coupon non-redemption rates, and negative support-ticket rates (surfaced by the Track C ReAct customer-support agent).
   * **How it signals concept drift:** A sudden rise in complaints or unsubscribes among customers scored low-risk by the churn model indicates an emerging churn driver (e.g., fulfillment or catalog dissatisfaction) not yet reflected in historical purchase features.

---

## Task 4: 

### 4. Service Level Objectives (SLOs), Error Budgets & Deployment Freeze Triggers

The table below defines the production SLOs for the NorthStar churn prediction endpoint (`northstar-churn-prod`). Monthly time budgets assume a 30-day month (43,200 minutes), and weekly evaluation budgets assume ~4 weekly samples per month (12–13 per quarter).

| SLO | Target | SLI (Good Events / Total Events) | Error Budget | Deployment Freeze Trigger |
| :--- | :--- | :--- | :--- | :--- |
| **Availability** | `99.5%` | Successful predictions / total requests | **216 minutes/month** (`0.5%` downtime, or **5,000 failed requests per 1,000,000 requests/month**) | Freeze deployments if **> 50% of the monthly budget (> 108 minutes or > 0.25% failure rate) is consumed within 7 days**, if **100% of the monthly budget (216 minutes) is exhausted**, or if 5XX/invocation errors exceed **1% for 5 consecutive minutes** (roll back canary first). |
| **Latency (p95)** | `< 20 ms` (`ModelLatency ≤ 20000` µs) | Requests completing `< 20 ms` / total requests | **5% of monthly requests** (**50,000 slow requests ≥ 20 ms per 1,000,000 requests/month**; up to **2,160 slow-p95 minutes/month** if tracked over 5-min windows) | Freeze deployments if **p95 `ModelLatency > 20,000` µs for 3 consecutive 5-minute intervals**, if **> 50% of the monthly slow-request budget (> 2.5% of requests ≥ 20 ms) is consumed before mid-month**, or if the `northstar-churn-rollback-latency` alarm (`> 200,000` µs) triggers. |
| **Prediction Quality** | `Recall@10% ≥ 0.25` on weekly sample | Weekly sample passing threshold / total weekly samples | **0 failed weekly samples/month** (max **1 failed weekly sample per quarter** / **~0.33 failed events/month** at a 90% quarterly compliance target) | Freeze challenger promotions immediately if **any 1 weekly sample drops below `Recall@10% < 0.25`** (or **2 consecutive weeks < 0.28** as an early warning) until `northstar-pipeline` retraining passes `test_recall_top10_meets_threshold`. |
| **Fairness** | Recall gap across loyalty tiers `≤ 10pp` | Weeks within fairness threshold / total weeks | **0 breached weeks/month** (max **1 breached week per quarter** / **~0.33 breached events/month** at a 90% quarterly compliance target) | Freeze challenger promotions immediately if **any weekly slice audit shows a recall gap > 10pp across adequately powered loyalty tiers** (e.g., Gold vs. aggregate, as noted in `docs/lab3-model-design.md`), until slice-balanced retraining restores parity `≤ 10pp`. |

#### Freeze & Unfreeze Governance
* **During a deployment freeze:** Only emergency rollbacks (`canary` weight $\rightarrow 0.0$, `champion` weight $\rightarrow 1.0$) or fixes directly restoring the breached SLO are permitted on `northstar-churn-prod`.
* **Exiting a freeze:** Requires the breached SLI to remain healthy for at least **24 hours** (Availability/Latency) or **1 passing weekly evaluation** (Prediction Quality/Fairness), verified by the on-call ML Engineer before resuming `northstar-pipeline` promotions.

## Task 5:

### Runbook A: Data Drift Detected (`PSI > 0.2` on `days_since_last_purchase`)

#### Detection
* **Primary Alert:** CloudWatch metric `NorthStar/Monitoring` → `FeatureDrift_PSI` (`EndpointName=northstar-churn-prod`, `Feature=days_since_last_purchase`) `> 0.2`, paired with `DriftDetected == 1` and `DriftViolationCount >= 1` published by `monitoring/publish_metrics.py` from `drift_violations.json`.
* **Secondary Signals Confirming the Failure:**
  * `CapturedRecords >= 500` and `underpowered_window == false` in `s3://northstar-dev-data-<account>/monitoring/reports/<job>/drift_violations.json`.
  * Concurrent shifts in `DriftedColumnsCount` (`>= 0.3`), `purchase_frequency_30d` (`PSI > 0.2`), or unexpected swings in `ChurnAlertVolume` (`score >= 0.5`) on the `NorthStar-AI-Platform` dashboard.
  * Recent `FAILED` runs or schema anomalies in Glue jobs `northstar-dev-transform` / `northstar-dev-feature-engineer`.

#### Triage (< 5 minutes)
* **Step 1 — Verify sample sufficiency and deduplication:** Download `drift_violations.json` from the latest `monitoring/reports/<job>/` prefix and confirm `underpowered_window` is `false` (`captured_records >= 500`) and that `monitoring/evidently_drift.py` ran against the intended variant (`champion`, not a sparse `canary` window or un-deduplicated smoke-test traffic). If `underpowered_window` is `true` (e.g., `captured_records: 1`), dismiss as a low-sample false positive and wait for `>= 500` distinct invocations.
* **Step 2 — Inspect pipeline health and data contract compliance:** Check `AWS/Glue` job status for `northstar-dev-transform` and `northstar-dev-feature-engineer` and inspect `drift_report.html` for `days_since_last_purchase` bin shifts (e.g., sentinel values like `-1`, nulls/0s, or date-parsing bugs violating `docs/lab2-data-contract.md` vs. genuine shift from seasonal promotions or macroeconomic changes).

#### Containment Options
* **Option A — Quarantine / Fix Upstream ETL Defect (choose if pipeline/schema bug):** If `days_since_last_purchase` drifted due to a broken Glue transformation or stale Feature Store ingestion, halt scheduled feature updates, fix and re-run `northstar-dev-transform` → `northstar-dev-feature-engineer`, and pause automated retention campaigns driven by `ChurnAlertVolume` so customers are not mistargeted on bad scores.
* **Option B — Freeze Promotions & Trigger Retraining (choose if genuine behavioral drift):** Leave the `champion` endpoint serving (predictions remain available, avoiding an Availability SLO breach), enforce a **Deployment Freeze** on unvalidated challengers, and trigger `northstar-pipeline` in CodePipeline to retrain on updated Feature Store snapshots while flagging downstream CRM teams that churn probabilities may be miscalibrated until the retrained model is promoted.

#### Escalation
* **Trigger for escalating beyond on-call:** `PSI > 0.2` persists across two consecutive valid monitoring windows (`>= 500` records each) with `ChurnAlertVolume` shifting `> 20%` from baseline, OR root cause is a broken upstream Glue/Feature Store pipeline outside ML model ownership.
* **Who is paged:** **Data Engineering On-Call** (for Glue/Feature Store defects) and **Lead ML Engineer + Customer Retention Product Owner** (for sustained business-driven drift requiring retraining and campaign throttling).
* **SLA for response:** **30 minutes** for pipeline-induced corruption; **4 business hours** for confirmed behavioral/seasonal drift.

#### Resolution Verification
* Confirm `northstar-dev-transform` and `northstar-dev-feature-engineer` show `SUCCEEDED` runs (if pipeline-related) and/or a newly retrained challenger passes `tests/test_data.py`, `tests/test_features.py`, and `tests/test_model.py` in `northstar-pipeline` and is promoted.
* Re-run `monitoring/run_evidently_job.py` and `monitoring/publish_metrics.py` on a fresh `>= 500`-record capture window and verify `FeatureDrift_PSI` for `days_since_last_purchase` returns to **`<= 0.2`** (`DriftDetected == 0`) and `ChurnAlertVolume` stabilizes within normal baseline range.

#### Post-Incident Actions
* **Within 24 hours:** Archive `drift_report.html` and `drift_violations.json`, record whether the cause was pipeline defect vs. seasonal/economic shift, and verify `baseline.csv` is updated if the retrained model represents a permanent regime shift.
* **Postmortem required:** **Yes**, if the drift was caused by an undetected ETL/data-contract regression or caused `Recall@10% < 0.25` / erroneous retention-campaign blasts; **No** (lightweight incident note only), if it was expected seasonal drift caught and mitigated before breaching quality SLOs.

---

### Runbook B: Inference Latency Spike (p95 > 500 ms — `ModelLatency > 500000` µs — for > 5 minutes)

#### Detection
* **Primary Alert:** `AWS/SageMaker` `ModelLatency` (Statistic: `p95`, `EndpointName=northstar-churn-prod`) **`> 500,000` µs (500 ms)** sustained for **> 5 consecutive minutes** (5 × 60s periods)—exceeding both the `< 20 ms` (`20,000` µs) p95 SLO and the `200,000` µs `northstar-churn-rollback-latency` / `NorthStarModelLatencyRollbackAlarm` threshold (`deployment/configs/rollback-alarm.json`).
* **Secondary Signals Confirming the Failure:**
  * Elevated `CPUUtilization` or `MemoryUtilization` (`> 80%`) on `champion` or `canary` in `/aws/sagemaker/Endpoints` on the `NorthStar-AI-Platform` dashboard.
  * Increased `Invocations` / `SageMakerVariantInvocationsPerInstance` approaching or exceeding `TargetValue: 1000.0` in `deployment/configs/scaling-policy.json`, or `Invocation5XXErrors` / `Invocation4XXErrors` rising on `AWS/SageMaker`.
  * Rapid burn of the **Latency (p95) Error Budget** (`> 2.5%` of monthly requests exceeding 20 ms).

#### Triage (< 5 minutes)
* **Step 1 — Isolate variant & check traffic split:** Inspect `AWS/SageMaker` `ModelLatency` split by `VariantName` (`champion` vs. `canary`) and run `aws sagemaker describe-endpoint --endpoint-name northstar-churn-prod` to see if the spike began immediately after a `canary` deployment or weight shift.
* **Step 2 — Check resource saturation, payload shape, & autoscaling:** Check `CPUUtilization`, `MemoryUtilization`, and `DesiredInstanceCount` (`MinCapacity: 1`, `MaxCapacity: 2` in `deployment/configs/scalable-target.json`) alongside invocation volume and SageMaker Data Capture logs to determine whether latency is caused by traffic saturation/scaling lag, multi-row batch payloads sent to the real-time endpoint, or container/model regression.

#### Containment Options
* **Option A — Immediate Canary Rollback (choose if `canary` variant is spiking or recently updated):** Run `bash deployment/configs/rollback-action.sh` (executes `aws sagemaker update-endpoint-weights-and-capacities` to set `canary` `DesiredWeight=0` and `champion` `DesiredWeight=1`) to restore 100% traffic to the stable `champion` with zero downtime.
* **Option B — Scale Out / Shed Non-Critical Load (choose if `champion` is saturated by traffic or oversized payloads):** Increase `MaxCapacity` / `DesiredInstanceCount` on `champion` (above the default `MaxCapacity: 2` in `deployment/configs/scalable-target.json`, subject to instance quota), enforce single-row/bounded-batch payload limits at the caller, and temporarily fall back to cached batch/Feature Store churn scores (or the Lab 3 recency baseline heuristic) for non-real-time callers until latency recovers.

#### Escalation
* **Trigger for escalating beyond on-call:** `p95 ModelLatency > 500,000` µs continues for **> 10 minutes** after canary rollback or scale-out, OR `Availability` drops below `99.5%` (`Invocation5XXErrors > 1%`), indicating endpoint/AWS infrastructure failure.
* **Who is paged:** **MLOps / SRE On-Call** (for SageMaker endpoint capacity, instance quotas, and AWS support escalation) and **Lead ML Engineer** (for model serialization/inference-code bottlenecks).
* **SLA for response:** **15 minutes** (urgent SEV-1/SEV-2 real-time SLO breach).

#### Resolution Verification
* Confirm `northstar-churn-prod` status is `InService` (via `aws sagemaker wait endpoint-in-service --endpoint-name northstar-churn-prod`).
* Verify on `NorthStar-AI-Platform` and `AWS/SageMaker` that `ModelLatency` **p95 returns below `< 20,000` µs (20 ms)** (and well below the `200,000` µs rollback alarm threshold) for at least **15 consecutive minutes**, `CPUUtilization`/`MemoryUtilization` stabilize, and `Invocation5XXErrors == 0`.

#### Post-Incident Actions
* **Within 24 hours:** Calculate total Latency Error Budget consumed during the spike; if `> 50%` of the monthly budget was burned, keep the **Deployment Freeze** active until verified stable for 24 hours and profile the offending model/container in staging before re-attempting canary rollout.
* **Postmortem required:** **Yes**—any sustained `p95 > 500 ms` breach (> 5 minutes) violates the `< 20 ms` Latency SLO by 25× and requires a blameless postmortem within 48 hours covering root cause, autoscaling/alarm tuning (`200 ms` vs. `20 ms` gap), and load-test coverage.


