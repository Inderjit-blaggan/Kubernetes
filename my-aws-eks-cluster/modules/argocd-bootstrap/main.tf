terraform {
  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.15"
    }
  }
}

resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.argocd_version
  namespace        = var.namespace
  create_namespace = true

  set {
    name  = "server.service.type"
    value = "ClusterIP"
  }

  set {
    name  = "global.securityContext.runAsNonRoot"
    value = "true"
  }
}


# Root Application (apps of apps). Created only once gitops_repo_url is set.
resource "helm_release" "root_app" {
  count = var.gitops_repo_url == "" ? 0 : 1

  name      = "gitops-root"
  chart     = "${path.module}/charts/root-app"
  namespace = var.namespace

  set {
    name  = "repoURL"
    value = var.gitops_repo_url
  }

  set {
    name  = "targetRevision"
    value = var.gitops_target_revision
  }

  set {
    name  = "path"
    value = var.gitops_path
  }

  depends_on = [helm_release.argocd]
}
