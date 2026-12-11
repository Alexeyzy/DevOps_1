# DevOps — Lesson 4: Docker

Навчальний Django-застосунок для збереження нотаток у PostgreSQL.
Nginx приймає HTTP-запити та проксіює їх у Django.

## Запуск

Потрібні Docker та Docker Compose. У корені проєкту виконайте:

```bash
docker compose up -d --build
docker compose ps
```

Відкрийте http://localhost у браузері. Додайте нотатку і оновіть сторінку.
Нотатки зберігаються в PostgreSQL у томі `postgres_data`.

Перевірка підключення:

```bash
curl -fsS http://localhost/health/
docker compose exec web python manage.py check
docker compose exec db psql -U devops_user -d devops_db -c 'SELECT id, text, created_at FROM notes_note;'
```

Якщо змінювали POSTGRES_USER або POSTGRES_DB, підставте власні значення в останню команду.

## Сервіси

- `web` — Django на Python 3.12, внутрішній порт 8000; запускає міграції перед сервером.
- `db` — PostgreSQL 16, внутрішній порт 5432, іменований том для даних.
- `nginx` — reverse proxy, зовнішній порт 80; використовує DNS-аліас `django` сервісу `web`.

## Зупинка

```bash
docker compose down
```

Дані залишаються у томі. `docker compose down -v` видаляє також том із даними.

Конфігурація за замовчуванням призначена лише для локальної лабораторної роботи: Django runserver та демонстраційні облікові дані. За потреби скопіюйте `.env.example` у `.env` і задайте власні значення до першого запуску. Не комітьте `.env` із секретами.
