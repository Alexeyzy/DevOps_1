# Lesson 7 — Helm: Django on Amazon EKS

Навчальний проєкт на основі ДЗ 4 (Django + PostgreSQL) і ДЗ 5 (Terraform). Попередню VPC було видалено після перевірки, тому відтворюємо її топологію в окремому state уроку 7: 10.0.0.0/16, три public і три private subnet, один NAT Gateway, IGW та маршрути. Це новий VPC ID, а не використання вже видаленого ресурсу. Не застосовуйте конфігурацію до чужих ресурсів.

## Структура

- `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`, `backend.tf` — коренева конфігурація.
- `modules/s3-backend` — приватний S3, versioning, AES256, DynamoDB LockID.
- `modules/vpc` — мережа з тегами підмереж для балансувальників Kubernetes.
- `modules/ecr` — приватний ECR, scan on push, immutable tags, політика TLS.
- `modules/eks` — EKS, IAM ролі (або надані адміністратором), два EC2 worker nodes у private subnet, Metrics Server.
- `app/` — вихідний Django-застосунок уроку 4, Dockerfile і requirements; дозволені хости з env, серіалізація міграцій через PostgreSQL advisory lock.
- `charts/django-app/` — Helm Chart, values, Deployment, Service, ConfigMap, HPA, внутрішня PostgreSQL. HPA 2–6 pods при 70% CPU requests. Service LoadBalancer використовує стандартний legacy service controller EKS (Classic Load Balancer), не потребує окремого AWS Load Balancer Controller. Зовнішня адреса в AWS зазвичай DNS hostname, не постійна IP.

## Перед початком

Регіон за замовчуванням `us-east-1`, Terraform 1.13.5 (підтримує необхідний за завданням, хоча deprecated, DynamoDB locking), AWS provider 5.x, Kubernetes 1.35. Перевірте дозволені версії, зони, типи EC2 та IAM у корпоративному акаунті. EKS, EC2, EBS, NAT Gateway, IPv4 і LoadBalancer можуть коштувати грошей. Не залишайте їх після тесту. Якщо IAM заборонено, зверніться до ментора за дозволеними ARN для cluster/node roles та iam:PassRole. Не створюйте адміністраторські політики і не обходьте обмеження. Node role повинен мати EKS worker, ECR pull і права VPC CNI; cluster role — AmazonEKSClusterPolicy. Для навчання CNI policy прикріплена до node role, для production її краще винести в окрему роль. За можливості обмежте `public_access_cidrs` адресами дозволених клієнтів. За замовчуванням API доступний із мережі інтернет, але потребує IAM/Kubernetes авторизації.

Команди виконувати в AWS CloudShell у `~/lesson-7`, не локальній WSL (якщо там немає авторизації). Не запускайте наступний крок після помилки. У CloudShell лише 1 GB постійного домашнього сховища; за потреби після успішного очищення ДЗ 5 видаліть лише його кеш провайдерів `~/lesson-5/.terraform/providers` або використовуйте кеш у `/tmp`. Не видаляйте каталог із незавершеним state.

```bash
cd ~/lesson-7
aws sts get-caller-identity
export AWS_REGION=us-east-1 AWS_DEFAULT_REGION=us-east-1 AWS_PAGER=""
terraform version
kubectl version --client
helm version
docker version
aws eks describe-cluster-versions --region "$AWS_REGION" --query 'clusterVersions[?status==`STANDARD_SUPPORT`].clusterVersion' --output table
aws eks describe-addon-versions --addon-name metrics-server --kubernetes-version 1.35 --query 'addons[].addonVersions[].addonVersion' --output table
```

Якщо kubectl/Helm відсутні, встановіть їх у `~/bin` з офіційних джерел. Kubectl має бути в межах однієї minor версії від кластера. Наприклад, для 1.35 та Helm 3:

```bash
mkdir -p ~/bin
export PATH="$HOME/bin:$PATH"
cd /tmp
curl -fLO https://dl.k8s.io/release/v1.35.0/bin/linux/amd64/kubectl
curl -fLO https://dl.k8s.io/release/v1.35.0/bin/linux/amd64/kubectl.sha256
echo "$(cat kubectl.sha256)  kubectl" | sha256sum --check && install -m 755 kubectl ~/bin/kubectl
curl -fLO https://get.helm.sh/helm-v3.19.0-linux-amd64.tar.gz
curl -fLO https://get.helm.sh/helm-v3.19.0-linux-amd64.tar.gz.sha256sum
sha256sum -c helm-v3.19.0-linux-amd64.tar.gz.sha256sum && tar -xzf helm-v3.19.0-linux-amd64.tar.gz && install -m 755 linux-amd64/helm ~/bin/helm
cd ~/lesson-7
```

## 1. Terraform: bootstrap S3 та DynamoDB

```bash
cp terraform.tfvars.example terraform.tfvars
# За потреби редагувати terraform.tfvars: ARN ролей, instance_type, версію, CIDR, теги.
terraform fmt -recursive
terraform init -backend=false
terraform validate
helm lint charts/django-app --set image.repository=example.invalid/django
mv backend.tf backend.tf.disabled
terraform init -reconfigure
terraform plan -target=module.s3_backend -out=bootstrap.tfplan
```

Перевірте план (5 нових ресурсів), тоді `terraform apply bootstrap.tfplan`. Якщо помилка, перевірте `terraform state list`; частково створені ресурси також треба видалити. Не застосовуйте старий план двічі.

```bash
terraform output
umask 077
cat > backend.hcl <<CONFIG
bucket         = "$(terraform output -raw state_bucket_name)"
region         = "$(terraform output -raw backend_region)"
dynamodb_table = "$(terraform output -raw lock_table_name)"
CONFIG
cp terraform.tfstate ~/lesson7-bootstrap.tfstate.backup
mv backend.tf.disabled backend.tf
terraform init -migrate-state -backend-config=backend.hcl
# Ввести yes для копіювання state.
terraform state list
aws s3 ls "s3://$(terraform output -raw state_bucket_name)/lesson-7/"
```

## 2. Terraform: VPC, ECR, EKS

```bash
terraform plan -out=infrastructure.tfplan
```

Перевірте всі зміни, дозволи й витрати. Лише після цього `terraform apply infrastructure.tfplan`. У разі часткової помилки перевірте state, виправте причину або почніть очищення (див. нижче). EKS може створюватися довше за VPC. Зберігайте сесію й не запускайте паралельний apply.

```bash
terraform output
export CLUSTER=$(terraform output -raw cluster_name)
export ECR_URL=$(terraform output -raw ecr_repository_url)
aws eks update-kubeconfig --region "$AWS_REGION" --name "$CLUSTER"
kubectl config current-context
kubectl get nodes -o wide
kubectl get pods -n kube-system
kubectl top nodes
```

Якщо метрики ще не готові, перевірте `kubectl get apiservice v1beta1.metrics.k8s.io`, `kubectl -n kube-system get deploy metrics-server` і логи. HPA потребує CPU requests та Metrics Server. Якщо версію кластера або addon не дозволено, не замінюйте на застарілу версію без перевірки підтримки та ціни.

## 3. Docker і ECR

Використовується адаптований застосунок уроку 4 (нотатки). Образ збирається в CloudShell, де AWS credentials уже доступні. Docker login через AWS CLI, без ручного копіювання ключів.

```bash
export ECR_URL=$(terraform output -raw ecr_repository_url)
export REGISTRY=${ECR_URL%%/*}
export IMAGE_TAG=v1
aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "$REGISTRY"
docker build --platform linux/amd64 -t "$ECR_URL:$IMAGE_TAG" ./app
docker push "$ECR_URL:$IMAGE_TAG"
aws ecr describe-images --repository-name "${ECR_URL#*/}" --region "$AWS_REGION" --query 'imageDetails[].{Tags:imageTags,Digest:imageDigest}' --output table
```

Тег immutable: для нової збірки використовуйте `v2`, `v3` тощо і передайте той самий тег Helm. Якщо push уже успішний, повторно не потрібно.

## 4. Helm: ConfigMap, Secret, Deployment, Service, HPA

Несекретні env з уроку 4 (`POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_HOST`, `POSTGRES_PORT`) у ConfigMap, а `POSTGRES_PASSWORD`, `DJANGO_SECRET_KEY` — у Kubernetes Secret, не в Git. PostgreSQL має внутрішній ClusterIP і один pod з `emptyDir` — дані переживають перезапуск контейнера, але втрачаються при заміні pod/видаленні релізу. Це демонстраційна БД без RDS/EBS; не зберігайте реальні дані. Django runserver навчальний, не production. Публічна HTTP-сторінка без auth/TLS — лише для короткої демонстрації, не вводити особисті дані. Бонус Ingress/TLS не включений, бо домен не надано.

```bash
kubectl create namespace lesson-7
# Генерувати Secret лише один раз на новий namespace.
kubectl -n lesson-7 create secret generic django-app-secrets \
  --from-literal=DJANGO_SECRET_KEY="$(openssl rand -hex 32)" \
  --from-literal=POSTGRES_PASSWORD="$(openssl rand -hex 24)"
helm lint charts/django-app --set image.repository="$ECR_URL" --set image.tag="$IMAGE_TAG"
helm template django-app charts/django-app -n lesson-7 --set image.repository="$ECR_URL" --set image.tag="$IMAGE_TAG"
helm upgrade --install django-app charts/django-app -n lesson-7 \
  --set image.repository="$ECR_URL" --set image.tag="$IMAGE_TAG" --wait --timeout 15m
kubectl -n lesson-7 get deploy,pods,svc,hpa,configmap
kubectl -n lesson-7 get svc django-app
```

Коли `EXTERNAL-IP` перестане бути `<pending>`, візьміть DNS hostname:

```bash
export LB_HOST=$(kubectl -n lesson-7 get svc django-app -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "http://$LB_HOST"
curl -f "http://$LB_HOST/health/"
```

Після появи hostname можна обмежити Django allowed hosts: `helm upgrade django-app charts/django-app -n lesson-7 --reuse-values --set-string "config.DJANGO_ALLOWED_HOSTS=$LB_HOST\,localhost\,django-app" --wait` (коми екрановано, бо Helm розділяє їх; health LB використовує TCP). Для тесту HPA залиште `*` або додайте `django-app` у список. Відкрийте URL у браузері, додайте тестову нотатку, оновіть сторінку. В AWS зазвичай DNS, а не статичний IP; це нормальний результат LoadBalancer.

```bash
kubectl -n lesson-7 describe hpa django-app
kubectl -n lesson-7 top pods
kubectl -n lesson-7 get configmap django-app-config -o yaml
kubectl -n lesson-7 exec deploy/django-app -- printenv POSTGRES_HOST POSTGRES_DB POSTGRES_USER POSTGRES_PORT
```

Не виводьте повний `printenv` або Secret на скриншот.

## 5. HPA: тест обмеженого навантаження

Після появи метрик і readiness, у власному namespace:

```bash
kubectl -n lesson-7 run load-generator --image=busybox:1.37 --restart=Never -- \
  timeout 300 sh -c 'for i in 1 2 3 4 5 6 7 8; do (while true; do wget -q -O /dev/null http://django-app/ || sleep 1; done) & done; wait'
kubectl -n lesson-7 get hpa -w
```

Перервіть watch Ctrl+C і перевірте `kubectl -n lesson-7 get pods` та `kubectl -n lesson-7 describe hpa django-app`. CPU має бути реальним числом, а не `<unknown>`. Збільшення реплік залежить від фактичного навантаження; якщо не перетнули 70%, не заявляйте про масштабування, за потреби повторіть короткий тест. Зупиніть генератор:

```bash
kubectl -n lesson-7 delete pod load-generator --ignore-not-found
```

HPA зменшує кількість реплік не миттєво (типове вікно стабілізації scale-down 5 хвилин). Не потрібно чекати на scale-down перед cleanup.

## 6. Скриншоти для ментора

1. `terraform apply` + outputs EKS, VPC, ECR.
2. `kubectl get nodes` + EKS Active.
3. ECR images з тегом v1 та digest.
4. `helm list -n lesson-7` + `kubectl -n lesson-7 get deploy,pods,svc,hpa,configmap`.
5. Браузер з LoadBalancer URL і нотаткою.
6. ConfigMap і `printenv` лише несекретних змінних.
7. HPA з фактичними CPU metrics, min=2/max=6/target=70% та збільшеною кількістю replicas (якщо досягнуто).
8. Фінальний `terraform destroy` та порожній state list.

## 7. Cleanup — обов'язково

Спочатку видаліть Kubernetes Service/Helm, поки EKS і controller працюють, і переконайтеся, що AWS балансувальник видалено. Інакше можуть лишитися ELB, security groups та ENI, які блокують VPC destroy. Перевірте, що поточний kube context належить саме вашому lesson-7 кластеру. Не видаляйте ресурси інших студентів.

```bash
kubectl config current-context
kubectl -n lesson-7 delete pod load-generator --ignore-not-found
helm uninstall django-app -n lesson-7 --wait --timeout 10m
kubectl -n lesson-7 get svc
kubectl delete namespace lesson-7
```

Перевірте AWS Console → EC2 → Load Balancers: саме ваш балансувальник видалений. Якщо Helm не розгортався, пропустіть відсутні ресурси. Якщо кластер існує, але не маєте доступу для видалення Service, зверніться до ментора; не видаляйте VPC навмання.

Потім перенесіть актуальний state назад у локальний backend, щоб не видаляти S3 з власним state під час destroy:

```bash
umask 077
terraform state pull > ~/lesson7-final-state.tfstate.backup
mv backend.tf backend.tf.disabled
terraform init -migrate-state
# Підтвердити yes лише для копіювання актуального S3 state в local.
terraform state list
terraform plan -destroy -out=destroy.tfplan
```

Перевірте, що список після міграції містить усі ресурси до видалення, а план містить лише ресурси lesson-7. Тоді `terraform apply destroy.tfplan` (еквівалент застосування destroy plan; або `terraform destroy` з підтвердженням). При помилці перевірте `terraform state list`, усуньте причину і повторіть новий план. Не видаляйте state, не використовуйте `state rm` як заміну реальному destroy. Перевірте, що власні EKS, EC2, NAT, EIP, LB, ECR, S3, DynamoDB відсутні. Врахуйте, що AWS може залишати статус deleted/deleting на деякий час.

```bash
terraform state list
mv backend.tf.disabled backend.tf
```

Якщо cleanup потрібен до міграції в S3, працюйте з поточним локальним state і не повторюйте `mv`. Якщо S3 backend не вдалося мігрувати, не видаляйте його, поки не перевірено актуальний локальний state. Не переносити резервні копії або AWS credentials в Git.

## 8. GitHub / LMS

Гілка `lesson-7` у `DevOps_1`, директорія `lesson-7`. Після тесту перенесіть лише вихідні файли й актуальні несекретні зміни з CloudShell на локальну WSL. `.terraform.lock.hcl` можна включити, а `.terraform`, `terraform.tfstate*`, `*.tfplan`, `terraform.tfvars`, `backend.hcl`, секрети — не включати. Перевірити `git diff --cached --name-only` перед комітом.

```bash
cd ~/DevOps_1
git add lesson-7/
git diff --cached --name-only
git commit -m "Add EKS Terraform modules and Django Helm chart"
git push -u origin lesson-7
git archive --format=zip --output="/mnt/d/ДЗ7_ПІБ.zip" HEAD lesson-7
```

Посилання: https://github.com/Alexeyzy/DevOps_1/tree/lesson-7 . Додайте підтверджувальні скриншоти до ZIP за бажанням. Вкажіть у LMS, що бажаєте доопрацювати роботу за фідбеком ментора, якщо це ваш вибір.

## Документація

- https://docs.aws.amazon.com/eks/latest/userguide/create-node-role.html
- https://docs.aws.amazon.com/eks/latest/userguide/metrics-server.html
- https://docs.aws.amazon.com/eks/latest/userguide/aws-load-balancer-controller.html
- https://developer.hashicorp.com/terraform/language/backend/s3
- https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/
- https://aws.amazon.com/eks/pricing/
