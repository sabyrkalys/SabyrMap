# Документы Claude Code по SabyrMap

Поиск выполнен 2026-11-10 в текущем репозитории (включая скрытые и игнорируемые рабочие деревья), памяти Claude этого проекта, общей памяти домашнего каталога и по ссылке на внешний план сервера. Сторонние плагины, кеши зависимостей и память других проектов исключены. Авторство обычных документов не устанавливалось: они включены как контекст проекта.

## Как читать

1. Начать с памяти проекта MEMORY.md и связанных тематических заметок.
2. Затем читать on-screen-landmarks-ldk.md, sprint9-ui-integration.md, storage-paths-mock.md: это переход к локальным объектам и текущему интерфейсу.
3. Карты и сервер: world-base-map.md, orthophoto-folder.md, map-server-build.md, stand-deploy.md.
4. Архив августа и сентября читать как историю. Старые модели авторизации, Waypoint и серверного сохранения треков позднее заменены.
5. Перед реализацией сверять записи с текущим кодом. Внутри некоторых заметок старые статусы сохранены рядом с более поздними обновлениями.

## Что установлено из записей

- Клиент: Flutter + Riverpod + MapLibre, Android. Авторизацию убрали намеренно.
- Объекты хранятся локально в mediafile/landmarks; индекс LandmarkIndex и единый GeoJSON-слой связывают их с картой. Записанные треки переведены в .trk.
- Карта: встроенная база мира, выбранная карта, дополнительные слои. Ортофотопланы хранятся в mediafile/orthophoto.
- Сервер: FastAPI/PostGIS, Martin и nginx, PMTiles, очередь нарезки офлайн-регионов. Облачный/CDN-план заменён собственным сервером.
- Память фиксирует паузу работ по проблемному источнику дорог Яндекса, ограничения работы со стендом, особенности телефона, JDK 21 и dart analyze.
- Это сведения из документов, а не новая проверка приложения, телефона или стенда.

## Глубина ознакомления

Основные тематические записи памяти прочитаны по содержимому. Для большого архива выполнен обзор структуры, целей задач, итогов и замечаний ревью; встроенные листинги кода в планах не проверялись построчно. Наличие документа в списке не означает подтверждение всех описанных функций в текущей версии.


Найдено файлов: **235**. Уникальных по содержимому: **180**. Повторных экземпляров: **55**.

## Документация и README проекта — 18 файлов

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/agent-a03ce50fe4818388f/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/agent-a03ce50fe4818388f/README.md) — AlpineQuest SaaS; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/README.md) — AlpineQuest SaaS; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/README.md) — AlpineQuest SaaS; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/README.md) — AlpineQuest SaaS; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/app/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/app/README.md) — app; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/README.md) — AlpineQuest SaaS; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/README.md) — AlpineQuest SaaS; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/README.md) — AlpineQuest SaaS; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/README.md) — AlpineQuest SaaS; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/app/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/app/README.md) — app; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/README.md) — AlpineQuest SaaS; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/app/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/app/README.md) — app; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/README.md](/home/kalys/Projects/программирование/alpinequest-saas/README.md) — SabyrMap SaaS.

- [/home/kalys/Projects/программирование/alpinequest-saas/app/README.md](/home/kalys/Projects/программирование/alpinequest-saas/app/README.md) — app.

- [/home/kalys/Projects/программирование/alpinequest-saas/app/certs/README.md](/home/kalys/Projects/программирование/alpinequest-saas/app/certs/README.md) — Сертификаты своих серверов.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/deploy-stand.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/deploy-stand.md) — Развёртывание на тестовом сервере (стенд).

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/maps-spec.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/maps-spec.md) — без заголовка.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/release-vpn.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/release-vpn.md) — Переход на VPN «Континент» (релиз).

## Служебные README pytest — 7 файлов

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/api/.pytest_cache/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/api/.pytest_cache/README.md) — pytest cache directory #; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/api/.pytest_cache/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/api/.pytest_cache/README.md) — pytest cache directory #; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/api/.pytest_cache/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/api/.pytest_cache/README.md) — pytest cache directory #; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/api/.pytest_cache/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/api/.pytest_cache/README.md) — pytest cache directory #; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/api/.pytest_cache/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/api/.pytest_cache/README.md) — pytest cache directory #; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/api/.pytest_cache/README.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/api/.pytest_cache/README.md) — pytest cache directory #; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/api/.pytest_cache/README.md](/home/kalys/Projects/программирование/alpinequest-saas/api/.pytest_cache/README.md) — pytest cache directory #; совпадает с другими экземплярами.

## Архив заданий, отчётов и ревью — 100 файлов

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/progress.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/progress.md) — SDD ledger — plan: docs/superpowers/plans/2026-08-15-auth-api.md.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-1-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-1-brief.md) — Task 1: Fix `get_db` to commit on success, roll back on exception.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-1-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-1-report.md) — Task 1: Fix `get_db` to commit on success, roll back on exception - Report.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-2-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-2-brief.md) — Task 2: Password hashing service.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-2-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-2-report.md) — Task 2 Report: Password Hashing Service.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-3-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-3-brief.md) — Task 3: JWT issuing and verification.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-3-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-3-report.md) — Task 3: JWT Issuing and Verification - Report.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-4-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-4-brief.md) — Task 4: `get_current_user` dependency.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-4-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-4-report.md) — Task 4: `get_current_user` Dependency — Report.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-5-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-5-brief.md) — Task 5: Registration endpoint (`POST /auth/register`).

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-5-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-5-report.md) — Task 5 Report: Registration endpoint (POST /auth/register).

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-6-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-6-brief.md) — Task 6: Login endpoint (`POST /auth/login`).

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-6-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-6-report.md) — Task 6 Report: Login endpoint (`POST /auth/login`).

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-7-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-7-brief.md) — Task 7: Identity endpoint (`GET /auth/me`).

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-7-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/.superpowers/sdd/2026-08-15-auth-api/task-7-report.md) — Task 7 Report: Identity Endpoint (`GET /auth/me`).

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/final-fix-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/final-fix-brief.md) — Final whole-branch review — fix brief.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/final-fix-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/final-fix-report.md) — Final fix report — flutter-auth-map.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/progress.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/progress.md) — SDD ledger — plan: docs/superpowers/plans/2026-08-17-flutter-auth-map.md.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-1-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-1-brief.md) — Task 1: Project scaffold, dependencies, Android manifest.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-1-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-1-report.md) — Task 1 Report: Project scaffold, dependencies, Android manifest.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-2-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-2-brief.md) — Task 2: `ApiClient`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-2-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-2-report.md) — Task 2 Implementation Report: ApiClient.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-3-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-3-brief.md) — Task 3: `TokenStorage`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-3-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-3-report.md) — Task 3 Implementation Report: TokenStorage.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-4-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-4-brief.md) — Task 4: Auth models and `AuthRepository`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-4-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-4-report.md) — Task 4 Report: Auth Models and HttpAuthRepository.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-5-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-5-brief.md) — Task 5: `AuthController` and providers.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-6-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-6-brief.md) — Task 6: `LoginScreen`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-7-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-7-brief.md) — Task 7: `RegisterScreen`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-7-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-7-report.md) — Task 7 Report: RegisterScreen.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-8-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-8-brief.md) — Task 8: `MapScreen`, `main.dart`, and final wiring.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-8-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/.superpowers/sdd/2026-08-17-flutter-auth-map/task-8-report.md) — Task 8 Report: MapScreen, main.dart, final wiring.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/progress.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/progress.md) — SDD ledger — plan: docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-6-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-6-brief.md) — Task 6: Resource creation service (`create_waypoint`, `create_track`).

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-6-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-6-report.md) — Task 6 Implementation Report: Resource Creation Service.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/progress.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/progress.md) — SDD ledger — plan: docs/superpowers/plans/2026-08-16-resource-crud.md.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-1-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-1-brief.md) — Task 1: GeoJSON ⇄ PostGIS conversion schemas.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-1-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-1-report.md) — Task 1: GeoJSON ⇄ PostGIS Conversion Schemas - Report.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-2-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-2-brief.md) — Task 2: `can_edit_resource` authorization rule.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-2-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-2-report.md) — Task 2: `can_edit_resource` Authorization Rule — Completion Report.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-3-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-3-brief.md) — Task 3: Waypoint create/list/get endpoints.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-3-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-3-report.md) — Task 3 Report: Waypoint create/list/get endpoints.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-4-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-4-brief.md) — Task 4: Waypoint update/delete endpoints.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-4-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-4-report.md) — Task 4: Waypoint Update/Delete Endpoints — Completion Report.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-5-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-5-brief.md) — Task 5: Track CRUD (full).

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-5-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-5-report.md) — Task 5 Report: Track CRUD (full).

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-6-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-6-brief.md) — Task 6: Resource sharing endpoints.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-6-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/.superpowers/sdd/2026-08-16-resource-crud/task-6-report.md) — Task 6 Report: Resource sharing endpoints.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/progress.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/progress.md) — SDD ledger — plan: docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-3-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-3-brief.md) — Task 3: `waypoints` table.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-3-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-3-report.md) — Task 3 Report: Waypoints Table Implementation.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-4-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-4-brief.md) — Task 4: `tracks` table.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-4-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-4-report.md) — Task 4 Report: `tracks` Table Implementation.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-5-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-5-brief.md) — Task 5: `resource_shares` table.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-5-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-5-report.md) — Task 5: Resource Shares Table - Implementation Report.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-7-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-7-brief.md) — Task 7: Authorization service (`can_view_resource`).

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-7-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/.superpowers/sdd/2026-08-12-roles-and-sharing-schema/task-7-report.md) — Task 7: Authorization Service - Implementation Report.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/progress.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/progress.md) — SDD ledger — plan: docs/superpowers/plans/2026-08-22-track-recording-slice.md.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-1-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-1-brief.md) — Task 1: Add `geolocator` dependency and Android location permissions.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-1-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-1-report.md) — Task 1 Report: Add `geolocator` dependency and Android location permissions.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-2-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-2-brief.md) — Task 2: `LocationSource` abstraction.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-2-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-2-report.md) — Task 2 Report: `LocationSource` abstraction.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-3-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-3-brief.md) — Task 3: `Track`/`TrackPoint`/`TrackException` model.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-3-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-3-report.md) — Task 3 Report: Track/TrackPoint/TrackException Model.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-4-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-4-brief.md) — Task 4: `TracksRepository`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-4-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-4-report.md) — Task 4 Report: TracksRepository.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-5-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-5-brief.md) — Task 5: `TracksController`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-5-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-5-report.md) — Task 5 Report: TracksController.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-6-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-6-brief.md) — Task 6: `TrackRecordingController`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-6-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-6-report.md) — Task 6 Report: TrackRecordingController.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-7-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-7-brief.md) — Task 7: Track name form bottom sheet.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-7-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-7-report.md) — Task 7 Report: Track name form bottom sheet.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-8-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-8-brief.md) — Task 8: Wire tracks into `MapScreen`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-8-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/.superpowers/sdd/2026-08-22-track-recording-slice/task-8-report.md) — Task 8 report: Wire tracks into `MapScreen`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/final-review-fix-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/final-review-fix-report.md) — Final Review Fix Report — waypoints-map-slice.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/progress.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/progress.md) — SDD ledger — plan: docs/superpowers/plans/2026-08-22-waypoints-map-slice.md.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-1-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-1-brief.md) — Task 1: Waypoint migration — add `type` and `note` columns.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-1-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-1-report.md) — Task 1: Waypoint migration — add `type` and `note` columns.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-10-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-10-brief.md) — Task 10: Waypoint create/edit form bottom sheet.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-10-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-10-report.md) — Task 10 Report: Waypoint create/edit form bottom sheet.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-11-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-11-brief.md) — Task 11: Wire waypoints into `MapScreen`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-11-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-11-report.md) — Task 11 Report: Wire waypoints into MapScreen.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-2-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-2-brief.md) — Task 2: Extract `get_resource_and_entity` as a reusable helper.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-2-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-2-report.md) — Task 2 Report: Extract `get_resource_and_entity` as a reusable helper.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-3-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-3-brief.md) — Task 3: Waypoint schemas + service — add `type`/`note`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-3-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-3-report.md) — Task 3 Report: Waypoint schemas + service — add `type`/`note`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-4-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-4-brief.md) — Task 4: Dedicated waypoints router with `type`/`note`/`can_edit`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-4-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-4-report.md) — Task 4 Report: Dedicated waypoints router with type/note/can_edit.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-5-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-5-brief.md) — Task 5: `ApiClient.patch()` / `ApiClient.delete()`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-5-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-5-report.md) — Task 5 Report: `ApiClient.patch()` / `ApiClient.delete()`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-6-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-6-brief.md) — Task 6: `Waypoint` model + `WaypointException`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-6-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-6-report.md) — Task 6 Report: Waypoint model + WaypointException.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-7-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-7-brief.md) — Task 7: `WaypointsRepository`.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-7-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-7-report.md) — Task 7 Report: WaypointsRepository.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-8-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-8-brief.md) — Task 8: `WaypointsController` (optimistic create/update/delete).

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-8-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-8-report.md) — Task 8 Report: WaypointsController (optimistic create/update/delete).

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-9-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-9-brief.md) — Task 9: Waypoint type/color constants.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-9-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/.superpowers/sdd/2026-08-22-waypoints-map-slice/task-9-report.md) — Task 9: Waypoint type/color constants — Report.

- [/home/kalys/Projects/программирование/alpinequest-saas/.superpowers/sdd/2026-08-12-alpinequest-week1-foundation/task-1-brief.md](/home/kalys/Projects/программирование/alpinequest-saas/.superpowers/sdd/2026-08-12-alpinequest-week1-foundation/task-1-brief.md) — Task 1: Repo scaffolding + Dockerized Postgres/PostGIS boots.

- [/home/kalys/Projects/программирование/alpinequest-saas/.superpowers/sdd/2026-08-12-alpinequest-week1-foundation/task-1-report.md](/home/kalys/Projects/программирование/alpinequest-saas/.superpowers/sdd/2026-08-12-alpinequest-week1-foundation/task-1-report.md) — Task 1 Report: Repo scaffolding + Dockerized Postgres/PostGIS boots.

## Спецификации и планы — 82 файлов

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/agent-a03ce50fe4818388f/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/agent-a03ce50fe4818388f/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md) — Roles and Resource Sharing Schema Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/agent-a03ce50fe4818388f/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/agent-a03ce50fe4818388f/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md) — Roles and Resource Sharing — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md) — Roles and Resource Sharing Schema Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/docs/superpowers/plans/2026-08-15-auth-api.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/docs/superpowers/plans/2026-08-15-auth-api.md) — Auth API (Register / Login / Me) Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md) — Roles and Resource Sharing — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/docs/superpowers/specs/2026-08-15-auth-api-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/auth-api/docs/superpowers/specs/2026-08-15-auth-api-design.md) — Authentication API (Register / Login) — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md) — Roles and Resource Sharing Schema Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/docs/superpowers/plans/2026-08-15-auth-api.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/docs/superpowers/plans/2026-08-15-auth-api.md) — Auth API (Register / Login / Me) Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/docs/superpowers/plans/2026-08-16-resource-crud.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/docs/superpowers/plans/2026-08-16-resource-crud.md) — Resource CRUD (Waypoints, Tracks, Sharing) Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md) — Roles and Resource Sharing — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/docs/superpowers/specs/2026-08-15-auth-api-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/docs/superpowers/specs/2026-08-15-auth-api-design.md) — Authentication API (Register / Login) — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/docs/superpowers/specs/2026-08-15-resource-crud-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map (2)/docs/superpowers/specs/2026-08-15-resource-crud-design.md) — Resource CRUD (Waypoints, Tracks, Sharing) — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md) — Roles and Resource Sharing Schema Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/plans/2026-08-15-auth-api.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/plans/2026-08-15-auth-api.md) — Auth API (Register / Login / Me) Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/plans/2026-08-16-resource-crud.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/plans/2026-08-16-resource-crud.md) — Resource CRUD (Waypoints, Tracks, Sharing) Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/plans/2026-08-17-flutter-auth-map.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/plans/2026-08-17-flutter-auth-map.md) — Flutter Frontend: Auth + Empty Map Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md) — Roles and Resource Sharing — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/specs/2026-08-15-auth-api-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/specs/2026-08-15-auth-api-design.md) — Authentication API (Register / Login) — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/specs/2026-08-15-resource-crud-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/specs/2026-08-15-resource-crud-design.md) — Resource CRUD (Waypoints, Tracks, Sharing) — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/specs/2026-08-17-flutter-auth-map-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/flutter-auth-map/docs/superpowers/specs/2026-08-17-flutter-auth-map-design.md) — Flutter Frontend: Auth + Empty Map — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md) — Roles and Resource Sharing Schema Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-creation-service/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md) — Roles and Resource Sharing — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md) — Roles and Resource Sharing Schema Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/docs/superpowers/plans/2026-08-15-auth-api.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/docs/superpowers/plans/2026-08-15-auth-api.md) — Auth API (Register / Login / Me) Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/docs/superpowers/plans/2026-08-16-resource-crud.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/docs/superpowers/plans/2026-08-16-resource-crud.md) — Resource CRUD (Waypoints, Tracks, Sharing) Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md) — Roles and Resource Sharing — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/docs/superpowers/specs/2026-08-15-auth-api-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/docs/superpowers/specs/2026-08-15-auth-api-design.md) — Authentication API (Register / Login) — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/docs/superpowers/specs/2026-08-15-resource-crud-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/resource-crud/docs/superpowers/specs/2026-08-15-resource-crud-design.md) — Resource CRUD (Waypoints, Tracks, Sharing) — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md) — Roles and Resource Sharing Schema Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/roles-sharing-schema/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md) — Roles and Resource Sharing — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md) — Roles and Resource Sharing Schema Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/plans/2026-08-15-auth-api.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/plans/2026-08-15-auth-api.md) — Auth API (Register / Login / Me) Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/plans/2026-08-16-resource-crud.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/plans/2026-08-16-resource-crud.md) — Resource CRUD (Waypoints, Tracks, Sharing) Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/plans/2026-08-17-flutter-auth-map.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/plans/2026-08-17-flutter-auth-map.md) — Flutter Frontend: Auth + Empty Map Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/plans/2026-08-22-track-recording-slice.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/plans/2026-08-22-track-recording-slice.md) — Track Recording Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/plans/2026-08-22-waypoints-map-slice.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/plans/2026-08-22-waypoints-map-slice.md) — Waypoints on the Map — Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md) — Roles and Resource Sharing — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/specs/2026-08-15-auth-api-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/specs/2026-08-15-auth-api-design.md) — Authentication API (Register / Login) — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/specs/2026-08-15-resource-crud-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/specs/2026-08-15-resource-crud-design.md) — Resource CRUD (Waypoints, Tracks, Sharing) — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/specs/2026-08-17-flutter-auth-map-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/specs/2026-08-17-flutter-auth-map-design.md) — Flutter Frontend: Auth + Empty Map — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/specs/2026-08-22-track-recording-slice-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/specs/2026-08-22-track-recording-slice-design.md) — Track recording — design.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/specs/2026-08-22-waypoints-map-slice-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/track-recording-slice/docs/superpowers/specs/2026-08-22-waypoints-map-slice-design.md) — Waypoints on the map — design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md) — Roles and Resource Sharing Schema Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/plans/2026-08-15-auth-api.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/plans/2026-08-15-auth-api.md) — Auth API (Register / Login / Me) Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/plans/2026-08-16-resource-crud.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/plans/2026-08-16-resource-crud.md) — Resource CRUD (Waypoints, Tracks, Sharing) Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/plans/2026-08-17-flutter-auth-map.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/plans/2026-08-17-flutter-auth-map.md) — Flutter Frontend: Auth + Empty Map Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/plans/2026-08-22-waypoints-map-slice.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/plans/2026-08-22-waypoints-map-slice.md) — Waypoints on the Map — Implementation Plan; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md) — Roles and Resource Sharing — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/specs/2026-08-15-auth-api-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/specs/2026-08-15-auth-api-design.md) — Authentication API (Register / Login) — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/specs/2026-08-15-resource-crud-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/specs/2026-08-15-resource-crud-design.md) — Resource CRUD (Waypoints, Tracks, Sharing) — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/specs/2026-08-17-flutter-auth-map-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/specs/2026-08-17-flutter-auth-map-design.md) — Flutter Frontend: Auth + Empty Map — Design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/specs/2026-08-22-waypoints-map-slice-design.md](/home/kalys/Projects/программирование/alpinequest-saas/.claude/worktrees/waypoints-map-slice/docs/superpowers/specs/2026-08-22-waypoints-map-slice-design.md) — Waypoints on the map — design; совпадает с другими экземплярами.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-08-12-roles-and-sharing-schema.md) — Roles and Resource Sharing Schema Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-08-15-auth-api.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-08-15-auth-api.md) — Auth API (Register / Login / Me) Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-08-16-resource-crud.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-08-16-resource-crud.md) — Resource CRUD (Waypoints, Tracks, Sharing) Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-08-17-flutter-auth-map.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-08-17-flutter-auth-map.md) — Flutter Frontend: Auth + Empty Map Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-08-22-track-recording-slice.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-08-22-track-recording-slice.md) — Track Recording Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-08-22-waypoints-map-slice.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-08-22-waypoints-map-slice.md) — Waypoints on the Map — Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-13-track-view-measurement.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-13-track-view-measurement.md) — Track View & Measurement Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-13-waypoint-crosshair-color.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-13-waypoint-crosshair-color.md) — Waypoint Crosshair Creation + Custom Color Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-15-waypoint-custom-icons.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-15-waypoint-custom-icons.md) — Waypoint custom icons Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-16-mediafile-management-icons.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-16-mediafile-management-icons.md) — mediafile file management (core) + custom-types entry point Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-21-remove-auth-single-user.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-21-remove-auth-single-user.md) — Remove client auth, single implicit user — Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-25-crosshair-menu.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-25-crosshair-menu.md) — Crosshair Menu Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-25-info-panel.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-25-info-panel.md) — Info Panel Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-25-menu-panels.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-25-menu-panels.md) — Menu Panels Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-25-point-info.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/plans/2026-09-25-point-info.md) — Point Info (i) Implementation Plan.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-08-12-roles-and-sharing-design.md) — Roles and Resource Sharing — Design.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-08-15-auth-api-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-08-15-auth-api-design.md) — Authentication API (Register / Login) — Design.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-08-15-resource-crud-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-08-15-resource-crud-design.md) — Resource CRUD (Waypoints, Tracks, Sharing) — Design.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-08-17-flutter-auth-map-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-08-17-flutter-auth-map-design.md) — Flutter Frontend: Auth + Empty Map — Design.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-08-22-track-recording-slice-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-08-22-track-recording-slice-design.md) — Track recording — design.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-08-22-waypoints-map-slice-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-08-22-waypoints-map-slice-design.md) — Waypoints on the map — design.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-13-track-view-measurement-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-13-track-view-measurement-design.md) — Track view & measurement — design.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-13-waypoint-crosshair-color-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-13-waypoint-crosshair-color-design.md) — Waypoint crosshair creation + custom color — design spec.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-15-waypoint-custom-icons-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-15-waypoint-custom-icons-design.md) — Waypoint custom icons — design spec.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-16-mediafile-management-icons-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-16-mediafile-management-icons-design.md) — mediafile file management (core) + custom-types entry point — design spec.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-21-remove-auth-single-user-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-21-remove-auth-single-user-design.md) — Remove client auth, single implicit user — design.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-25-crosshair-menu-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-25-crosshair-menu-design.md) — Crosshair context menu, target measurement, zoom buttons — design.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-25-info-panel-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-25-info-panel-design.md) — Information and coordinates panel (top-left overlay) — design.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-25-menu-panels-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-25-menu-panels-design.md) — Menu panels over the map — design.

- [/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-25-point-info-design.md](/home/kalys/Projects/программирование/alpinequest-saas/docs/superpowers/specs/2026-09-25-point-info-design.md) — «Информация (i)» point details — design.

## Память Claude Code — 27 файлов

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/MEMORY.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/MEMORY.md) — без заголовка.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/app-ui-tweaks-2026-10-03.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/app-ui-tweaks-2026-10-03.md) — Правки приложения от 2026-10-03 (закоммичены 2026-10-07 в 8931753) (дороги гибрида на клиенте, кнопка (i), прицел, живые X/Y) и планшет Lenovo с плохим USB.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/flutter-analyze-cyrillic-path.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/flutter-analyze-cyrillic-path.md) — flutter analyze crashes (FormatException) because the repo path contains «программирование»; use dart analyze instead.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/flutter-android-build-jdk21.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/flutter-android-build-jdk21.md) — Android build of app/ needs JDK 21 (maplibre_gl); use `mise exec java@temurin-21 --`, because a JAVA_HOME override gets reset to 17.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/git-workflow-prefs.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/git-workflow-prefs.md) — The user commits straight to main, pushes only on request, and keeps experiments off main in local branches.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/map-server-build.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/map-server-build.md) — Собственный сервер карт (SabyrMap): рабочий план в ~/Downloads/MAP_SERVER_PLAN.md, фазы, прогресс. Фаза 1 (инфраструктура) готова..

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/map-version-v1-pending.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/map-version-v1-pending.md) — Что такое версия карт v1 и какие правки по ней отложены (пользователь сказал пока не исправлять, 2026-10-01).

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/maplibre-mapview-virtual-display.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/maplibre-mapview-virtual-display.md) — maplibre_gl MapViews live in a Flutter virtual display, not the activity window; find them via platform views.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/no-login-single-user.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/no-login-single-user.md) — Приложение без входа; сервер AUTH_DISABLED=true (один пользователь), защита — сеть/VPN. Решено 2026-10-01..

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/on-screen-landmarks-ldk.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/on-screen-landmarks-ldk.md) — «Метки на экране», .ldk objects, landmark logic layer, and stage 3 (map draws all types from the index, Waypoint model removed, 2026-10-16).

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/orthophoto-folder.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/orthophoto-folder.md) — Orthophotos live in mediafile/orthophoto on the phone (any .mbtiles = one territory); drone button is a one-tap on/off switch; only files near the screen load (a46f4e3).

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/phone-device-quirks.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/phone-device-quirks.md) — User's test phone NX809J (serial 912532310413) — Karing VPN breaks map loading, logcat off by default, needs adb reverse for API.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/rename-alpinequest-sabyrmap.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/rename-alpinequest-sabyrmap.md) — Продукт переименован AlpineQuest → SabyrMap. Меняли только отображаемое имя; идентификаторы и ссылки на сторонний APK не трогали..

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/repo-windows-leftovers.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/repo-windows-leftovers.md) — The repo was copied from Windows; CRLF is fixed, but .claude/worktrees still holds ~150 agent notes the user wants to keep for now; no git identity configured.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/roads-overlay-experiment.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/roads-overlay-experiment.md) — The «Дороги, улицы и дома» vector overlay is a local-only experiment on branch experiment/roads-overlay; do not push or merge it unless asked.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/satellite-mbtiles-google.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/satellite-mbtiles-google.md) — The user's offline satellite map of Ukraine (.mbtiles) is scraped Google imagery; it lives only on the test phone, never in the repo, APK or server.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/satellite-tile-serving-plan.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/satellite-tile-serving-plan.md) — Draft plan (not started) for serving high-quality satellite tiles from the server — WebP PMTiles on object storage + CDN, per-region offline .mbtiles extracts; measured numbers.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/sprint9-ui-integration.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/sprint9-ui-integration.md) — Sprints 1–8 (local landmark files, explorer, maps, navigation, backup…) are being wired into the existing UI; user chose to keep MapLibre+riverpod and move waypoints from the server to local files.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/stand-deploy.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/stand-deploy.md) — Переезд сервера карт на тестовый стенд (хранилище карт там же): инструкция docs/deploy-stand.md, блокер TLS в Dart, открытые вопросы.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/stand-ssh-access.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/stand-ssh-access.md) — Stand SSH works by key (~/.ssh/id_ed25519, added 2026-10-14); scp is broken, upload with ssh 'cat > f'.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/storage-paths-mock.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/storage-paths-mock.md) — Waypoint group paths are mocks (StoragePaths root com.sabyrmap.app); the user will switch to the real app folder later; applicationId rename is a separate decision.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/target-line-next-step.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/target-line-next-step.md) — «Задать цель» line lag on fast flings: resolved by hiding the line while the map moves fast (82ad08f); overlays rejected.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/world-base-map.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/world-base-map.md) — Three map tiers like the reference app (base → chosen map → layers); the built-in world base map is Natural Earth z0–5 shipped in the APK.

- [/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/yandex-roads-layer.md](/home/kalys/.claude/projects/-home-kalys-Projects------------------alpinequest-saas/memory/yandex-roads-layer.md) — Яндекс дороги (слой)": vector roads z0–17 tiled on the stand; deployed 2026-10-14 with the Zolotoj Kolodez snapshot; APK pending.

- [/home/kalys/.claude/projects/-home-kalys/memory/MEMORY.md](/home/kalys/.claude/projects/-home-kalys/memory/MEMORY.md) — без заголовка.

- [/home/kalys/.claude/projects/-home-kalys/memory/projects-yandex-backup.md](/home/kalys/.claude/projects/-home-kalys/memory/projects-yandex-backup.md) — ~/Projects is two-way synced daily to Yandex Disk (Linux/Projects) via rclone bisync + systemd user timer.

- [/home/kalys/.claude/projects/-home-kalys/memory/sabyrmap-project.md](/home/kalys/.claude/projects/-home-kalys/memory/sabyrmap-project.md) — SabyrMap (бывш. AlpineQuest) — путь к репо, как пересобрать APK под стенд, и как вшить ЛБС.kml в приложение как метки..

## Внешний план сервера — 1 файлов

- [/home/kalys/Downloads/MAP_SERVER_PLAN.md](/home/kalys/Downloads/MAP_SERVER_PLAN.md) — План работ: собственный сервер карт для SabyrMap.
