# Oracle Todo

A legacy-style Oracle Todo application: all business logic lives in the database
(PL/SQL packages + triggers), with an old-school PL/SQL Web Toolkit UI served by
ORDS. Built as a test fixture for a database-modernization exercise.

## Prerequisites

- Podman (or Docker) with Compose.
- Give the VM at least 4 GB RAM (Oracle needs it):

  ```bash
  podman machine stop
  podman machine set --memory 6144 --cpus 4
  podman machine start
  ```

## Start

```bash
podman compose up -d
podman logs -f oracle-todo-runner   # watch the DB + web UI build
```

First boot is slow: Oracle initialises the database and ORDS installs itself
(10–15 min). Every step is idempotent, so re-running `up` is safe.

## Access

- **Web UI:** <http://localhost:8181/ords/todo/ui/home>
- **Log in** with a seeded user:

  | Username | Password   | Role  |
  |----------|------------|-------|
  | `alice`  | `alice123` | admin |
  | `carol`  | `carol123` | admin |
  | `bob`    | `bob123`   | user  |
  | `dave`   | `dave123`  | user  |
  | `erin`   | `erin123`  | user  |

- **Connect to the DB directly:**

  ```bash
  podman exec -it oracle-todo-db sqlplus todo_app/todo_app@//localhost:1521/FREEPDB1
  ```

## Tear down

```bash
podman compose down -v
```

## Documentation

See [`docs/`](./docs) for the full details:

- [`docs/database.md`](./docs/database.md) — schema, business rules, and script order.
- [`docs/web-ui.md`](./docs/web-ui.md) — the PL/SQL Web Toolkit UI and where logic lives.
