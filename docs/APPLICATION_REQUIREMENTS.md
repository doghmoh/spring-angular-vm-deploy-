# What your application must provide

## Backend

- Maven with the wrapper (`mvnw`), producing exactly one jar in `target/`
- Java version matching `JAVA_VERSION`
- A production profile, named in `SPRING_PROFILE`
- These environment variables are read: `SPRING_PROFILES_ACTIVE`, `SERVER_ADDRESS`, `SERVER_PORT`,
  `DB_URL`, `DB_USER`, `DB_PASSWORD`
- PostgreSQL, with the schema created by Flyway or Liquibase (`ddl-auto: validate`)
- Spring Boot Actuator readiness at `HEALTH_PATH`
- The API under `API_PREFIX`

Example `application-prod.yaml`:

```yaml
spring:
  datasource:
    url: ${DB_URL}
    username: ${DB_USER}
    password: ${DB_PASSWORD}
  jpa:
    hibernate:
      ddl-auto: validate
  flyway:
    clean-disabled: true

server:
  # the real client address comes from Nginx; the application listens on 127.0.0.1 only
  forward-headers-strategy: framework
  shutdown: graceful

management:
  endpoint:
    health:
      probes:
        enabled: true
```

## Optional settings

The installation fills these variables. Put your own names in `project.conf`, or leave a name empty.

| `project.conf` | Value written on the server |
|---|---|
| `JWT_SECRET_VAR` | A random token signing secret |
| `STORAGE_DIR_VAR` | The folder for uploaded files, included in the backup |
| `ADMIN_USER_VAR`, `ADMIN_PASSWORD_VAR` | The first administrator, asked during installation |

## Frontend

- Angular, with `lint` and `test` npm scripts, and a committed `package-lock.json`
- API calls use relative URLs (`/api/...`): Nginx serves both on the same address, so no CORS is needed
- `FRONTEND_DIR_DEFAULT`, `FRONTEND_DIST` and `FRONTEND_INDEX` match your project

A frontend in its own repository also works: set `FRONTEND_DIR` in `deploy.env`.
