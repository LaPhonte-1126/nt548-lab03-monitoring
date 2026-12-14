# NT548 - Lab 03: Hệ thống Giám sát Microservices trên Kubernetes

- **Môn học:** Công nghệ DevOps và Ứng dụng (NT548) - UIT
- **Sinh viên thực hiện:** Trương Quang Huy — MSSV: `24520710`
- **Repository:** [LaPhonte-1126/nt548-lab03-monitoring](https://github.com/LaPhonte-1126/nt548-lab03-monitoring)

---

## 1. Kiến trúc tổng thể hệ thống

Hệ thống giám sát được triển khai trên cụm Kubernetes (`kind`) sử dụng **Cilium** làm CNI & Ingress Controller kết hợp **cert-manager** cấp phát chứng chỉ HTTPS (TLS) nội bộ:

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

---

## 2. Cấu trúc thư mục dự án

```text
nt548-lab03-monitoring/
├── kind-config.yaml                  # Cấu hình cụm Kubernetes (kind)
├── app/
│   ├── microservices.yaml            # Manifest triển khai dịch vụ mẫu
│   └── otel-values.yaml              # Cấu hình tối ưu Helm chart OpenTelemetry Demo
├── ingress/
│   ├── cluster-issuer.yaml           # Cấu hình cert-manager cấp chứng chỉ TLS tự ký
│   └── monitoring-ingress.yaml       # Định tuyến HTTPS cho Prometheus, Grafana, Alertmanager
├── monitoring/
│   ├── values.yaml                   # Cấu hình Helm chart kube-prometheus-stack
│   ├── servicemonitor.yaml           # Thu thập metrics tự động từ otel-collector
│   ├── prometheus-rules.yaml         # 3 luật cảnh báo tùy chỉnh (PrometheusRule)
│   └── alertmanager-secret.yaml      # Mẫu cấu hình định tuyến cảnh báo Slack & Gmail
├── dashboards/
│   ├── cluster-namespace.json        # JSON Dashboard 1: UIT - Cluster Resources by Namespace
│   ├── cluster-namespace-cm.yaml     # ConfigMap nạp tự động Dashboard 1
│   ├── app-metrics.json              # JSON Dashboard 2: UIT - Microservices Application Metrics
│   └── app-metrics-cm.yaml           # ConfigMap nạp tự động Dashboard 2
├── scripts/
│   ├── deploy.sh                     # Script tự động triển khai toàn bộ hệ thống
│   └── cleanup.sh                    # Script dọn dẹp tài nguyên trên cụm
├── docs/
│   └── images/                       # Ảnh chụp minh chứng kết quả triển khai
└── README.md
```

---

## 3. Các dịch vụ & Địa chỉ truy cập

| Thành phần | Namespace | Địa chỉ truy cập | Ghi chú |
| :--- | :--- | :--- | :--- |
| **Prometheus Web UI** | `monitoring` | `https://prometheus.nt548.local` | Truy vấn PromQL, kiểm tra Targets & Alert Rules |
| **Alertmanager Web UI** | `monitoring` | `https://alertmanager.nt548.local` | Quản lý gom nhóm và định tuyến cảnh báo |
| **Grafana Web UI** | `monitoring` | `https://grafana.nt548.local` | Trực quan hóa 2 Dashboard tự động nạp qua ConfigMap |
| **Astronomy Shop Web** | `otel-demo` | `http://localhost:8080` | Giao diện cửa hàng mẫu (qua `kubectl port-forward`) |
| **Feature Flags (flagd)** | `otel-demo` | `http://localhost:8080/feature` | Bật/tắt kịch bản tiêm lỗi trực tiếp |

---

## 4. Cấu hình Cảnh báo (PrometheusRule)

| Tên Alert Rule | Mức độ | Biểu thức điều kiện (PromQL) | Ngưỡng thời gian (`for`) |
| :--- | :--- | :--- | :--- |
| `UITMicroserviceDown` | `critical` | `(up{namespace="otel-demo"} == 0) or (kube_deployment_status_replicas_available{namespace="otel-demo"} == 0)` | `30s` |
| `UITMicroserviceHighErrorRate` | `warning` | `(sum by (service_name) (rate(traces_span_metrics_calls_total{namespace="otel-demo", status_code="STATUS_CODE_ERROR"}[2m])) / sum by (service_name) (rate(traces_span_metrics_calls_total{namespace="otel-demo"}[2m]))) * 100 > 5` | `1m` |
| `UITNodeHighCPUUsage` | `warning` | `(1 - avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[2m]))) * 100 > 80` | `2m` |

---

## 5. Hướng dẫn triển khai & Kiểm thử

### Bước 1: Chuẩn bị thông tin xác thực Alertmanager
Điền thông tin Gmail App Password và Slack Incoming Webhook vào tệp `monitoring/alertmanager-secret.yaml` (thay thế các giá trị `<YOUR_EMAIL>@gmail.com`, `<YOUR_GMAIL_APP_PASSWORD>`, `<YOUR_SLACK_WEBHOOK_URL>`), sau đó áp dụng Secret:
```bash
kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f monitoring/alertmanager-secret.yaml
```

### Bước 2: Triển khai tự động toàn bộ hệ thống
```bash
./scripts/deploy.sh
```

### Bước 3: Kiểm thử kích hoạt cảnh báo thực tế với `flagd`
1. Mở giao diện Feature Flags tại `http://localhost:8080/feature`.
2. Chuyển cờ **`paymentFailure`** từ `off` sang **`100%`** và lưu lại.
3. Sau khoảng 1 phút, cảnh báo **`UITMicroserviceHighErrorRate`** chuyển sang trạng thái `FIRING` trên Prometheus và gửi thông báo đồng thời tới **Slack** và **Gmail**.
4. Đưa cờ **`paymentFailure`** về lại `off` để kiểm chứng thông báo khôi phục `[RESOLVED]`.

---

## 6. Kết quả trực quan hóa (Grafana Dashboards)

- **Dashboard 1 (`UIT - Cluster Resources by Namespace`):** Giám sát CPU, RAM, tổng số Pod và tỷ lệ trạng thái Pod theo biến động `$namespace`.
- **Dashboard 2 (`UIT - Microservices Application Metrics`):** Giám sát lưu lượng Request Rate (req/s), Error Rate (%), độ trễ P95 Latency (ms) và số lượng Replica khả dụng của từng microservice.
