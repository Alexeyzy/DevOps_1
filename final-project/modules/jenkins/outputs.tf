output "namespace" {
  value = var.namespace
}

output "jenkins_url" {
  value = "http://jenkins.${var.namespace}.svc.cluster.local:8080"
}

output "port_forward_command" {
  value = "kubectl -n ${var.namespace} port-forward svc/jenkins 8080:8080"
}
