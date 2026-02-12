# ICPC Live v3 — Docker Deployment

[**繁體中文版 README**](README.ZH.md)

A Docker-based deployment for [ICPC Live v3](https://github.com/icpc/live-v3), the broadcast overlay system used in ICPC programming contests. This setup downloads the pre-built JAR from GitHub Releases and runs it inside a lightweight container, with support for both development and production modes.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Project Structure](#project-structure)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
  - [Environment Variables (.env)](#environment-variables-env)
  - [Java Options](#java-options)
  - [Config Directory](#config-directory)
- [Development Mode vs Production Mode](#development-mode-vs-production-mode)
  - [Development Mode (Default)](#development-mode-default)
  - [Production Mode](#production-mode)
- [Common Operations](#common-operations)
  - [View Logs](#view-logs)
  - [Restart the Service](#restart-the-service)
  - [Stop and Remove](#stop-and-remove)
  - [Rebuild After Changes](#rebuild-after-changes)
  - [Upgrade to a New Version](#upgrade-to-a-new-version)
  - [Run on a Different Port](#run-on-a-different-port)
- [Architecture Overview](#architecture-overview)
  - [Base Image](#base-image)
  - [Process Flow](#process-flow)
  - [Security](#security)
  - [Health Check](#health-check)
- [Web Interfaces](#web-interfaces)
- [Verification Steps](#verification-steps)
- [Troubleshooting](#troubleshooting)
  - [Docker build GID/UID conflicts](#docker-build-fails-with-groupadd-gid-1000-already-exists)
  - [Startup error: unknown key 'url'](#startup-error-encountered-an-unknown-key-url)
  - [Startup error: advanced.json outdated](#startup-error-advancedjson-is-outdated)
  - [Event feed 404](#event-feed-keeps-returning-404)
  - [Emulation stuck waiting for Finalized](#emulation-stuck-on-waiting-for-contest-to-become-finalized)
- [References](#references)
- [License](#license)

## Prerequisites

| Requirement      | Minimum Version |
|------------------|-----------------|
| Docker Engine    | 20.10+          |
| Docker Compose   | V2 (`docker compose`) |
| Internet access  | Required for initial build (downloads JAR from GitHub) |

## Project Structure

```
icpc-live-v3/
├── .dockerignore          # Files excluded from Docker build context
├── .env                   # Environment variables for Docker Compose
├── Dockerfile             # Container image definition
├── compose.yml     # Service orchestration
├── entrypoint.sh          # Container entrypoint script
├── README.md              # This file (English)
├── README.ZH.md           # Traditional Chinese documentation
└── config/
    ├── advanced.json      # Advanced overlay settings
    ├── creds.json         # Credentials for production mode
    └── settings.json      # Contest data source settings
```

## Quick Start

```bash
# 1. Clone or navigate to this directory
cd icpc-live-v3

# 2. Build the image and start the container
docker compose up -d --build

# 3. Verify the container is running
docker compose ps

# 4. Open in browser
#    Admin panel:  http://localhost:8080/admin
#    Overlay view: http://localhost:8080/overlay
```

The default configuration starts in **development mode** with authentication disabled (`--no-auth`).

## Configuration

### Environment Variables (.env)

The `.env` file is read automatically by Docker Compose. Available variables:

| Variable           | Default  | Description                                      |
|--------------------|----------|--------------------------------------------------|
| `LIVE_V3_VERSION`  | `3.5.0`  | ICPC Live v3 release version to download and run |
| `HOST_PORT`        | `8080`   | Host port mapped to the container's port 8080    |
| `JAVA_OPTS`        | *(empty)* | JVM options passed to the application           |

Example `.env`:

```env
LIVE_V3_VERSION=3.5.0
HOST_PORT=8080
# JAVA_OPTS=-Xmx1g -Xms512m
```

### Java Options

JVM memory settings are controlled via the `JAVA_OPTS` environment variable.

- **If `JAVA_OPTS` is not set or empty**: the entrypoint script applies a sensible default of `-Xmx512m -Xms256m`.
- **If `JAVA_OPTS` is explicitly set**: the provided value is used as-is.

To customize, uncomment and edit the `JAVA_OPTS` line in `.env`:

```env
JAVA_OPTS=-Xmx1g -Xms512m
```

### Config Directory

The `config/` directory is bind-mounted into the container at `/app/config`. It contains:

#### `config/settings.json`

Contest data source configuration. Provide a pre-filled configuration, or start with an empty object `{}` and configure through the Admin panel.

**DOMjudge example** — DOMjudge exposes a [CLICS-compatible Contest API](https://www.domjudge.org/docs/manual/main/contest-api.html):

```json
{
  "type": "clics",
  "feeds": [
    {
      "source": {
        "url": "https://domjudge.example.com/api",
        "login": "admin",
        "password": "secret"
      },
      "contestId": "external-id"
    }
  ]
}
```

- `url`: DOMjudge API root path (up to `/api` only, without contest path).
- `contestId`: Contest ID (query `https://domjudge.example.com/api/v4/contests` to find `External ID`).
- `login` / `password`: A DOMjudge account with at least the **API reader** or **Admin** role.

> **Note**: Since v3.5.0, the CLICS settings format uses a `feeds` array structure. The legacy flat `url` / `login` / `password` format is no longer supported.

**Replaying a finished contest (Emulation mode)** — To simulate replaying a finalized contest, add an `emulation` section:

```json
{
  "type": "clics",
  "feeds": [
    {
      "source": {
        "url": "https://domjudge.example.com/api",
        "login": "admin",
        "password": "secret"
      },
      "contestId": "external-id"
    }
  ],
  "emulation": {
    "speed": 10,
    "startTime": "2026-01-01 09:00"
  }
}
```

| Emulation Parameter    | Description                                                |
|------------------------|------------------------------------------------------------|
| `speed`                | Playback speed. `1` = real-time, `10` = 10x, `50` = fast  |
| `startTime`            | Simulated contest start time                               |
| `useRandomInProgress`  | (Optional, default `true`) Randomize in-progress submission states |

> **Important**: Emulation mode requires the contest to be **finalized** in DOMjudge; otherwise, the system will wait indefinitely.

Refer to the [live-v3 documentation](https://github.com/icpc/live-v3) for other supported data source types (Codeforces, PCMS, etc.).

#### `config/advanced.json`

Advanced overlay display settings. Start with `[]` (empty array) for defaults. Settings can also be adjusted at runtime through the Admin panel.

> **Note**: Since v3.5.0, the format changed from object `{}` to array `[]`. If using the old format, the application will auto-generate an `advanced.json.upgraded` file — replace the original with the upgraded version.

#### `config/creds.json`

Credentials file used in **production mode** to protect the Admin panel. The default placeholder:

```json
{
  "cds_password": "CHANGE_ME"
}
```

> **Warning**: Always change `CHANGE_ME` to a strong password before enabling production mode.

## Development Mode vs Production Mode

### Development Mode (Default)

The Dockerfile's default `CMD` includes the `--no-auth` flag, which disables authentication on the Admin panel. This is ideal for local testing and development.

```bash
# Simply start the service — no extra configuration needed
docker compose up -d --build
```

The effective command inside the container:

```
java -Xmx512m -Xms256m -jar /app/live-v3.jar \
  --config-directory=/app/config --no-auth -p 8080
```

### Production Mode

To enable authentication, override the default `CMD` by uncommenting the `command` line in `compose.yml`:

1. **Set a strong password** in `config/creds.json`:

   ```json
   {
     "cds_password": "your-strong-password-here"
   }
   ```

2. **Edit `compose.yml`** — uncomment the `command` line:

   ```yaml
   services:
     live-v3:
       # ...
       command: ["--config-directory=/app/config", "--creds=/app/config/creds.json", "-p", "8080"]
   ```

3. **Restart the service**:

   ```bash
   docker compose up -d
   ```

The Admin panel (`/admin`) will now require authentication.

## Common Operations

### View Logs

```bash
# Follow logs in real time
docker compose logs -f

# Show last 100 lines
docker compose logs --tail 100
```

### Restart the Service

```bash
docker compose restart
```

### Stop and Remove

```bash
# Stop and remove the container (config files on host are preserved)
docker compose down
```

### Rebuild After Changes

If you modify `Dockerfile`, `entrypoint.sh`, or want to re-download the JAR:

```bash
docker compose up -d --build
```

### Upgrade to a New Version

1. Edit `.env` and set the new version:

   ```env
   LIVE_V3_VERSION=3.6.0
   ```

2. Rebuild and restart:

   ```bash
   docker compose up -d --build
   ```

This downloads the new JAR from GitHub Releases and creates a new image tagged with the version number.

### Run on a Different Port

Edit `.env`:

```env
HOST_PORT=9090
```

Then restart:

```bash
docker compose up -d
```

The application is now accessible at `http://localhost:9090`.

## Architecture Overview

### Base Image

- **`eclipse-temurin:17-jre`** — Debian-based OpenJDK 17 JRE from Adoptium. Chosen for broad compatibility and reliable glibc support.

### Process Flow

```
Host                         Container
─────                        ─────────
docker compose up
  └─► Dockerfile
        ├─ apt-get install curl, tini
        ├─ Create non-root user (appuser)
        └─ Download live-v3.jar from GitHub Releases
              │
              ▼
        tini (PID 1)
          └─► entrypoint.sh
                └─► java $JAVA_OPTS -jar live-v3.jar [CMD args...]
                      │
                      ├─ /admin    (Admin panel)
                      └─ /overlay  (Broadcast overlay)
```

### Security

- **Non-root execution**: The application runs as `appuser` (UID 1000), not root.
- **Tini init**: [Tini](https://github.com/krallin/tini) runs as PID 1, ensuring proper signal forwarding and zombie process reaping.
- **Minimal packages**: Only `curl` (for health checks) and `tini` are installed beyond the base JRE image.

### Health Check

Docker Compose is configured with a health check that polls the root endpoint:

```
curl -f http://localhost:8080/ || exit 1
```

| Parameter      | Value |
|----------------|-------|
| Interval       | 30s   |
| Timeout        | 10s   |
| Retries        | 3     |
| Start period   | 15s   |

Check health status:

```bash
docker inspect --format='{{.State.Health.Status}}' icpc-live-v3
```

## Web Interfaces

| Interface | URL                             | Description                                    |
|-----------|---------------------------------|------------------------------------------------|
| Admin     | `http://localhost:8080/admin`   | Contest configuration, widget control, presets  |
| Overlay   | `http://localhost:8080/overlay` | Transparent overlay for OBS / broadcast software |

> Replace `8080` with your configured `HOST_PORT` if changed.

### Using with OBS Studio

1. Add a **Browser Source** in OBS.
2. Set the URL to `http://localhost:8080/overlay`.
3. Set width/height to match your broadcast resolution (e.g., 1920x1080).
4. Ensure **"Shutdown source when not visible"** is unchecked.

## Verification Steps

After deployment, verify everything works:

```bash
# 1. Build the image
docker compose build

# 2. Start the container
docker compose up -d

# 3. Check container status
docker compose ps

# 4. Watch startup logs — look for Ktor engine started on port 8080
docker compose logs -f

# 5. Test endpoints
curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/admin
# Expected: 200

curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/overlay
# Expected: 200

# 6. Clean shutdown
docker compose down
```

## Troubleshooting

### Startup error: `Encountered an unknown key 'url'`

```
JsonDecodingException: Encountered an unknown key 'url' at element: $
```

**Cause**: Since v3.5.0, the CLICS `settings.json` format changed and no longer accepts flat `url` / `login` / `password` fields.

**Old format (not compatible with v3.5.0+)**:

```json
{
  "type": "clics",
  "url": "https://domjudge.example.com/api/v4/contests/mycontest",
  "login": "admin",
  "password": "secret"
}
```

**New format (v3.5.0+)**:

```json
{
  "type": "clics",
  "feeds": [
    {
      "source": {
        "url": "https://domjudge.example.com/api/v4",
        "login": "admin",
        "password": "secret"
      },
      "contestId": "external-id"
    }
  ]
}
```

Note that `url` only needs the API root path (up to `/api`), and the contest ID is specified separately via `contestId`.

### Startup error: `advanced.json is outdated`

```
SerializationException: It looks like, your advanced.json is outdated.
Upgraded version is stored in advanced.json.upgraded
```

**Cause**: Since v3.5.0, `advanced.json` format changed from object `{}` to array `[]`.

**Fix**: Replace the contents of `advanced.json` from `{}` to `[]`, or use the auto-generated upgraded file:

```bash
cp config/advanced.json.upgraded config/advanced.json
```

### Event feed keeps returning 404

```
WARN: Got 404 Not Found from http://domjudge.example.com/api/v4/contests/xxx/event-feed
```

**Cause**: The `contestId` is incorrect — no such contest exists in DOMjudge.

**Fix**: Query the available contests from DOMjudge:

```bash
curl -u admin:password https://domjudge.example.com/api/v4/contests
```

The `id` field in each returned contest object is the correct `contestId` to use.

### Emulation stuck on `Waiting for contest to become Finalized`

```
Waiting for contest to become Finalized to start emulation.
Current status is {"type":"over",...}
```

**Cause**: The contest has ended (`over`) but has not been **finalized** (results confirmed). Emulation mode requires the contest status to be `finalized`.

**Fix**: Finalize the contest in DOMjudge:

1. **Via web UI**: Log into DOMjudge Jury interface → navigate to the contest → click **Finalize**
2. **Via API**:
   ```bash
   curl -X PUT "https://domjudge.example.com/api/v4/contests/mycontest/finalize" \
     -u admin:password \
     -H "Content-Type: application/json" \
     -d '{"comment":"finalized","b":0}'
   ```

After finalizing, live-v3 will automatically detect the state change and begin playback.

### Container exits immediately

Check logs for errors:

```bash
docker compose logs
```

Common causes:
- **JAR download failed during build**: Verify the version exists at [GitHub Releases](https://github.com/icpc/live-v3/releases). Rebuild with `docker compose build --no-cache`.
- **Port conflict**: Another service is using port 8080. Change `HOST_PORT` in `.env`.

### Out of memory errors

Increase the JVM heap size in `.env`:

```env
JAVA_OPTS=-Xmx2g -Xms1g
```

Then restart: `docker compose up -d`.

### Config changes not taking effect

The `config/` directory is bind-mounted, so changes on the host are immediately visible inside the container. However, some settings may require a restart:

```bash
docker compose restart
```

### Health check failing

The health check may fail during startup (the 15-second start period accommodates this). If it persists:

```bash
# Check if the application is actually running
docker compose exec live-v3 curl -f http://localhost:8080/

# Check detailed health info
docker inspect --format='{{json .State.Health}}' icpc-live-v3 | python3 -m json.tool
```

### Cannot access from another machine

By default, Docker binds to `0.0.0.0`, so the service should be accessible from other machines on the network. Verify:
- Firewall rules allow traffic on the configured port.
- Use the host machine's IP address instead of `localhost`.

## References

- [ICPC Live v3 GitHub Repository](https://github.com/icpc/live-v3)
- [ICPC Live v3 Releases](https://github.com/icpc/live-v3/releases)
- [Eclipse Temurin Docker Images](https://hub.docker.com/_/eclipse-temurin)
- [Tini — A tiny but valid init for containers](https://github.com/krallin/tini)
- [Docker Compose Documentation](https://docs.docker.com/compose/)

## License

This Docker deployment configuration is provided as-is. ICPC Live v3 is maintained by the [ICPC Foundation](https://icpc.global/) — refer to the [upstream repository](https://github.com/icpc/live-v3) for its license terms.
