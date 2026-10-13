# MT_HUB Backend

Spring Boot 3.4.4 + PostgreSQL backend for MT_HUB.

## Database migrations

Schema changes are managed with [Flyway](https://flywaydb.org/), not Hibernate. `spring.jpa.hibernate.ddl-auto` is pinned to `validate` — Hibernate checks the schema matches the entities on startup but never creates or alters tables. Flyway is the only thing that changes the schema.

Migration files live in `src/main/resources/db/migration` and run automatically on application startup, in filename order. `V1__init.sql` is the baseline: it reproduces the schema that previously existed in the shared database (created by hand / a one-off `ddl-auto=update` run), so a brand new environment can `./gradlew bootRun` against an empty database and end up with the same schema everyone else has.

### Adding a schema change

1. Create a new file named `V<next-number>__<short_description>.sql` in `src/main/resources/db/migration` (e.g. `V2__add_users_role.sql`). Versions must be sequential and, once merged, a migration file must never be edited — ship a new `V<n>__...sql` instead.
2. Write plain DDL/DML for the change.
3. Update the corresponding JPA entity/entities to match.
4. Run the app locally (`./gradlew bootRun`) — Flyway applies the new migration and Hibernate's `validate` check confirms the entities and schema agree. If they don't, the app fails to start with a schema-mismatch error instead of silently drifting.
5. Commit the migration file alongside the entity change so they land in the same PR.

### Local setup

Point `spring.datasource.*` (see `src/main/resources/application.yaml`) at an empty PostgreSQL database and start the app — Flyway creates the full schema from the migration files before Hibernate validates it. No manual DDL or temporary `ddl-auto` flips are needed.

## OAuth secrets

The Kakao/Naver/Google client id and secret in `application.yaml` are read from environment variables — nothing is committed:

```
OAUTH_KAKAO_CLIENT_ID
OAUTH_KAKAO_CLIENT_SECRET
OAUTH_NAVER_CLIENT_ID
OAUTH_NAVER_CLIENT_SECRET
OAUTH_GOOGLE_CLIENT_ID
OAUTH_GOOGLE_CLIENT_SECRET
```

Set these in your shell or IDE run configuration before starting the app. Without them, the app still starts but OAuth login for that provider won't work.

## Cloud deployment

Everything that was hardcoded to `localhost` is now an environment variable with a localhost-based default, so local dev (`./gradlew bootRun`) still works unchanged with zero env vars set. For a real deployment, set:

| Variable | Purpose | Local default |
|---|---|---|
| `PORT` | HTTP port (most PaaS platforms inject this) | `8080` |
| `DB_URL` / `DB_USERNAME` / `DB_PASSWORD` | PostgreSQL connection | `jdbc:postgresql://localhost:5432/mt_hub` / `postgres` / `1234` |
| `JWT_SECRET` | **Must be overridden** — the default value is committed to git and now public | (dev-only placeholder) |
| `JWT_EXPIRATION_MS` | Token lifetime in ms | `86400000` (24h) |
| `FILE_UPLOAD_DIR` | Where uploaded images are written on disk | `uploads/services` |
| `FILE_BASE_URL` | Public URL prefix returned to clients for uploaded images — set to `https://<this backend's domain>/files/services` | `http://localhost:8080/files/services` |
| `OAUTH_{KAKAO,NAVER,GOOGLE}_CLIENT_ID` / `_CLIENT_SECRET` | Already required for OAuth to work at all | — |
| `OAUTH_{KAKAO,NAVER,GOOGLE}_REDIRECT_URI` | Set to `https://<this backend's domain>/api/oauth/{provider}/callback` | `http://localhost:8080/api/oauth/{provider}/callback` |

**Before OAuth login will work on the deployed domain**, the new redirect URI for each provider must also be added in that provider's own developer console (Kakao Developers / Naver Developers / Google Cloud Console) — this is not something that can be done from code.

**File storage caveat**: uploaded images are still written to local disk (`FILE_UPLOAD_DIR`). Most container platforms (Cloud Run, Render, Railway, ECS Fargate, etc.) have an ephemeral filesystem — uploaded images will be lost on every redeploy/restart unless the platform's persistent volume feature is attached to that path, or storage is moved to an object store (S3-compatible) instead. Fine for a one-off test; revisit before anything long-lived.

A `Dockerfile` is included (multi-stage Gradle build → JRE runtime):
```bash
docker build -t mthub-backend .
docker run -p 8080:8080 --env-file .env mthub-backend
```

