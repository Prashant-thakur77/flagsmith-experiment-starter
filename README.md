# Experimentation starter for self-hosted Flagsmith

[![e2e](https://github.com/Prashant-thakur77/flagsmith-experiment-starter/actions/workflows/e2e.yml/badge.svg)](https://github.com/Prashant-thakur77/flagsmith-experiment-starter/actions/workflows/e2e.yml)

Every push boots the whole starter on a clean GitHub runner and checks the decision. It also runs the read-only [`flagsmith-decision`](https://github.com/Prashant-thakur77/fork-in-the-bill/tree/main/.github/actions/flagsmith-decision) GitHub Action on the same experiment, with the registered rule in [`selfhost/starter/decision-rule.forkbill.json`](selfhost/starter/decision-rule.forkbill.json), and checks that it agrees. Add the same step to your own workflows to see a rule's outcome in the job summary.

One command turns a machine with Docker into a working experimentation setup on open-source
Flagsmith: Flagsmith 2.295.2 with Experimentation, a sample app whose sign-up button is a flag, a
pre-registered A/B experiment running on simulated visitors, and a local results dashboard that
reads Flagsmith's results, applies the registered decision rule and shows flag changes as
Flagsmith's webhook delivers them.

```sh
make quickstart        # or: selfhost/quickstart.sh
```

Use this repository as a template ("Use this template" on GitHub), or clone it.

![The results dashboard: Flagsmith's results, the registered rule's outcome, the flag's split and the webhook feed](docs/results-dashboard.png)

## Why it exists

Each row is something that slowed us down while setting up self-hosted Flagsmith for an experiment, and what the starter now does about it.

| Setting it up by hand, we hit... | So the starter... |
|---|---|
| Experimentation needs a warehouse connection, an admin, an organisation, a project, an environment and two kinds of key before the first flag | Does all of it in [`selfhost/bootstrap.sh`](selfhost/bootstrap.sh) with Flagsmith's documented first-run steps, keeps secrets in mode-600 files and never prints them |
| Port and Docker subnet clashes with other stacks on the same machine | Picks the next free port and a free `10.2xx.0.0/24` subnet and saves both |
| Flags, variants, metrics, the experiment and the webhook made by hand, with API quirks (the `mv-options` body needs the feature id; the webhook URL needs a dotted host) | Creates them all from one [`experiment.json`](selfhost/starter/experiment.json), checks each metric against the instance's `OPTIONS` first, and creates nothing twice on a rerun |
| No verdict until there is traffic, and only one results refresh per 5 minutes | Ships 4,000 simulated visitors and a dashboard that waits out the refresh limit by itself |
| Nothing to stop the rule being chosen after the results are seen | Hashes the registration before anything exists in Flagsmith and refuses to go on if it changes |
| Ending the experiment and checking what new visitors get | `make decide` applies the registered rule through End Experiment, the [`flagsmith-decision`](https://github.com/Prashant-thakur77/fork-in-the-bill/tree/main/.github/actions/flagsmith-decision) Action does the same in CI, and the e2e run checks a new visitor gets the winner |
| Every error above, again, on the next machine | A [troubleshooting](#troubleshooting) table with each one and its fix |

## What you get

| URL | What it is |
|---|---|
| http://localhost:8080/ | The sample app: a landing page whose button text is the flag `signup_button` (`control`: "Sign up", `free_trial`: "Start my free trial"). Pressing it sends a `signup` event; leaving the page sends `seconds_on_page`. |
| http://localhost:8080/results | The results dashboard: Flagsmith's exposures and results, the registered rule's outcome, the flag's current value and every flag change Flagsmith posts to the webhook. |
| http://localhost:8000/ | The Flagsmith dashboard, with the experiment under Experiments. Log in as `admin@forkbill.local`; the password is in `selfhost/.state/credentials.env`. |

If 8000 or 8080 is taken, the quickstart picks the next free port, says so and saves it in
`selfhost/.env`.

| Command | What it does |
|---|---|
| `make quickstart` | Brings everything up and waits for the result. Safe to run again. |
| `make decide` | Ends the experiment in Flagsmith with the registered rule's outcome: the winner is rolled out on the same flag, or control is kept. |
| `make down` | Stops and deletes everything it created, volumes and `selfhost/.state/` included. |
| `make smoke` | Runs the quickstart from nothing, checks it and tears it down (about 6 minutes). |

What the one command does, in order:

1. checks Docker, Compose, `curl`, `jq`, `openssl`, memory, disk, free ports and a free subnet,
   and fetches the pinned Flagsmith CLI v2 into `selfhost/.tools/` if it is missing (sha256
   checked);
2. starts Flagsmith and Postgres with Experimentation on, and creates the admin user,
   organisation, project, environment `Demo`, its server-side key and the warehouse
   (`selfhost/bootstrap.sh`);
3. hashes `selfhost/starter/registration.md` (the hypothesis and decision rule) before anything
   exists in Flagsmith;
4. creates the flag, its variant, the metrics, the experiment (with the registration's hash in
   its hypothesis) and an environment webhook, then starts the experiment;
5. starts the sample app and 4,000 simulated visitors, prints the URLs and waits for Flagsmith's
   verdict.

## Requirements

- Docker with Compose 2.24 or later, and about 2 GB of memory for Docker
- `curl`, `jq` and `openssl`
- Internet access on the first run, to pull the images and the Flagsmith CLI

## Make it yours

- `selfhost/starter/experiment.json`: the flag, its variants, the metrics and the split.
- `selfhost/starter/registration.md`: the hypothesis and the decision rule. It is hashed before
  the experiment is created, and the hash is stored in the experiment in Flagsmith.
- `selfhost/starter/starter/app.py`: the sample app. `serve_page` reads the flag with
  `get_experiment_flag` (which records the exposure) and `track` sends events.
- `selfhost/starter/starter/traffic.py`: the simulated visitors. Remove the `starter-traffic`
  service from `selfhost/docker-compose.yml` once real traffic arrives.

In your own Python service the flag and event code is:

```python
import os

from flagsmith import Flagsmith
from flagsmith.analytics import EventProcessorConfig

flagsmith = Flagsmith(
    environment_key=os.environ["FLAGSMITH_SERVER_KEY"],  # ser.* key in selfhost/.state/credentials.env
    api_url="http://localhost:8000/api/v1/",
    enable_local_evaluation=True,  # evaluate from the environment document, no call per request
    enable_events=True,  # exposures and events go to the self-hosted API
    event_processor_config=EventProcessorConfig(events_api_url="http://localhost:8000/api/"),
)
flag = flagsmith.get_experiment_flag("signup_button", user_id)  # assigns the arm, records the exposure
button_text = flag.value
flagsmith.track_event("signup", identifier=user_id)  # the conversion, same identifier
flagsmith.close()  # at shutdown: sends events still buffered
```

After changing the experiment, start over with `make down && make quickstart`.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `port is already allocated` | Another stack has the port. The quickstart picks the next free port and saves it in `selfhost/.env`; if you set the port yourself it stops and says so. |
| `all predefined address pools have been fully subnetted` | The quickstart picks a free `10.2xx.0.0/24` and saves it as `SELFHOST_SUBNET`. |
| Results say "waiting" for a few minutes | Flagsmith accepts one results refresh per experiment every 5 minutes; the app retries. |
| `registration.md changed after the experiment was created` | You edited the registration after starting. Put it back, or start over with `make down`. That is the point of hashing it first. |
| `flag signup_button exists with value ...; refusing to change it` | A flag of that name exists with another control value. Rename the flag in `experiment.json` or start over. |
| `Flagsmith CLI v2 not found` and no internet | Install it yourself (`curl -fsSL https://get.flagsmith.com \| sh`) or put the binary in `selfhost/.tools/bin/`. |
| `Docker has N GiB of memory` | Raise Docker Desktop's memory limit to 2 GB or more. |
| Anything else | `docker compose -p <project> logs starter-app flagsmith flagsmith-task-processor` (the project name is printed on the first line). |

`make down` keeps `selfhost/.env` (ports and secrets) and `selfhost/.tools/` (the CLI).

## Where it came from

This starter was built for [Fork in the Bill](https://github.com/Prashant-thakur77/fork-in-the-bill):
pre-registered Flagsmith experiments on a coding agent's model
routing. The full walkthrough, screenshots and a verified cold-start log are in its
[docs/self-hosted-starter.md](https://github.com/Prashant-thakur77/fork-in-the-bill/blob/main/docs/self-hosted-starter.md).

## Licence

MIT. See [LICENSE](LICENSE).
