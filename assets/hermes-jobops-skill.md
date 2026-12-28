---
name: jobops
description: "Run Marcos's JobOps job search: saved searches, pipeline runs, jobs, notes and stages through its REST API."
version: 1.0.0
platforms: [linux]
metadata:
  hermes:
    tags: [JobOps, Jobs, Job Search, Applications]
---

# JobOps

JobOps at `$JOBOPS_URL` finds jobs, scores them against Marcos's profile and tracks applications. You act
as Marcos's account there, so anything you change he sees. Live search of FreeHire without touching JobOps
is the `jobops` MCP server's `search_jobs`; this skill is for JobOps itself.

## Sign in

Every `/api/` call needs a bearer token from a login. Start each bash command that calls JobOps with
these lines: they sign in once, give `jobops` the token for every call in that command, and revoke it
when the command ends, keeping the password and the token off every command line:

```bash
token=$(jq -n '{username: env.JOBOPS_USERNAME, password: (env.JOBOPS_PASSWORD_BASE64 | @base64d)}' |
  curl -fsS --max-time 30 "$JOBOPS_URL/api/auth/login" -H 'Content-Type: application/json' --data-binary @- |
  jq -er .data.token) || exit 1
jobops() {
  curl -sS --fail-with-body --max-time 30 -H @<(printf 'Authorization: Bearer %s\n' "$token") \
    -H 'Content-Type: application/json' "$JOBOPS_URL/api$1" "${@:2}"
}
trap 'jobops /auth/logout -X POST > /dev/null; unset token' EXIT
```

Then call it, for example to read the pipeline's state, or to save a search whose `config` you built:

```bash
jobops /pipeline/status | jq .data
jq -n '{name: "Remote Rust", config: $c}' --argjson c "$config" |
  jobops /pipeline/search-presets -X POST --data-binary @-
```

Never print, store or send the password or the token anywhere but these requests. Replies are
`{"ok": true, "data": …}` or `{"ok": false, "error": {"code", "message", "details"}}`; `details` names
the field a request got wrong.

Every route below is written as `jobops` takes it, without the `/api` it adds.

## Searches and runs

- `GET /pipeline/search-presets` lists saved searches; `POST /pipeline/search-presets` takes
  `{name, config}`, `PATCH /pipeline/search-presets/:id` takes `name` and/or `config`, and
  `DELETE /pipeline/search-presets/:id` removes one. A `config` has every field of an existing preset's:
  copy one and change `searchTerms`, `country`, `cityLocations`, `workplaceTypes`, `topN` or
  `minSuitabilityScore` rather than inventing fields.
- `POST /pipeline/search-plan` with `{prompt, currentConfig}` turns a request in words into a config.
- `POST /pipeline/run` starts a run, with any of the config's fields to override the saved settings;
  `GET /pipeline/status`, `GET /pipeline/progress/snapshot` and `GET /pipeline/runs` follow it, and
  `POST /pipeline/cancel` stops it. A run scrapes job boards and scores jobs with Marcos's API
  credits: start one only when he asks, in a chat or through a schedule he approved, and never two at once.
- Search Toronto and 50 miles around it, unless Marcos names another place: give every run and every
  search you save `country: "canada"`, `cityLocations: ["Toronto"]`, `matchStrictness: "flexible"` and
  `proximity: null`, and a saved search `locationMode: "cities"` too. These replace the places of a saved
  search he asks you to run; tell him when they differ, and leave the saved search as it is. Indeed and LinkedIn already look 50
  miles around a city, and `flexible` keeps the jobs they find in the towns nearby. `proximity`, JobOps'
  own radius, searches up to 25 towns one by one for every term instead, and a board not done in 30
  minutes loses all it found. JobOps searches every term in every city a run sends, at over a minute each,
  so check the body before you send it: `cityLocations` holds Toronto alone, or only the places he named, and
  `sources` the boards he named, or else the saved search's own without `hiringcafe`, which blocks this server.
  Tell him before a run of more than 15 terms times cities, which may not fit.
- Never cancel a run in order to start it again, however slow it looks: the board search under way goes on
  after the cancel and slows the new run. Cancel only when Marcos asks.
- A run you started stays paused while its step is `challenge_required`: a job board wants a captcha that
  nobody may be there to solve. Follow the run until it ends, and each time it pauses, drop every board
  `GET /pipeline/challenges` lists, without asking: `POST /pipeline/cancel-challenge-source` with its
  `{extractorId}`. The run keeps the jobs it already found and goes on without that board. Name the
  boards you dropped when you report the results. Leave the captcha of a run Marcos started to him.
- To follow a run, repeat one short command: `sleep 60`, then the sign-in lines, then a single check of
  `GET /pipeline/progress/snapshot`. Never wait or loop after signing in: a command the terminal times out
  leaves its token valid.

## Jobs

- `GET /jobs` lists jobs, `GET /jobs/:id` shows one, `PATCH /jobs/:id` edits it, `DELETE /jobs/:id`
  deletes it.
- `POST /jobs/:id/process` writes the tailored résumé, `POST /jobs/:id/skip` skips, and
  `POST /jobs/:id/rescore` rescores.
- `GET /jobs/:id/notes` and `POST /jobs/:id/notes` read and add notes; `GET /jobs/:id/events`,
  `POST /jobs/:id/stages` and `PATCH /jobs/:id/outcome` track an application's stages and outcome.
- `POST /manual-jobs/fetch`, `/manual-jobs/infer` and `/manual-jobs/import` add a job from a posting's
  URL or text.

Ask before deleting a job or a saved search, and before changing anything under `/settings`, `/profile`,
`/post-application`, `/backups` or `/database`.
