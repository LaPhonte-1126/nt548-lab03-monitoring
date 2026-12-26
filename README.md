# NT548 - Lab 03: Cloud-Native Microservices Observability on Kubernetes

- **Course:** DevOps Technology and Applications (NT548) - UIT
- **Repository:** [LaPhonte-1126/nt548-lab03-monitoring](https://github.com/LaPhonte-1126/nt548-lab03-monitoring)

## 1. Architecture Overview

End-to-end observability stack on Kubernetes (`kind`) using `kube-prometheus-stack` (`96.2.1`, App Version `v0.95.2`), secured with **Cilium Ingress** and **cert-manager** (TLS):

```mermaid
flowchart LR
    subgraph App["Namespace: otel-demo"]
        MS["Astronomy Shop<br/>Microservices"] --> OTEL["OTel Collector<br/>(:9464/metrics)"]
        FLAGD["flagd<br/>(Fault Injection)"] -.-> MS
    end

    subgraph Mon["Namespace: monitoring"]
        SM["ServiceMonitor"] --> PROM["Prometheus"]
        KSM["kube-state-metrics /<br/>node-exporter"] --> PROM
        PROM --> AM["Alertmanager"]
        PROM --> GRAF["Grafana<br/>(ConfigMap Sidecar)"]
    end

    OTEL --> SM
    AM --> SLACK["Slack"] & GMAIL["Gmail"]
    ING["Cilium TLS Ingress"] --> PROM & AM & GRAF
```

## 2. Repository Structure

```text
nt548-lab03-monitoring/
├── kind-config.yaml              # kind cluster configuration
├── app/                          # Microservices & OTel Demo Helm values
├── ingress/                      # cert-manager ClusterIssuer & TLS Ingress
├── monitoring/                   # kube-prometheus-stack (96.2.1) values, ServiceMonitor, Rules & Secret template
├── dashboards/                   # Grafana JSON exports & auto-provisioned ConfigMaps
├── scripts/                      # Automated deploy.sh & cleanup.sh
└── docs/                         # Final report (.docx/.txt) & verification screenshots
```

## 3. Service Endpoints

| Component | Namespace | URL | Access |
| :--- | :--- | :--- | :--- |
| **Prometheus** | `monitoring` | `https://prometheus.nt548.local` | Cilium TLS Ingress |
| **Alertmanager** | `monitoring` | `https://alertmanager.nt548.local` | Cilium TLS Ingress |
| **Grafana** | `monitoring` | `https://grafana.nt548.local` | Cilium TLS Ingress |
| **Storefront / `flagd`** | `otel-demo` | `http://localhost:8080` (`/feature`) | `kubectl port-forward` |

## 4. Alerting Rules & Dashboards

- **Custom `PrometheusRule` (`monitoring/prometheus-rules.yaml`):**
  - `UITMicroserviceDown` (`critical`, `30s`): Collector unreachable (`up == 0`) or zero available replicas.
  - `UITMicroserviceDegraded` (`warning`, `1m`): Available replicas below desired spec or excessive container restarts (`> 2` in `5m`).
  - `UITMicroserviceHighErrorRate` (`warning`, `1m`): Service request error rate `> 5%`.
  - `UITNodeHighCPUUsage` (`warning`, `2m`): Cluster node CPU utilization `> 80%`.
- **Grafana Dashboards (`dashboards/*-cm.yaml`, labeled `grafana_dashboard: "1"`):**
  - `UIT - Cluster Resources by Namespace`: Pod CPU, memory, count, and status breakdown (`$namespace`).
  - `UIT - Microservices Application Metrics`: Request rate, error rate, P95 latency, and available replicas.

## 5. Environment Setup, Deployment & Verification

1. **Environment Setup:** Create cluster (`kind create cluster --config kind-config.yaml`), install **Cilium CNI** (with Ingress Controller enabled) and **cert-manager**, then map `prometheus.nt548.local`, `alertmanager.nt548.local`, and `grafana.nt548.local` to `127.0.0.1` in `/etc/hosts`.
2. **Configure Secret & Deploy:** Fill credentials in `monitoring/alertmanager-secret.yaml`, apply it to `monitoring`, and run `./scripts/deploy.sh`.
3. **Verify Deployment & Alerts (`flagd`):**
   - Check pods (`kubectl get pods -A`) and confirm `otel-demo-monitor` is `UP` at `https://prometheus.nt548.local/targets`.
   - Port-forward `svc/frontend-proxy` (`8080:8080`), set `paymentFailure` to `100%` at `/feature`, verify `UITMicroserviceHighErrorRate` reaches `FIRING` on Slack/Gmail, then revert to `off` for `[RESOLVED]`.
4. **Cleanup:** Run `./scripts/cleanup.sh`.

> **Optimization Note:** Disabled bundled Prometheus/Grafana/Jaeger/OpenSearch in `app/otel-values.yaml` (~3.5 GB RAM saved) and scraped `otel-collector` on port `9464` (`traces_span_metrics_calls_total`).
