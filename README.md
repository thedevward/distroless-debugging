# Why did my container break? Debugging distroless images without a shell

When a container misbehaves in production, muscle memory takes over: pop the car's hood (`docker exec -it <container> sh`) and start poking around with `ls`, `cat`, `curl` and other utilities.

Traditional base images like `python:3.12-slim` are like a convertible dragging a whole camping shop's inventory worth in a trailer. Shells, package managers, network tools, and dozens of binaries your app never touches. Great when something breaks at 2:00 AM, until a CVE drops in one of those extra packages and gives an attacker a foothold.

**Distroless** images, i.e., [Chainguard's Python images](https://images.chainguard.dev/directory/image/python/versions), work more like a sports car. Everything non-essential is stripped out: no `/bin/sh`, no `apt`, no `curl`, no `ping`. Just your code and the Python runtime.

When a sports car breaks down, you don't weld a toolbox onto its roof. You send in a fast and light motorbike (an ephemeral debug sidecar) to inspect what went wrong, fix the underlying issue, and keep the production image clean instead.

```mermaid
flowchart LR
  subgraph Convertible["1. Legacy image (python:3.12-slim)"]
    L1["App + bash + curl + apt"] -->|docker exec sh| L2["Easy debug, trailer full of CVEs"]
  end

  subgraph Sportscar["2. Distroless prod (:latest)"]
    D1["App + Python runtime ONLY"] -->|docker exec sh| D2["FAILS: No /bin/sh in PATH"]
  end

  subgraph Motorbike["3. Sidecar workflow"]
    M1["Attach busybox sidecar & inspect /proc"] --> M2["Fix config/UIDs & ship :latest"]
  end

  D1 -.->|Temporary sidecar / :latest-dev| M1
```

## Prerequisites

- Docker with the `docker buildx` plugin installed
- `make`
- [Grype](https://github.com/anchore/grype) (for vulnerability scanning)

## Walkthrough

### 1. Weigh the trailer (`make scan`)

Compare `python:3.12-slim` against a Chainguard distroless image before touching any code:

```bash
make scan
```

Check the package count and fixable CVEs Grype reports for `python:3.12-slim` vs `lab-python:latest`. Every package left out of the image is one less security patch to worry about long-term.

### 2. Watch the sportscar break down (`make break`)

Build and run `02-distroless-broken/Dockerfile`:

```bash
make break
```

The container starts and immediately exits:

```text
Starting lab-python service...
ERROR: Required config not found at /app/config/settings.json
```

Two things make this tricky in a distroless image:
- No `/bin/sh` at build time: `RUN mkdir -p /app/data` in a shell-less `Dockerfile` fails during `docker buildx build` because BuildKit has no `/bin/sh` to invoke. (In `02-distroless-broken/Dockerfile`, that `RUN` instruction was removed so the image builds cleanly and fails at runtime instead)
- No `docker exec ... sh` at runtime: Even if the container stayed running, there is no shell binary inside the image to exec into

### 3. Send in the motorbike (`make debug-sidecar`)

Rather than baking debug utilities into production images, attach a short-lived `busybox` sidecar that shares the target container's PID and network namespaces:

```bash
make debug-sidecar
```

Inside the `/ $` prompt, inspect the target container:

```sh
# Check user identity (Chainguard images default to nonroot UID 65532)
id

# List shared processes (PID 1 is the target container)
ps

# Inspect the target container's filesystem via /proc/1/root
ls -la /proc/1/root/app /proc/1/root/app/config /proc/1/root/app/data
```

A couple of caveats to keep in mind:
- Shared PID/network doesn't mean shared root filesystem: running `ls /app` inside the sidecar lists the `busybox` filesystem, not your Python app's. Use `/proc/1/root/...` to inspect the target container's files, or use `:latest-dev` while iterating locally
- Non-root permissions (`65532:65532`): distroless images run as `nonroot` by default, so writable directories like `/app/data` must be owned by `65532:65532`

Type `exit` when you're done. The `Makefile` trap cleans up the temporary container automatically.

### 4. Ship the production fix (`make fix-prod`)

Apply the fixes in `03-debugging/Dockerfile.prod`:
- Copy `settings.example.json` to `/app/config/settings.json` with `--chown=65532:65532`
- Create `/app/data` without a shell by copying a placeholder file (`COPY --chown=65532:65532 app/settings.example.json /app/data/.keep`)

Run the production build:

```bash
make fix-prod
Starting lab-python service...
Service initialized cleanly using /app/config/settings.json
```

### 5. Clean up

```bash
make clean
```

## Why bother?

- Your production image stays minimal, non-root, and shell-free
- No separate "debug build" drifting away from what ships
- Ephemeral sidecars and `:latest-dev` give you full visibility when something breaks, then disappear without leaving extra binaries behind