# Lesson 5 — IaC (Terraform)

Навчальна інфраструктура AWS: S3 + DynamoDB (remote state), VPC та ECR. Усі ресурси описані в Terraform. Використовується один NAT Gateway для трьох приватних підмереж, щоб зменшити витрати (не HA-рішення).

## Структура

```text
lesson-5/
├── main.tf
├── backend.tf
├── outputs.tf
├── variables.tf
├── versions.tf
├── backend.hcl.example
├── terraform.tfvars.example
├── .gitignore
├── modules/
│   ├── s3-backend/ (s3.tf, dynamodb.tf, variables.tf, outputs.tf)
│   ├── vpc/        (vpc.tf, routes.tf, variables.tf, outputs.tf)
│   └── ecr/        (ecr.tf, variables.tf, outputs.tf)
└── README.md
```

- `s3-backend`: окремий S3-бакет з версіюванням, SSE-S3 і блокуванням публічного доступу; DynamoDB (PAY_PER_REQUEST, string LockID) для блокування state.
- `vpc`: VPC 10.0.0.0/16, три public і три private підмережі у трьох AZ, IGW, NAT, Elastic IP, дві власні таблиці маршрутів і шість асоціацій. AWS також створює основну таблицю маршрутів VPC автоматично.
- `ecr`: приватний репозиторій, scan_on_push, AES256, immutable tags, політика заборони незашифрованого транспорту, опційний pull-доступ для конкретного IAM ARN. Звичайний доступ визначається IAM; `ecr:GetAuthorizationToken` має бути наданий IAM окремо.

## 1. Підготовка

Потрібні Terraform (рекомендовано 1.13.5), AWS CLI v2, AWS credentials із дозволами на необхідні ресурси і їх видалення. Не створюйте ключі, ролі або політики IAM всупереч правилам курсу. У корпоративному акаунті спочатку підтвердіть дозволений регіон, префікс, теги й дозвіл NAT Gateway. Для IAM Identity Center використовуйте наданий SSO-профіль або тимчасові credentials за інструкцією курсу; не зберігайте секрети у репозиторії.

З директорії `lesson-5`:

```bash
terraform version
aws --version
aws sts get-caller-identity
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars
```

За замовчуванням регіон `us-east-1` і префікс `alexeyzy-lesson-5`. Змініть регіон разом із трьома AZ, якщо цього вимагає акаунт. `extra_tags` — для обов'язкових тегів. Переконайтеся, що префікс унікальний та дозволений. Не використовуйте наявний чужий бакет або репозиторій. Назва бакета містить префікс і AWS account ID; назва DynamoDB теж має префікс, щоб не зачепити інших студентів.

Без створення AWS-ресурсів:

```bash
terraform fmt -recursive
terraform init -backend=false
terraform validate
```

## 2. Створення бекенду — тільки для першого розгортання

S3 і DynamoDB мають існувати до звичайного `terraform init`. Спочатку створюємо лише модуль бекенду з локальним state. Не повторюйте цей блок, якщо remote backend вже налаштований.

```bash
mv backend.tf backend.tf.disabled
terraform init -reconfigure
terraform plan -target=module.s3_backend -out=bootstrap.tfplan
terraform apply bootstrap.tfplan
```

Перевірте план перед apply (тільки ресурси вашого S3/DynamoDB). Якщо команда завершується помилкою, не продовжуйте: виправте причину або видаліть уже створені власні ресурси, використовуючи поточний state.

Після успішного apply, поки активний локальний бекенд, сформуйте конфігурацію:

```bash
printf 'bucket = "%s"\nregion = "%s"\ndynamodb_table = "%s"\n' \
  "$(terraform output -raw state_bucket_name)" \
  "$(terraform output -raw backend_region)" \
  "$(terraform output -raw lock_table_name)" > backend.hcl
cat backend.hcl
mv backend.tf.disabled backend.tf
terraform init -migrate-state -backend-config=backend.hcl
```

Підтвердіть міграцію state (`yes`), якщо Terraform запитає. Перевірте, що `terraform state list` містить ресурси модуля S3/DynamoDB, а в S3 є `lesson-5/terraform.tfstate`.

`dynamodb_table` є застарілим параметром Terraform, але залишений відповідно до вимоги ДЗ. Попередження про deprecated очікуване. Не замінюємо DynamoDB на S3 lockfile, бо це змінило б критерій завдання.

## 3. Розгортання VPC та ECR

```bash
terraform plan -out=lesson5.tfplan
terraform apply lesson5.tfplan
terraform output
terraform state list
```

Перед apply перевірте, що план стосується тільки ваших навчальних ресурсів. NAT Gateway та Elastic IP можуть тарифікуватися з моменту створення. Не залишайте їх після перевірки. Для повторного init існуючої інфраструктури використовуйте `terraform init -backend-config=backend.hcl`.

## 4. Перевірка

Зробіть скриншоти результатів `terraform apply`, `terraform output` та AWS Console: S3 (versioning та об'єкт state), DynamoDB (LockID), VPC (6 підмереж, IGW, NAT, маршрути), ECR (scan on push, repository policy). Не показуйте секрети або вміст state. Не зберігайте AWS credentials у файлах Git.

## 5. Видалення після перевірки (важливо)

Не видаляйте S3 або DynamoDB з активного remote backend. Спочатку видаліть платні мережеві ресурси та ECR, зберігши бекенд:

```bash
terraform destroy -target=module.vpc -target=module.ecr
terraform state list
```

Підтвердіть `yes` лише після перевірки плану. Потім перенесіть залишок state до нового локального файлу, щоб безпечно видалити бекенд. Переконайтеся, що `cleanup.tfstate` ще не існує (у разі повторного запуску використайте інше нове ім'я):

```bash
mv backend.tf backend.tf.disabled
cat > backend.tf <<'EOF'
terraform {
  backend "local" {
    path = "cleanup.tfstate"
  }
}
EOF
terraform init -migrate-state
terraform state list
```

Підтвердіть міграцію, якщо запитано. Переконайтеся, що перелік містить лише ваші залишкові ресурси бекенду. Тепер:

```bash
terraform destroy
terraform state list
```

Після успішного destroy список має бути порожнім. `force_destroy` видаляє всі версії об'єктів тільки цього створеного Terraform навчального бакета; `force_delete` видаляє образи тільки цього ECR. Не використовуйте їх для спільних або production-ресурсів. Перевірте у консолі, що NAT Gateway видалений, Elastic IP звільнений, власні VPC/ECR/S3/DynamoDB відсутні. Якщо destroy не завершився, збережіть state, не перемикайте бекенд і повторіть видалення після усунення помилки.

Лише після успішного очищення відновіть вихідний файл для Git:

```bash
mv backend.tf.disabled backend.tf
rm -f bootstrap.tfplan lesson5.tfplan backend.hcl
```

Збережіть локальні state-файли/резервні копії поза Git; для нового розгортання після повного видалення використайте чисту копію директорії та повторіть bootstrap. Не використовуйте старі state-файли для іншого акаунта.

## 6. GitHub

З кореня репозиторію (гілка `lesson-5`):

```bash
git status
git add lesson-5/
git diff --cached --stat
git commit -m "Add Terraform modules for S3, VPC, and ECR"
git push -u origin lesson-5
```

Комітити `.terraform.lock.hcl` можна і потрібно після успішного init; `.terraform/`, `.tfstate`, плани, реальний `terraform.tfvars` та `backend.hcl` — не комітити.

Документація: [Terraform S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3), [AWS NAT pricing](https://docs.aws.amazon.com/vpc/latest/userguide/nat-gateway-pricing.html).
