# NT548 - Lab 03: Kubernetes Monitoring System

- **Môn học:** Công nghệ DevOps và Ứng dụng (NT548)

## Kiến trúc hệ thống
- `otel-demo`: OpenTelemetry Demo (Astronomy Shop) xuất metrics qua cổng `9464`.
- `monitoring`: `kube-prometheus-stack` (Prometheus, Alertmanager tích hợp Slack & Gmail, Grafana tự động nạp Dashboard qua ConfigMap) truy cập qua Cilium TLS Ingress.

## Cấu trúc thư mục
- `kind-config.yaml`: Cấu hình cụm Kubernetes (kind)
- `app/`: `microservices.yaml`, `otel-values.yaml`
- `ingress/`: `cluster-issuer.yaml`, `monitoring-ingress.yaml`
- `monitoring/`: `values.yaml`, `servicemonitor.yaml`, `prometheus-rules.yaml`, `alertmanager-secret.yaml`
- `dashboards/`: `cluster-namespace.json`, `cluster-namespace-cm.yaml`, `app-metrics.json`, `app-metrics-cm.yaml`
