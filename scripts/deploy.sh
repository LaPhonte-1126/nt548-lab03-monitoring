#!/usr/bin/env bash
set -e
echo "[1/4] Applying Ingress & TLS..."
kubectl apply -f ingress/cluster-issuer.yaml
kubectl apply -f ingress/monitoring-ingress.yaml
echo "[2/4] Installing kube-prometheus-stack..."
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack -n monitoring --create-namespace -f monitoring/values.yaml
echo "[3/4] Installing OpenTelemetry Demo..."
helm upgrade --install otel-demo open-telemetry/opentelemetry-demo -n otel-demo --create-namespace -f app/otel-values.yaml
echo "[4/4] Applying ServiceMonitor, Rules & Dashboards..."
kubectl apply -f monitoring/servicemonitor.yaml
kubectl apply -f monitoring/prometheus-rules.yaml
kubectl apply -f dashboards/cluster-namespace-cm.yaml
kubectl apply -f dashboards/app-metrics-cm.yaml
echo "Done!"
