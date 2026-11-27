import json
import os
import mlflow

APP_ARN = os.environ["MLFLOW_TRACKING_ARN"]
mlflow.set_tracking_uri(APP_ARN)
mlflow.set_experiment("northstar-drift")

with open("monitoring/reports/drift_violations.json") as f:
    v = json.load(f)

with mlflow.start_run(run_name="champion-drift"):
    mlflow.log_params({
        "variant": v.get("variant", "champion"),
        "baseline_records": v["baseline_records"],
        "captured_records": v["captured_records"],
        "underpowered_window": v["underpowered_window"],
    })
    mlflow.log_metric("violation_count", v["violation_count"])
    for feat, info in v.get("results", {}).items():
        if isinstance(info, dict) and "value" in info:
            mlflow.log_metric(f"{info.get('method', 'metric')}_{feat}", info["value"])
    mlflow.log_artifact("monitoring/reports/drift_report.html")
