---
slug: repo-analysis-improvements
status: awaiting-approval
intent: unclear
pending-action: present findings to user for feedback
approach: Research-first — comprehensive audit of codebase health, gaps, and opportunities organized by priority.
---

# Draft: repo-analysis-improvements

## Executive Summary

**home-datacenter** — Ansible IaC for zeitoven.ru homelab. 6 roles, 8 playbooks, 36 templates, 1 submodule. 
После недавнего раунда улучшений (ansible-repo-improvements + three-initiatives) кодовая база в хорошем состоянии, 
но остаётся 20+ потенциальных улучшений от косметических до архитектурных.

## Repository Topology

| Dimension | Current State |
|-----------|--------------|
| Roles | 6 (common, traefik, authentik, gitlab, supabase, services) |
| Playbooks | 8 (bootstrap, deploy, deploy-tunnels, update, backup, restore, health, rotate-secrets) |
| .j2 Templates | 36 (all with ansible_managed ✅) |
| Git submodules | 1 (vendor/ssh-rtg) |
| Loose subrepos | 4 (infra-data, infra-devops, infra-platform, infra-traefik — gitignored) |
| CI | GitHub Actions — yamllint + ansible-lint + syntax-check + pre-commit + shellcheck |
| Molecule | 1 skeleton (common role only) |
| Staging inventory | Exists but partially stale (references Matrix vars) |
| Branching | Single `main` branch, linear history |
| ansible-lint | 0 failures, 0 warnings |
| Secrets | ansible-vault + vault.yml.sample + no_log on sensitive tasks |

## Findings by Category

### 🔴 P0 — Security/Stability Risks (should fix)

1. **Staging vault.yml содержит Matrix-переменные** (`vault_matrix_*`) — после удаления Matrix из кодовой базы staging inventory не обновлён.
   - `ansible/inventories/staging/group_vars/all/vault.yml:33-42`
   - При использовании staging inventory эти переменные висят мёртвым грузом

2. **Dependabot ссылается на удалённую роль matrix**
   - `.github/dependabot.yml:27-31` — `directory: "/ansible/roles/matrix/"` — этой директории больше нет
   - При следующем запуске Dependabot упадёт с ошибкой

3. **`ansible_services` затеняет built-in факт Ansible**
   - `ansible/roles/services/tasks/main.yml:10` + `ansible/group_vars/all/vars.yml:41`
   - `ansible_services` — это имя, которое Ansible использует для факта `ansible_services` (список активных systemd-сервисов)
   - При использовании `gather_facts: yes` в любом плейбуке, который вызывает services role, эта переменная будет перезаписана

4. **`:-changeme` fallback в gitlab docker-compose**
   - `ansible/roles/gitlab/templates/docker-compose.yml.j2:37-39`
   - `POSTGRES_PASSWORD`, `GITLAB_ROOT_PASSWORD` имеют `:-changeme` — при отсутствии .env любой может зайти с паролем `changeme`

### 🟠 P1 — Maintainability Gaps

5. **Molecule только для common role**
   - `ansible/extras/molecule/` содержит только `common/`
   - Нет тестов для traefik, authentik, gitlab, supabase, services
   - Тест common использует `command: docker --version` вместо модуля (косметика)

6. **traefik/templates/config.yml.j2 — 500+ строк монолита**
   - Один шаблон содержит динамические конфиги для всех сервисов
   - Трудно читать, поддерживать, отлаживать
   - Сервис-специфичные файлы (amadeus-api.yml.j2 и др.) уже есть — логика размазана между ними и config.yml.j2

7. **Hardcoded IP-адреса в шаблонах**
   - `172.22.0.38` (opencode-webhook) — traefik/templates/config.yml.j2:58
   - `172.22.0.3` (distill) — authentik/templates/docker-compose.yml.j2:59, traefik templates
   - `10.0.1.2` (guacamole, renderfarm, x99-proxy) — traefik templates
   - Должны быть переменными или автоматически определяться через Docker networks

8. **Секреты в rendered docker-compose.yml (supabase)**
   - `supabase/templates/docker-compose.yml.j2` инлайнит vault-переменные напрямую в `environment:` блоки
   - При деплое docker-compose.yml на диске содержит plaintext секреты
   - `no_log: true` отсутствует на таске деплоя compose (supabase/tasks/main.yml:25-30)

### 🟡 P2 — Quality of Life

9. **common/tasks/main.yml устанавливает неиспользуемые пакеты**
   - `python3-pip`, `python3-venv`, `openssl` (lines 13-15) — нигде не используются в последующих тасках

10. **common/handlers/main.yml использует `become: yes` вместо `become: true`**
    - Стилистическая инконсистентность (остальные роли используют `true`)

11. **services/tasks/main.yml: 6 одинаковых docker_compose_v2 тасков**
    - Lines 100-134 — можно объединить в loop по списку сервисов

12. **health.yml — mixed use of `ignore_errors: yes` и `failed_when: false`**
    - Первые 3 проверки используют `ignore_errors: yes` (lines 15, 24, 33)
    - Последующие 5 используют `failed_when: false` (lines 43, 52, 61, 71)
    - Необходимо унифицировать подход

13. **backup.yml — restic пароль из environment**
    - `RESTIC_PASSWORD: "{{ vault_restic_password }}"` передаётся через environment (lines 101-102, 115-116)
    - Может быть виден в логах при высоком уровне логирования

14. **no_log на таске деплоя compose supabase**
    - `supabase/tasks/main.yml:25-30` — таск деплоя docker-compose.yml НЕ имеет `no_log: true`, хотя файл содержит секреты (в отличие от gitlab role, где `no_log: true` стоит)

### 🟢 P3 — New Capabilities / Growth

15. **Нет мониторинга** — Prometheus, Grafana, Loki отсутствуют
    - health.yml только проверяет HTTP доступность (8 сервисов)
    - Нет метрик, логов, алертов, дашбордов

16. **Нет централизованного логирования** — Loki / ELK отсутствуют
    - Каждый Docker-контейнер пишет в stdout/stderr
    - Нет агрегации, поиска, retention политик

17. **Нет Terraform/Pulumi для cloud-ресурсов**
    - DNS-записи, S3 bucket для restic, Cloudflare настройки — всё вручную

18. **Нет backup для Traefik и Authentik**
    - backup.yml покрывает только GitLab и Supabase базы данных
    - Traefik конфиги и Authentik данные не бекапятся

19. **Одна production-нода** — нет DR, нет отказоустойчивости
    - Инвентарь `production/hosts.yml` — один localhost
    - staging использует отдельный хост, но не задокументирован процесс promotion

20. **"Части 4-х репозиториев" не синхронизированы**
    - `repos/infra-*` содержат Docker-конфиги, которые ДОЛЖНЫ совпадать с тем, что шаблонизируют Ansible-роли
    - Нет никакой проверки консистентности между `repos/` и `templates/`
    - Нет CI, который проверял бы, что compose из репозитория совпадает с rendered шаблоном

21. **Нет автоматического обновления сертификатов** (Traefik сам renew)
    - Это OK для Traefik (ACME встроен), но для внутренних сертификатов нет процедуры

22. **restore.yml — минималистичный, нет проверок**
    - Не проверяет существование backup_file перед восстановлением
    - GitLab restore использует `ignore_errors: yes` без `failed_when`
    - Нет rollback механизма

23. **Нет тегов на backup.yml**
    - backup.yml имеет теги только на отдельных тасках (`db-gitlab`, `db-supabase`, `cleanup`, `remote`)
    - Нет плейбук-уровневого тега, чтобы запустить `--tags backup`

24. **Зелёные поля в CI** — нет проверки check mode (`--check`)
    - `ansible-playbook --syntax-check` есть
    - `ansible-playbook --check` нет — не проверяется, что плейбуки реально выполнятся

## Scope IN (предлагаемые волны)

### Wave 1 — Безопасность и стабильность (P0)
- W1.1: Починить Dependabot — удалить matrix из dependabot.yml
- W1.2: Очистить staging vault.yml от Matrix-переменных
- W1.3: Переименовать `ansible_services` → `service_list` в vars.yml и services/tasks/main.yml
- W1.4: Убрать `:-changeme` fallback из gitlab docker-compose.yml.j2
- W1.5: Добавить `no_log: true` на таск деплоя docker-compose supabase
- W1.6: Унифицировать `ignore_errors` vs `failed_when` в health.yml

### Wave 2 — Качество кода (P1-P2)
- W2.1: Консолидировать 6 docker_compose_v2 тасков в services/tasks/main.yml в loop
- W2.2: common — убрать неиспользуемые пакеты, исправить `become: yes` → `become: true`
- W2.3: common — использовать `{{ traefik_network | default('traefik') }}` вместо hardcoded
- W2.4: health.yml — унифицировать error handling
- W2.5: backup.yml — restic пароль через временный файл вместо environment

### Wave 3 — Мониторинг (P3)
- W3.1: Добавить роль monitoring (Prometheus + Grafana + Loki + node_exporter)
- W3.2: health.yml → расширить метриками через prometheus endpoint
- W3.3: README — секция мониторинга

### Wave 4 — Оперирование (P3)
- W4.1: Расширить backup.yml — добавить backup Traefik и Authentik конфигов
- W4.2: restore.yml — добавить валидацию, убрать голый `ignore_errors`
- W4.3: CI — добавить `ansible-playbook --check`
- W4.4: backup.yml — добавить playbook-level теги

### Wave 5 — Архитектура (долгосрочные)
- W5.1: Выделить traefik/templates/config.yml.j2 — разбить на сервис-специфичные шаблоны
- W5.2: Hardcoded IP → Docker network variables
- W5.3: Добавить проверку консистентности между repos/ и templates/ (CI)
- W5.4: Molecule тесты для всех 6 ролей

## Scope OUT (Must NOT have)
- No migration к Terraform/Pulumi (это Ansible-проект)
- No добавление новых сервисов (S3, Vaultwarden, и т.д.)
- No переписывание существующих ролей с нуля
- No изменения в live-инфраструктуре
- No миграция на Kubernetes/Nomad
- No добавление multi-region DR (избыточно для homelab)

## Decisions (adopted defaults)
- **Приоритет волн**: от безопасности к архитектуре
- **Тип изменений**: минимальные, точечные исправления
- **Тестирование**: CI + syntax-check + ansible-lint (molecule только для новых ролей)
- **Коммиты**: одна волна = один commit
