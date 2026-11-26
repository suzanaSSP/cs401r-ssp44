"""Publish Evidently drift and business metrics from S3 to Amazon CloudWatch."""

import argparse
import base64
from datetime import datetime, timezone
import json
import sys

import boto3


def latest_violations_key(s3, bucket: str) -> str:
    """Return the most recent monitoring/reports/<job>/drift_violations.json key."""
    resp = s3.list_objects_v2(Bucket=bucket, Prefix="monitoring/reports/")
    keys = [
        obj["Key"]
        for obj in resp.get("Contents", [])
        if obj["Key"].endswith("/drift_violations.json")
    ]
    if not keys:
        sys.exit(f"FATAL: no drift_violations.json found under s3://{bucket}/monitoring/reports/")
    return sorted(keys)[-1]


def _parse_scores(output_block: dict) -> list[float]:
    """Extract numeric churn probabilities from a SageMaker capture output block."""
    raw = output_block.get("data", "")
    if output_block.get("encoding") == "BASE64":
        raw = base64.b64decode(raw).decode("utf-8", errors="replace")

    scores = []
    for line in str(raw).strip().splitlines():
        for token in line.split(","):
            token = token.strip()
            if not token:
                continue
            try:
                scores.append(float(token))
            except ValueError:
                continue
    return scores


def compute_churn_alert_volume(
    s3, bucket: str, endpoint: str, variant: str | None, threshold: float
) -> tuple[int, int]:
    """Count captured predictions >= threshold under datacapture/<endpoint>/."""
    prefix = f"datacapture/{endpoint}/"
    if variant:
        prefix = f"{prefix}{variant}/"

    paginator = s3.get_paginator("list_objects_v2")
    total_predictions = 0
    alert_volume = 0

    for page in paginator.paginate(Bucket=bucket, Prefix=prefix):
        for obj in page.get("Contents", []):
            key = obj["Key"]
            if not (key.endswith(".jsonl") or key.endswith(".json")):
                continue
            body = s3.get_object(Bucket=bucket, Key=key)["Body"].read().decode("utf-8")
            for line in body.splitlines():
                line = line.strip()
                if not line:
                    continue
                try:
                    rec = json.loads(line)
                    out = rec["captureData"]["endpointOutput"]
                except (json.JSONDecodeError, KeyError, TypeError):
                    continue
                for score in _parse_scores(out):
                    total_predictions += 1
                    if score >= threshold:
                        alert_volume += 1

    return alert_volume, total_predictions


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--bucket", required=True)
    ap.add_argument("--key", default=None,
                    help="S3 key to drift_violations.json (defaults to latest report)")
    ap.add_argument("--endpoint", default="northstar-churn-prod")
    ap.add_argument("--variant", default=None,
                    help="Optional endpoint variant to scope ChurnAlertVolume (default: all)")
    ap.add_argument("--alert-threshold", type=float, default=0.5,
                    help="Churn probability cutoff for counting an alert (default: 0.5)")
    ap.add_argument("--namespace", default="NorthStar/Monitoring")
    ap.add_argument("--region", default="us-east-1")
    args = ap.parse_args()

    s3 = boto3.client("s3", region_name=args.region)
    cw = boto3.client("cloudwatch", region_name=args.region)

    key = args.key or latest_violations_key(s3, args.bucket)
    body = s3.get_object(Bucket=args.bucket, Key=key)["Body"].read()
    summary = json.loads(body)

    alert_volume, total_predictions = compute_churn_alert_volume(
        s3, args.bucket, args.endpoint, args.variant, args.alert_threshold
    )

    dims = [{"Name": "EndpointName", "Value": args.endpoint}]
    now = datetime.now(timezone.utc)

    metric_data = [
        {
            "MetricName": "DriftViolationCount",
            "Dimensions": dims,
            "Timestamp": now,
            "Value": float(summary["violation_count"]),
            "Unit": "Count",
        },
        {
            "MetricName": "DriftDetected",
            "Dimensions": dims,
            "Timestamp": now,
            "Value": 1.0 if summary["drift_detected"] else 0.0,
            "Unit": "Count",
        },
        {
            "MetricName": "CapturedRecords",
            "Dimensions": dims,
            "Timestamp": now,
            "Value": float(summary["captured_records"]),
            "Unit": "Count",
        },
        {
            "MetricName": "ChurnAlertVolume",
            "Dimensions": dims,
            "Timestamp": now,
            "Value": float(alert_volume),
            "Unit": "Count",
        },
    ]

    # Optional: publish per-feature drift metric values
    for feature, stats in summary.get("per_feature", {}).items():
        metric_data.append({
            "MetricName": f"FeatureDrift_{stats['method'].upper()}",
            "Dimensions": dims + [{"Name": "Feature", "Value": feature}],
            "Timestamp": now,
            "Value": float(stats["value"]),
            "Unit": "None",
        })

    cw.put_metric_data(Namespace=args.namespace, MetricData=metric_data)
    print(
        f"Published {len(metric_data)} metrics to {args.namespace} "
        f"(EndpointName={args.endpoint}) from s3://{args.bucket}/{key}: "
        f"drift_detected={summary['drift_detected']}, "
        f"violation_count={summary['violation_count']}, "
        f"churn_alert_volume={alert_volume}/{total_predictions} "
        f"(threshold>={args.alert_threshold})"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())