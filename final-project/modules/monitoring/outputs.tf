output "grafana_port_forward" { value = "kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80" }
output "prometheus_port_forward" { value = "kubectl -n monitoring port-forward svc/monitoring-prometheus 9090:9090" }
