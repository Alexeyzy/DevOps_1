# Final project — AWS DevOps

Django + RDS PostgreSQL, EKS, ECR, Jenkins (Kaniko), GitOps/Argo CD, Prometheus та Grafana. Попередні Terraform-модулі об'єднано. Інфраструктура: приватні EKS-ноди і RDS, один NAT для виходу нод в інтернет. Сервіси ClusterIP, доступ через port-forward. Django з TLS до RDS; секрети не зберігаються у Git. Навчальна RDS single-AZ та ephemeral monitoring; не production HA.

## Структура

- `bootstrap/` — S3 + DynamoDB (окремий state).
- `modules/` — VPC, EKS, RDS/Aurora, ECR, Jenkins, Argo CD, monitoring.
- `charts/django-app/` — Deployment, Service, ConfigMap, HPA, ServiceMonitor.
- `Django/` — код застосунку, Dockerfile, Jenkinsfile, Docker Compose.
- `scripts/` — підготовка секретів, Jenkins job, перевірка сервісів.

## CI/CD

```mermaid
graph LR
  A[GitHub final-project] --> B[Jenkins / Kaniko]
  B --> C[ECR]
  B --> D[GitOps final-project]
  D --> E[Argo CD / EKS]
  C --> E
  E --> F[Django]
  F --> G[RDS]
  F --> H[Prometheus]
  H --> I[Grafana]
```

## GitHub (WSL)

Гілка `final-project` у `DevOps_1` містить цю директорію. У `DevOps_1_gitops` створити окрему гілку `final-project` від `main`, замінити **цілком** `charts/django-app` на чарт з цієї директорії та запушити. Jenkins оновлює тільки `image.repository` і `image.tag` у GitOps-гілці. Не змінювати `main` попереднього ДЗ. Потрібен GitHub PAT з Contents read/write лише для GitOps-репозиторію, вводити в Jenkins через прихований prompt.

## Локальна перевірка (WSL)

```bash
cd Django
export POSTGRES_PASSWORD="$(openssl rand -hex 24)"
export DJANGO_SECRET_KEY="$(openssl rand -hex 32)"
docker compose up -d --build
curl --fail http://127.0.0.1:8000/health/
docker compose down -v
unset POSTGRES_PASSWORD DJANGO_SECRET_KEY
cd ..
```

Локальний PostgreSQL — лише для тесту; в EKS застосунок використовує RDS із TLS. `down -v` видаляє локальні тестові дані.

## AWS (CloudShell)

```bash
mkdir -p /tmp/terraform-plugin-cache
export TF_PLUGIN_CACHE_DIR=/tmp/terraform-plugin-cache
cp terraform.tfvars.example terraform.tfvars
BOUNDARY_ARN=$(aws iam list-policies --scope Local --query "Policies[?PolicyName=='Foundations-of-Cloud-Computing-lab-scope'].Arn | [0]" --output text)
# Для GoIT перевірити, що BOUNDARY_ARN — правильний ARN, не None.
sed -i "s|^permissions_boundary_arn.*|permissions_boundary_arn = \"$BOUNDARY_ARN\"|" terraform.tfvars
terraform init -backend=false
terraform validate
terraform -chdir=bootstrap init
terraform -chdir=bootstrap apply
cat > backend.hcl <<BACKEND
bucket = "$(terraform -chdir=bootstrap output -raw bucket_name)"
region = "$(terraform -chdir=bootstrap output -raw region)"
dynamodb_table = "$(terraform -chdir=bootstrap output -raw table_name)"
BACKEND
terraform init -reconfigure -backend-config=backend.hcl
terraform plan -out=aws.tfplan
terraform apply aws.tfplan
```

Перед apply перевірити план, IAM boundary, доступність класів і версій. EKS API у навчальному варіанті доступний зовні з IAM-автентифікацією; за можливості обмежити `public_access_cidrs` дозволеними стабільними CIDR. Два `t3.large` для CI та моніторингу; за обмежень акаунта можна налаштувати `node_instance_type`, `node_count`. Якщо змінюєте prefix/region, синхронізуйте bootstrap, Jenkinsfile та команди/scripts. Для повторного підключення відновити cache та `terraform init -backend-config=backend.hcl`, перевірити state; не запускати старі плани двічі. Не видаляти bootstrap state. AWS RDS managed password за замовчуванням. `use_aurora` підтримується модулем, але Django потребує PostgreSQL-сумісну БД.

```bash
aws eks update-kubeconfig --region us-east-1 --name alexeyzy-final-project-eks --kubeconfig ~/.kube/final-project
export KUBECONFIG=~/.kube/final-project
kubectl get nodes
sed -i 's/^enable_platform.*=.*/enable_platform = true/' terraform.tfvars
terraform plan -out=platform.tfplan
terraform apply platform.tfplan
helm list -A
kubectl get all -n jenkins
kubectl get all -n argocd
kubectl get all -n monitoring
python3 scripts/prepare_app.py
kubectl -n jenkins port-forward svc/jenkins 8080:8080 >/tmp/final-jenkins.log 2>&1 &
python3 scripts/setup_jenkins.py
```

Дочекатися SUCCESS Jenkins та появи тегу у ECR/GitOps. `prepare_app.py` копіює managed RDS пароль і генерує Django key у Kubernetes Secret (не друкує). Це навчальна БД, використовується master user; у production потрібен окремий least-privilege DB user та ротація секретів. Якщо IAM забороняє читання secret, потрібен дозвіл `secretsmanager:GetSecretValue` тільки на цей ARN; не публікувати пароль/токен. Параметри RDS host/DB/user Argo передає чарту з Terraform.

```bash
sed -i 's/^enable_application.*=.*/enable_application = true/' terraform.tfvars
terraform plan -out=app.tfplan
terraform apply app.tfplan
kubectl -n argocd get applications
kubectl -n final-project get deploy,pods,svc,hpa,servicemonitor
bash scripts/verify_services.sh
```

Змінити `Django/Dockerfile` (LABEL) у source branch, commit/push; Jenkins pollSCM створить новий тег, Argo автоматично розгорне. Перевірити `kubectl -n final-project get deploy django-app -o jsonpath='{.spec.template.spec.containers[0].image}'` і Synced/Healthy.

## HPA (2–6 подів, CPU 70%)

Тестове навантаження тільки на внутрішній навчальний застосунок, максимум 180 секунд.

```bash
kubectl -n final-project run hpa-load --image=busybox:1.36 --restart=Never --command -- sh -c 'for i in 1 2 3 4 5 6 7 8; do (while true; do wget -q -O /dev/null http://django-app/; sleep 0.01; done) & done; sleep 180'
kubectl -n final-project get hpa -w
# Ctrl+C, потім:
kubectl -n final-project delete pod hpa-load --ignore-not-found
kubectl -n final-project get hpa -w
# Після зниження до 2 реплік — Ctrl+C.
```

Зберегти скриншот зростання кількості реплік і повернення до мінімуму. Зниження може тривати кілька хвилин.

## Port-forward (в окремих терміналах із доступом до кластеру)

```bash
kubectl -n jenkins port-forward svc/jenkins 8080:8080
kubectl -n argocd port-forward svc/argocd-server 8081:443
kubectl -n final-project port-forward svc/django-app 8082:80
kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80
kubectl -n monitoring port-forward svc/monitoring-prometheus 9090:9090
```

Grafana: `http://localhost:3000`, admin, пароль з `kubectl -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 -d` (не публікувати). Prometheus: `http://localhost:9090`, перевірити `up`, `container_cpu_usage_seconds_total`, `container_memory_working_set_bytes`. Grafana dashboards Kubernetes / Compute Resources / Namespace (Pods) → `final-project`. У CloudShell `localhost` належить CloudShell, не Windows: `verify_services.sh` перевіряє HTTP та PromQL; GUI через локальний kubectl лише з дозволеним AWS доступом. Усі сервіси приватні.

## Видалення (обов'язково)

1. Зупинити CI; `enable_application=false`, plan/apply. Дочекатися видалення Argo Application та її ресурсів, потім `kubectl delete namespace final-project` (власний Secret).
2. Записати Jenkins EBS volume ID: `PV=$(kubectl -n jenkins get pvc jenkins -o jsonpath='{.spec.volumeName}'); kubectl get pv "$PV" -o jsonpath='{.spec.csi.volumeHandle}'`.
3. `enable_platform=false`, plan/apply. Якщо залишився PVC Jenkins, видалити **лише його** (`kubectl -n jenkins delete pvc jenkins --ignore-not-found`). Дочекатися видалення PV/EBS поки CSI і EKS ще працюють. Monitoring без PVC.
4. `terraform plan -destroy -out=cleanup.tfplan`; перевірити план, `terraform apply cleanup.tfplan`; `terraform state list` — без ресурсів. Перевірити EKS/RDS/ECR/VPC/NAT/EBS за власними іменами/ID.
5. `terraform -chdir=bootstrap plan -destroy -out=backend-cleanup.tfplan`, перевірити 5 destroy, `terraform -chdir=bootstrap apply backend-cleanup.tfplan`. Backend видаляємо останнім.

Зберегти скриншоти результатів. Не комітити `*.tfvars`, backend config, state, плани або секрети.

## Результати тестування

- EKS: 2 робочі ноди.
- RDS PostgreSQL: приватна база даних.
- Jenkins та Argo CD: автоматичний CI/CD перевірено.
- Grafana: 24 dashboards.
- Prometheus: 19 активних targets.
- HPA: масштабування 2 → 4 → 6 → 2.
- Після тестування ресурси AWS видалено.

Перед видаленням Helm-релізу monitoring рекомендовано
видалити Prometheus CR, поки Prometheus Operator працює,
щоб уникнути блокування через finalizer.
