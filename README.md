# SynologyGitHubRunner

A custom GitHub Actions **self-hosted runner** image, built on
[myoung34/github-runner](https://github.com/myoung34/docker-github-actions-runner)
and run on a Synology NAS with Container Manager. It handles builds and deploys
on the local network.

## How it fits together

```
 this repo ──push / tag / weekly──▶ GitHub Actions (ubuntu-latest)
                                      │  builds linux/amd64 + linux/arm64
                                      ▼
                         ghcr.io/djohnnie/synologygithubrunner
                                      │  docker pull
                                      ▼
                     Synology NAS · Container Manager project
                                      │  registers with ACCESS_TOKEN
                                      ▼
                  GitHub repo/org → Settings → Actions → Runners
                                      │
                       jobs with runs-on: [self-hosted, nas]
```

| File | Purpose |
| --- | --- |
| `Dockerfile` | Pins the base image and applies Ubuntu security updates. The base already includes git, curl, jq, rsync, openssh-client, ca-certificates, the Docker CLI and `gh`. |
| `.github/workflows/build-image.yml` | Builds the image on GitHub-hosted runners and pushes it to GHCR. Pull requests are built but not pushed. A weekly scheduled build picks up OS updates. |
| `.github/dependabot.yml` | Weekly PRs for a newer base image and newer action versions. |
| `compose.yml` | The Container Manager project. |
| `.env.example` | Template for the runner settings (`.env`, which git ignores). |

Image tags: `latest` (default branch), `sha-<short sha>`, `X.Y.Z` / `X.Y` / `X`
from `vX.Y.Z` git tags, and `YYYYMMDD` for scheduled builds.

The image is never built on the NAS runner itself (`runs-on: ubuntu-latest`).

## 1. Create the access token (fine-grained PAT)

GitHub → **Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token**.

- **Repository runner** (`RUNNER_SCOPE=repo`): under *Repository access*, select the
  repository. Under *Repository permissions*, set **Administration: Read and write**.
- **Organization runner** (`RUNNER_SCOPE=org`): set *Resource owner* to the
  organization. Under *Organization permissions*, set **Self-hosted runners: Read and write**.

Give it an expiry date and a reminder to rotate it. The runner uses this token to
get a fresh registration token each time it starts. With `EPHEMERAL=true` that
happens after every job, so an expired token stops the runner from coming back.

## 2. Let the NAS pull from GHCR

Choose one:

- **Make the package public**: GitHub → your profile → **Packages →
  synologygithubrunner → Package settings → Change visibility → Public**. The image
  contains no secrets; settings are only supplied at runtime.
- **Keep it private**: create a *classic* PAT with only the **`read:packages`**
  scope. In Container Manager → **Registry → Settings → Add**, add `https://ghcr.io`
  with your GitHub username and that PAT as the password, then select it as the
  active registry when pulling.

The package only appears after the workflow has pushed once (a merge to `main`,
or a manual **Run workflow**).

## 3. Set up the project in Container Manager

1. In **File Station**, create these folders under the `docker` share:
   - `/volume1/docker/github-runner`
   - `/volume1/docker/github-runner/work`
2. Copy `compose.yml` into `/volume1/docker/github-runner/`.
3. Copy `.env.example` to `/volume1/docker/github-runner/.env` and fill it in
   (scope, repo URL or org name, token, runner name, labels).
   If your volume isn't `volume1`, change the path in both places in `compose.yml`.
   The host path and the container path must stay identical.
4. **Container Manager → Project → Create**: give it a name such as
   `github-runner`, set the path to `/volume1/docker/github-runner`, choose
   **Use existing docker-compose.yml**, skip the web portal settings, and finish.
   The image is pulled and the container starts.
5. On GitHub, open the repo or org **Settings → Actions → Runners**. The runner
   should be listed with status **Idle**. If it isn't, check the container log in
   Container Manager (**Container → github-runner → Log**).

## 4. Use it in a workflow

```yaml
jobs:
  deploy:
    runs-on: [self-hosted, nas]
    steps:
      - uses: actions/checkout@v7
      - run: docker compose up -d --build
      - run: rsync -av ./site/ deploy@webserver.lan:/srv/www/
```

## 5. Updating

When a new image has been published (Dependabot bump merged, tag pushed, or the
weekly rebuild):

1. **Container Manager → Image**: select
   `ghcr.io/djohnnie/synologygithubrunner:latest` and choose **Update** (or pull
   it again from **Registry**).
2. **Container Manager → Project → github-runner → Action → Build** (or
   **Stop**, then **Build**) to recreate the container from the new image.

The GitHub runner binary auto-updates itself inside the container, so the
container keeps working between image updates. Image updates bring OS patches
and a newer base.

## Security notes

- **Never attach this runner to a public repository.** Anyone can open a pull
  request from a fork, and that PR's workflow would run on your NAS, inside your
  network. Use it only with private repositories, or with an org whose
  repositories are all private. For an org runner, restrict it with a runner
  group to selected repositories.
- **Mounting `/var/run/docker.sock` is effectively root on the NAS.** Any job
  can start a privileged container that mounts the host filesystem. Treat
  everyone who can push workflow changes to the attached repos as a NAS admin.
- Keep `.env` out of git (it's in `.gitignore`). Give the PAT the minimum
  permission and an expiry date.
- `EPHEMERAL=true` removes leftover state between jobs inside the runner, but not
  anything a job did through the Docker socket (containers, images, volumes on
  the host). Clean those up in your workflows or periodically on the NAS.
