# Lesson DB Module

Terraform-модуль `modules/rds` для RDS PostgreSQL/MySQL або Aurora. Створює приватну БД, DB Subnet Group, Security Group, Parameter Group; для Aurora також Cluster Parameter Group. Старі модулі EKS, ECR, Jenkins, Argo CD і Django залишені для повторного використання, але не запускаються. NAT вимкнено. S3 + DynamoDB створюються окремим bootstrap, щоб безпечно видалити backend останнім.

## Використання модуля

```hcl
module "rds" {
  source      = "./modules/rds"
  identifier  = "my-app-db"
  vpc_id      = module.vpc.vpc_id
  subnet_ids  = module.vpc.private_subnet_ids
  use_aurora  = false
  engine      = "postgres"
  multi_az    = false
}
```

## Змінні rds

| Змінна | Тип / default | Призначення |
|---|---|---|
| `identifier`, `vpc_id` | string, обов'язкові | Ім'я БД, VPC |
| `subnet_ids` | list(string), обов'язкова | Приватні підмережі у ≥2 AZ |
| `use_aurora` | bool / false | RDS або Aurora |
| `engine` | string / postgres | postgres або mysql (також aurora-postgresql/aurora-mysql) |
| `engine_version` | string / null | Точна версія; null — AWS default |
| `instance_class` | string / null | Автоматично db.t3.micro для RDS, db.t3.medium для Aurora |
| `multi_az` | bool / false | RDS standby або додатковий Aurora reader в іншій AZ |
| `allowed_cidrs`, `allowed_security_group_ids` | list(string) / [] | Дозволені клієнти; за замовчуванням вхід закритий |
| `database_name`, `master_username` | string / devopsdb, dbadmin | Ім'я БД та користувач |
| `master_password` | sensitive string / null | null — Secrets Manager; ручний пароль зберігається в state, не в Git |
| `allocated_storage` | number / 20 | Розмір RDS у GiB, для Aurora ігнорується |
| `backup_retention_period` | number / 7 | Дні зберігання backup |
| `deletion_protection`, `skip_final_snapshot` | bool / true, false | Безпечні default модуля. Навчальний root: false, true |
| `parameters`, `cluster_parameters` | map(object) / {} | Додаткові параметри `{value, apply_method}` |

PostgreSQL: `max_connections=50`, `log_statement=ddl`, `work_mem=4096` KiB. MySQL: `max_connections=50`, `slow_query_log=1`, `long_query_time=2`. Для production підбирайте параметри під навантаження, фіксуйте версію двигуна, захищайте state, увімкніть deletion protection і final snapshot. Для повноцінного HA встановіть `multi_az=true`.

## Перевірка і запуск (AWS CloudShell)

```bash
mkdir -p /tmp/terraform-plugin-cache
export TF_PLUGIN_CACHE_DIR=/tmp/terraform-plugin-cache
cp terraform.tfvars.example terraform.tfvars
terraform init -backend=false
terraform validate
terraform -chdir=modules/rds init -backend=false
terraform -chdir=modules/rds test
terraform -chdir=bootstrap init
terraform -chdir=bootstrap apply
```

Bootstrap використовує локальний state. Якщо змінюєте `aws_region` або `resource_prefix`, задайте їх однаково в root і bootstrap. Збережіть bootstrap state до очищення. AWS-акаунт повинен дозволяти RDS, VPC, S3, DynamoDB і Secrets Manager (для managed password).

```bash
cat > backend.hcl <<BACKEND
bucket = "$(terraform -chdir=bootstrap output -raw bucket_name)"
region = "$(terraform -chdir=bootstrap output -raw region)"
dynamodb_table = "$(terraform -chdir=bootstrap output -raw table_name)"
BACKEND
terraform init -reconfigure -backend-config=backend.hcl
terraform plan -out=rds.tfplan
terraform apply rds.tfplan
terraform output
aws rds describe-db-instances --db-instance-identifier alexeyzy-lesson-db-module --region us-east-1
```

У `terraform.tfvars` можна встановити `engine = "mysql"`, точну `engine_version` та `instance_class`. `use_aurora = true` створює кластер + writer. Перевірте доступність версії/класу в потрібному регіоні. Зміна типу БД **не є міграцією даних**; для навчання спочатку видаліть RDS, потім створіть Aurora:

```bash
terraform destroy
# В terraform.tfvars змінити use_aurora = true (instance_class = null).
terraform plan -out=aurora.tfplan
terraform apply aurora.tfplan
aws rds describe-db-clusters --db-cluster-identifier alexeyzy-lesson-db-module --region us-east-1
terraform output
```

## Очищення

```bash
terraform destroy
terraform state list
# Лише коли в root не залишилося ресурсів:
terraform -chdir=bootstrap destroy
```

Не видаляйте backend раніше, не комітьте `*.tfvars`, state або плани. Якщо CloudShell перепідключився, відновіть `TF_PLUGIN_CACHE_DIR` та виконайте `terraform init -backend-config=backend.hcl`. Перевірте state і AWS перед повторним apply. DynamoDB locking залишено за вимогою завдання; Terraform може попереджати про deprecation.
