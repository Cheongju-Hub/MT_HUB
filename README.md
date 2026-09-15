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
