output "namespace" {
  value = var.namespace
}

output "port_forward_command" {
  value = "kubectl -n ${var.namespace} port-forward svc/argocd-server 8081:443"
}
