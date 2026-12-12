# DevOps — Lesson 8-9

CI/CD для Django з використанням Terraform, AWS EKS, ECR,
Jenkins, Kaniko, Helm та Argo CD.

## CI/CD

GitHub → Jenkins → Kaniko → ECR
                 → GitOps → Argo CD → EKS

## Репозиторії

- Код: https://github.com/Alexeyzy/DevOps_1/tree/lesson-8-9
- GitOps: https://github.com/Alexeyzy/DevOps_1_gitops

## Розгортання Terraform

Потрібні AWS CLI, Terraform, kubectl, Helm та дозволи IAM.

```bash
cp terraform.tfvars.example terraform.tfvars
mv backend.tf backend.tf.disabled
terraform init
terraform apply -target=module.s3_backend
```

Заповнити backend.hcl на основі backend.hcl.example
та вказати дозволені IAM-ролі в terraform.tfvars.

```bash
mv backend.tf.disabled backend.tf
terraform init -migrate-state -backend-config=backend.hcl
terraform apply
aws eks update-kubeconfig --region us-east-1 \
  --name alexeyzy-lesson-8-9-eks \
  --kubeconfig ~/.kube/lesson-8-9
export KUBECONFIG=~/.kube/lesson-8-9
terraform apply -var="enable_platform=true"
```

## Jenkins

```bash
kubectl -n jenkins port-forward svc/jenkins 8080:8080
```

- Створити Credentials з ID github-gitops.
- Створити Pipeline job.
- SCM: Git, гілка lesson-8-9.
- Script Path: lesson-8-9/Jenkinsfile.
- Запустити Build Now.

Pipeline збирає образ, публікує його в ECR
та оновлює values.yaml у GitOps-репозиторії.

## Argo CD

Створити namespace lesson-8-9 та Secret django-app-secrets
із параметрами DJANGO_SECRET_KEY і POSTGRES_PASSWORD.

```bash
terraform apply -var="enable_platform=true" \
  -var="enable_application=true"
kubectl -n argocd port-forward svc/argocd-server 8081:443
```

Argo CD автоматично синхронізує Helm chart із Git.

## Перевірка

```bash
kubectl get nodes
kubectl get pods -n jenkins
kubectl get pods -n argocd
kubectl -n lesson-8-9 get pods,svc,hpa
kubectl -n argocd get applications
```

## Видалення ресурсів

Спочатку видалити Argo CD Application та застосунок,
перевірити видалення Load Balancer.

Потім видалити Jenkins, Argo CD, EKS, ECR та VPC.
Перенести Terraform State у локальний backend
і виконати terraform destroy для S3 та DynamoDB.

Окремо видалити створені вручну IAM-ролі.
