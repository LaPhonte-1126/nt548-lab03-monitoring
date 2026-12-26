#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# NT548 - Lab 03: Cloud-Native Microservices Observability on Kubernetes
# Repository: https://github.com/LaPhonte-1126/nt548-lab03-monitoring
#
# STEP-BY-STEP REPRODUCTION GUIDE:
# 1. Clone repository:
#      git clone https://github.com/LaPhonte-1126/nt548-lab03-monitoring.git
#      cd nt548-lab03-monitoring
#
# 2. Prepare Kubernetes cluster (kind), Cilium CNI/Ingress, cert-manager & /etc/hosts:
#      kind create cluster --config kind-config.yaml
#      # (Ensure Cilium Ingress Controller and cert-manager are installed)
#      echo "127.0.0.1 prometheus.nt548.local alertmanager.nt548.local grafana.nt548.local" | sudo tee -a /etc/hosts
#
# 3. Configure Secrets (Alertmanager credentials & optional Grafana password):
#      # Edit placeholders in monitoring/alertmanager-secret.yaml, then run:
#      kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
#      kubectl apply -f monitoring/alertmanager-secret.yaml
#      # Optional: export GRAFANA_ADMIN_PASSWORD='<your-password>' (otherwise defaults to prom-operator)
#      # to auto-create grafana-admin-secret referenced by monitoring/values.yaml.
#
# 4. Run automated deployment:
#      chmod +x scripts/*.sh
#      ./scripts/deploy.sh
#
# 5. Verify & test fault injection (flagd):
#      - Check pods: kubectl get pods -A
#      - Open Web UIs:
#          https://prometheus.nt548.local
#          https://alertmanager.nt548.local
#          https://grafana.nt548.local
#      - Port-forward storefront:
#          kubectl port-forward svc/frontend-proxy -n otel-demo 8080:8080
#      - Open http://localhost:8080/feature -> set paymentFailure to 100% -> Save
#      - Verify UITMicroserviceHighErrorRate becomes FIRING and notifies Slack/Gmail
#      - Revert paymentFailure to off to verify [RESOLVED] notification
#
# 6. Cleanup resources:
#      ./scripts/cleanup.sh
# ==============================================================================

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  sed -n '4,41p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
fi

echo "[1/6] Ensuring namespaces exist..."
kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace otel-demo --dry-run=client -o yaml | kubectl apply -f -

echo "[2/6] Checking monitoring Secrets..."
if ! kubectl get secret alertmanager-custom-config -n monitoring >/dev/null 2>&1; then
  echo "      Secret 'alertmanager-custom-config' not found; applying template from monitoring/alertmanager-secret.yaml..."
  kubectl apply -f monitoring/alertmanager-secret.yaml
fi
if ! kubectl get secret grafana-admin-secret -n monitoring >/dev/null 2>&1; then
  echo "      Secret 'grafana-admin-secret' not found; creating it with user 'admin'..."
  kubectl create secret generic grafana-admin-secret \
    --namespace monitoring \
    --from-literal=admin-user=admin \
    --from-literal=admin-password="${GRAFANA_ADMIN_PASSWORD:-prom-operator}"
fi

echo "[3/6] Adding and updating Helm repositories..."
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
helm repo add open-telemetry https://open-telemetry.github.io/opentelemetry-helm-charts >/dev/null 2>&1 || true
helm repo update

echo "[4/6] Applying cert-manager ClusterIssuer & Cilium TLS Ingress..."
kubectl apply -f ingress/cluster-issuer.yaml
kubectl apply -f ingress/monitoring-ingress.yaml

echo "[5/6] Deploying kube-prometheus-stack (chart 96.2.1), ServiceMonitor, Rules & Grafana Dashboards..."
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --version 96.2.1 \
  --namespace monitoring \
  -f monitoring/values.yaml \
  --wait

kubectl apply -f monitoring/servicemonitor.yaml
kubectl apply -f monitoring/prometheus-rules.yaml
kubectl apply -f dashboards/cluster-namespace-cm.yaml
kubectl apply -f dashboards/app-metrics-cm.yaml

echo "[6/6] Deploying OpenTelemetry Demo (Astronomy Shop)..."
helm upgrade --install otel-demo open-telemetry/opentelemetry-demo \
  --namespace otel-demo \
  -f app/otel-values.yaml

cat << 'NEXT_STEPS'

==============================================================================
Deployment completed! Next verification steps:
1. Check pod readiness:
     kubectl get pods -A
2. Access monitoring UIs (ensure /etc/hosts maps *.nt548.local -> 127.0.0.1):
     - Prometheus:   https://prometheus.nt548.local
     - Alertmanager: https://alertmanager.nt548.local
     - Grafana:      https://grafana.nt548.local
3. Run fault-injection alert test with flagd:
     kubectl port-forward svc/frontend-proxy -n otel-demo 8080:8080
     -> Open http://localhost:8080/feature, set paymentFailure=100%, and Save.
4. Teardown when finished:
     ./scripts/cleanup.sh
==============================================================================
NEXT_STEPS
