resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.chart_version
  namespace        = var.namespace
  create_namespace = true

  values = [file("${path.module}/values.yaml")]

  wait    = true
  timeout = 900
  atomic  = true
}

resource "helm_release" "applications" {
  count     = var.enable_application ? 1 : 0
  name      = "argocd-applications"
  chart     = "${path.module}/charts"
  namespace = var.namespace

  values = [
    yamlencode({
      repository   = var.gitops_repo_url
      revision     = var.gitops_revision
      namespace    = var.app_namespace
      databaseHost = var.database_host
      databaseName = var.database_name
      databaseUser = var.database_user
      databasePort = var.database_port
    })
  ]

  depends_on = [helm_release.argocd]
}
