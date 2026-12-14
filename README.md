# NT548 - Lab 03: Cloud-Native Microservices Observability on Kubernetes

- **Course:** DevOps Technology and Applications (NT548) - UIT
- **Author:** Truong Quang Huy (Student ID: `24520710`)
- **Repository:** [LaPhonte-1126/nt548-lab03-monitoring](https://github.com/LaPhonte-1126/nt548-lab03-monitoring)
- **Core Stack:** Kubernetes (`kind`), Cilium CNI & Ingress, `cert-manager`, Helm, Prometheus, Alertmanager, Grafana, OpenTelemetry Demo

---

## 1. Overview & System Architecture

This repository implements an end-to-end observability, alerting, and visualization stack for cloud-native microservices on Kubernetes. The system operates across four integrated layers:

1. **Application Layer (`otel-demo`):** Runs the polyglot **OpenTelemetry Demo (Astronomy Shop)** microservices alongside stateful backends (PostgreSQL, Valkey/Redis, Kafka), a Locust load generator, and `flagd` for live fault injection. Telemetry is aggregated by the OpenTelemetry Collector and exposed in Prometheus format on port `9464`.
2. **Metrics Collection & Storage (`monitoring`):** Deploys `kube-prometheus-stack` via Helm. Prometheus automatically discovers and scrapes `otel-collector` every `15s` through a custom `ServiceMonitor`, while also collecting cluster and node telemetry from `kube-state-metrics`, `node-exporter`, and `cAdvisor`.
3. **Alerting & Incident Routing (`Alertmanager`):** Continuously evaluates custom `PrometheusRule` expressions and dispatches grouped notifications simultaneously to **Slack** (Incoming Webhook) and **Gmail** (SMTP over TLS), including automated `[RESOLVED]` recovery notices.
4. **Visualization & GitOps Provisioning (`Grafana`):** Queries Prometheus to render namespace resource metrics and microservice RED (Rate, Errors, Duration) metrics. Dashboards are packaged as Kubernetes `ConfigMap` manifests labeled `grafana_dashboard: "1"` for automated sidecar loading.

```mermaid
flowchart LR
    subgraph App["Namespace: otel-demo"]
        MS["Microservices<br/>(Astronomy Shop)"] --> OTEL["OpenTelemetry Collector<br/>(:9464/metrics)"]
        FLAGD["flagd<br/>(Fault Injection)"] -.-> MS
    end

    subgraph Mon["Namespace: monitoring"]
        SM["ServiceMonitor"] --> PROM["Prometheus"]
        KSM["kube-state-metrics /<br/>node-exporter"] --> PROM
        PROM --> AM["Alertmanager"]
        PROM --> GRAF["Grafana<br/>(ConfigMap Sidecar)"]
    end

    OTEL --> SM
    AM --> SLACK["Slack Webhook"]
    AM --> GMAIL["Gmail SMTP"]
    ING["Cilium TLS Ingress<br/>(cert-manager)"] --> PROM
    ING --> AM
    ING --> GRAF
```

## 2. Repository Structure

```text
nt548-lab03-monitoring/
├── kind-config.yaml                  # Multi-node kind Kubernetes cluster specification
├── app/
│   ├── microservices.yaml            # Sample stateless microservice workload manifest
│   └── otel-values.yaml              # Resource-optimized Helm values for OpenTelemetry Demo
├── ingress/
│   ├── cluster-issuer.yaml           # cert-manager self-signed ClusterIssuer for internal TLS
│   └── monitoring-ingress.yaml       # Cilium HTTPS Ingress routing for monitoring UIs
├── monitoring/
│   ├── values.yaml                   # Helm configuration for kube-prometheus-stack
│   ├── servicemonitor.yaml           # Prometheus scrape target definition for otel-collector
│   ├── prometheus-rules.yaml         # Custom PrometheusRule alerting definitions
│   └── alertmanager-secret.yaml      # Sanitized Secret template for Slack & Gmail receivers
├── dashboards/
│   ├── cluster-namespace.json        # Grafana JSON: UIT - Cluster Resources by Namespace
│   ├── cluster-namespace-cm.yaml     # Auto-provisioned ConfigMap for Dashboard 1
│   ├── app-metrics.json              # Grafana JSON: UIT - Microservices Application Metrics
│   └── app-metrics-cm.yaml           # Auto-provisioned ConfigMap for Dashboard 2
├── scripts/
│   ├── deploy.sh                     # Automated end-to-end deployment script
│   └── cleanup.sh                    # Cluster resource teardown script
├── docs/
│   └── images/                       # Verification screenshots and report artifacts
└── README.md
```

---

## 3. Service Endpoints & Access

| Component | Namespace | Endpoint URL | Access Method |
| :--- | :--- | :--- | :--- |
| **Prometheus Web UI** | `monitoring` | `https://prometheus.nt548.local` | Cilium TLS Ingress (`/etc/hosts`) |
| **Alertmanager Web UI** | `monitoring` | `https://alertmanager.nt548.local` | Cilium TLS Ingress (`/etc/hosts`) |
| **Grafana Web UI** | `monitoring` | `https://grafana.nt548.local` | Cilium TLS Ingress (`/etc/hosts`) |
| **Astronomy Shop Storefront** | `otel-demo` | `http://localhost:8080` | `kubectl port-forward` |
| **Feature Flags (`flagd`)** | `otel-demo` | `http://localhost:8080/feature` | `kubectl port-forward` |

---

## 4. Custom Alerting Rules (`PrometheusRule`)

| Alert Rule | Severity | PromQL Condition | Duration (`for`) | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `UITMicroserviceDown` | `critical` | `(up{namespace="otel-demo"} == 0) or (kube_deployment_status_replicas_available{namespace="otel-demo"} == 0)` | `30s` | Detects unreachable collector targets or zero available deployment replicas |
| `UITMicroserviceHighErrorRate` | `warning` | `(sum by (service_name) (rate(traces_span_metrics_calls_total{namespace="otel-demo", status_code="STATUS_CODE_ERROR"}[2m])) / sum by (service_name) (rate(traces_span_metrics_calls_total{namespace="otel-demo"}[2m]))) * 100 > 5` | `1m` | Triggers when any microservice request error ratio exceeds 5% |
| `UITNodeHighCPUUsage` | `warning` | `(1 - avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[2m]))) * 100 > 80` | `2m` | Alerts when average Kubernetes node CPU utilization exceeds 80% |

## 5. Grafana Dashboards

1. **`UIT - Cluster Resources by Namespace` (`dashboards/cluster-namespace-cm.yaml`)**
   - Uses dynamic template variable `$namespace` (`label_values(kube_pod_info, namespace)`) to inspect `otel-demo`, `monitoring`, and `kube-system`.
   - Panels: **CPU Usage by Pod (Cores)**, **Memory Usage by Pod (MB)**, **Total Pods in Namespace**, and **Pod Status Breakdown**.
2. **`UIT - Microservices Application Metrics` (`dashboards/app-metrics-cm.yaml`)**
   - Tracks real-time service health derived from OpenTelemetry span metrics.
   - Panels: **Request Rate by Microservice (req/s)**, **Error Rate by Microservice (%)**, **P95 Latency by Microservice (ms)**, and **Available Microservice Replicas**.

---

## 6. Quickstart Deployment & Fault-Injection Testing

### Step 1: Configure Alertmanager Credentials
Replace the placeholder values (`<YOUR_EMAIL>@gmail.com`, `<YOUR_GMAIL_APP_PASSWORD>`, `<YOUR_SLACK_WEBHOOK_URL>`) in `monitoring/alertmanager-secret.yaml`, then apply the Secret:
```bash
kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f monitoring/alertmanager-secret.yaml
```

### Step 2: Run Automated Deployment
```bash
./scripts/deploy.sh
```

### Step 3: Verify Multi-Channel Alerting with `flagd`
1. Expose the frontend proxy locally:
   ```bash
   kubectl port-forward svc/frontend-proxy -n otel-demo 8080:8080
   ```
2. Open `http://localhost:8080/feature`, set **`paymentFailure`** from `off` to **`100%`**, and click **Save**.
3. After ~1 minute, **`UITMicroserviceHighErrorRate`** transitions to `FIRING` in Prometheus and dispatches alerts to both **Slack** and **Gmail**.
4. Revert **`paymentFailure`** back to `off` to verify automated `[RESOLVED]` recovery notifications.

### Step 4: Cleanup
```bash
./scripts/cleanup.sh
```

---

## 7. Engineering & Optimization Notes

- **Memory Footprint Optimization:** Disabled bundled sub-charts (Prometheus, Grafana, Jaeger, OpenSearch) inside `app/otel-values.yaml` to avoid duplicate monitoring stacks and save ~3.5 GB RAM on local `kind` nodes.
- **OpenTelemetry Collector Exporter:** Configured the Prometheus exporter on `0.0.0.0:9464` and aligned PromQL queries with `traces_span_metrics_calls_total` generated by `spanmetricsconnector`.
