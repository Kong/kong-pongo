# Test LLM Model Map

Centralized mapping from abstract keys to real model names for AI plugin tests.

The source of truth is **`llm-models/models.yaml` in
[Kong/gateway-action-storage](https://github.com/Kong/gateway-action-storage)**:
`common` models for every branch, plus one entry per branch line under `lines`
(see [Lines](#lines) below). Before tests run, it is resolved for the commit under
test and written to `scripts/test-fixtures/tests_llm_models_json.json`
(.gitignored).

Only the TypeScript e2e suite consumes the map:

| Language | File | API |
|----------|------|-----|
| TypeScript | `spec-ee/kong-api-tests/support/config/test-models.ts` | `getModel(key)` |

The loader gracefully degrades: when the map file is unavailable, `getModel()`
returns the abstract key itself so tests can still load (individual tests
requiring real model names will fail).

## How It Works

`scripts/fetch-tests-llm-models.sh` runs
`spec-ee/kong-api-tests/test/shared/resolve-tests-llm-models.ts`, which:

1. Reads `models.yaml`: in CI from a git checkout of the storage repo, locally
   from a downloaded copy (see below).
2. Picks one line for the run (see [Which line a run uses](#which-line-a-run-uses)).
3. Writes `common`, with the line's models on top, then the entry under
   `branches` named after the branch under test, if any.
4. Writes a stamp next to the map (`tests_llm_models_json.stamp.json`) saying
   what the map was resolved for: commit, branch, line, and a hash of
   `models.yaml` and of the map.
5. Logs the pick, for example
   `[tests-llm-models] line=release/3.16.0.2 via=history a=3 b=9; runner-up next/3.16.x.x a=66 b=204 branch-entry=none entries=166`,
   and in CI adds it to the job summary.

A run that cannot pick a line fails. It never falls back to `common` alone,
because a fallback looks like a product bug when the models are too new for the
code under test.

### In CI

Every TypeScript e2e workflow that calls `getModel()` runs the same step:
`gateway-api-tests.yml`, `gateway-api-docker-test-matrix.yml`,
`gateway-api-postgres-test-matrix.yml`, `gateway-api-package-test-matrix.yml`,
`gateway-cluster-api-tests.yml` and `gateway-konnect-api-tests.yml`.
(`gateway-cluster-api-tests-aws.yml` does not: its one AI spec uses a fixed
model name.)

```yaml
- name: Download test LLM model map
  uses: ./.github/actions/fetch-tests-llm-models
```

The step makes **no GitHub API call and no HTTPS download**, so no API or
anonymous rate limit can fail it, however many workflows run at once:

- `models.yaml` comes from an `actions/checkout` of
  Kong/gateway-action-storage (only `llm-models/`, depth 1), the same kind of
  git checkout every job already makes for `skipped.yaml`.
- A pull request into a line, and a push or dispatch on a line branch, are
  settled by the branch name alone. Only other runs (a dispatch on a fix
  branch, a stacked PR, a tag) need the git history, which a CI checkout
  (depth 1) does not have. The script then creates a scratch repository in the
  runner's temp directory, fetches into it over git the commits (no files) of
  every line and of the tested commit, counts, and deletes it: about 20 MB
  and a few seconds for kong-ee. The job's own checkout is never modified.
- The job token (`github.token`, not a PAT) authenticates that git fetch,
  because kong-ee is internal. It is passed to git through the environment,
  never on a command line, and never used for an API call.

Every run reads `models.yaml` from the storage repo's `main`. The action takes
one optional input, `line`, to skip the lookup; a job can also set the line with
the env variable `TESTS_LLM_MODELS_LINE`.

### Locally

No token and no `gh` for `models.yaml`. The first `getModel()` call writes the
map:

- `models.yaml` is downloaded (the storage repo is public) and kept in
  `scripts/test-fixtures/llm-models.yaml` for an hour
  (`TESTS_LLM_MODELS_MAX_AGE`, in minutes). Offline, the last copy is used.
- The line is found with your clone's git history, read-only. If a line branch,
  a trunk, or the `next` line a listed release was cut from was never fetched,
  the commits are fetched from your `origin` into a scratch repository instead,
  as in CI. For that the commit must be pushed, `origin`
  must be `Kong/kong-ee` (not a fork), and git must reach it without a prompt
  (a credential helper or SSH). Or skip the lookup with
  `TESTS_LLM_MODELS_LINE=<line>`.

**The map follows your checkout.** On every test run, the loader compares the
stamp with your checkout (a 10 ms check). If the commit, the branch,
`TESTS_LLM_MODELS_LINE`, a local `models.yaml`, or the age of the downloaded
copy no longer match, it writes the map again (about a second, a few more when
it has to fetch the line history). If that fails, for example offline with no
copy, it keeps the previous map and says so.

**Your own models win.** To try other models locally, put only the keys you want
to change in `scripts/test-fixtures/tests_llm_models_json.local.json`:

```json
{ "gemini-vertex.chat.small": "gemini-3.9-flash-preview" }
```

They are applied on top of the map every time `getModel()` loads it, so a refresh
never undoes them, and the log says so (`local overrides from ...: 1 key(s)`).
Delete the file when you are done. It is never read in CI.

A map you edited by hand is never replaced either: the loader sees that it no
longer matches the stamp, warns, and keeps it. Delete it to get the line's map
back. A map with no stamp (written by an older version) is refreshed, after a
copy is saved to `tests_llm_models_json.json.bak`.

```bash
bash scripts/fetch-tests-llm-models.sh               # write the map now
cat scripts/test-fixtures/tests_llm_models_json.json
```

| Variable | Purpose |
|----------|---------|
| `TESTS_LLM_MODELS_LINE` | Line to use, skipping the lookup |
| `TESTS_LLM_MODELS_FILE` | Read `models.yaml` from a local path, e.g. a storage repo checkout with unmerged changes. Every edit to it takes effect on the next run |
| `TESTS_LLM_MODELS_MAX_AGE` | Minutes a downloaded `models.yaml` is reused, default 60 |
| `TESTS_LLM_MODELS_REFRESH` | `false` freezes the current map, e.g. to compare two runs |
| `TESTS_LLM_MODELS_SHA` | Commit to measure, default `HEAD` |
| `TESTS_LLM_MODELS_HEAD_REF` | Branch under test, default the current git branch |
| `TESTS_LLM_MODELS_GIT_TIMEOUT_MS` | Limit for each git command that talks to the remote, in milliseconds, default 60000 |

## How to Update Model Names

Open a PR in Kong/gateway-action-storage that edits `llm-models/models.yaml`.
Its CI validates the file; its README has the rules. Merged changes apply to
every following run, on every branch, with nothing to backport.

To try a change before it merges, point a local run at your storage checkout:

```bash
TESTS_LLM_MODELS_FILE=../gateway-action-storage/llm-models/models.yaml \
  bash scripts/fetch-tests-llm-models.sh
```

> **Important**: If you rename or remove a key, you must also update all test
> files that reference that key. Grep for the old key across the TypeScript
> e2e suite under `spec-ee/kong-api-tests/`, on every maintained branch.

## Key Naming Convention

Keys follow a **model matrix** design: every key locates a cell in the
`provider × capability × size` matrix, with optional qualifiers for
version pinning and deployment variants.

### Format

```
{provider}.{capability}.{size}[:{qualifier}[:{qualifier}...]]
```

All three segments (`provider`, `capability`, `size`) are **required**.
Qualifiers are optional, colon-separated, and may be chained.

### Providers (fixed list)

| Category | Providers |
|----------|-----------|
| Direct API | `openai`, `anthropic`, `gemini`, `mistral`, `cohere`, `deepseek`, `xai`, `dashscope` |
| Platform | `azure`, `azure-anthropic`, `bedrock-anthropic`, `bedrock-amazon`, `bedrock-cohere`, `gemini-vertex` |
| Self-hosted | `huggingface`, `ollama`, `cerebras`, `databricks` |
| Test-only | `test` |

Sub-providers use `-` as separator: `bedrock-anthropic`, not `bedrock.anthropic`.

### Capabilities (fixed list)

Each capability maps to one route type family.

| Capability | Route Type | Description |
|------------|------------|-------------|
| `chat` | `llm/v1/chat`, `llm/v1/completions` | Text generation / conversation |
| `reason` | `llm/v1/chat` | Reasoning models (OpenAI o-series) |
| `embeddings` | `llm/v1/embeddings` | Vector embeddings |
| `image-gen` | `image/v1/images/generations` | Image generation |
| `vision` | `llm/v1/chat` (multimodal) | Image understanding / multimodal input |
| `stt` | `audio/v1/audio/transcriptions` | Speech-to-text |
| `tts` | `audio/v1/audio/speech` | Text-to-speech |
| `audio` | `audio/v1/audio/*` | General audio (preview) |
| `realtime` | `realtime/v1/realtime` | Real-time streaming |
| `rerank` | native rerank | Reranking |
| `video` | video generation | Video generation |
| `mock` | — | Test-only / placeholder models |

### Sizes (fixed list)

| Size | Meaning |
|------|---------|
| `nano` | Smallest / cheapest |
| `small` | Budget-friendly |
| `medium` | Balanced / standard |
| `large` | High-capability |
| `extra-large` | Most powerful (reserved) |

When a provider offers only **one model** for a given capability, use `medium`.

Size reflects relative positioning **within the provider's current lineup**,
not absolute model capability across providers.

### Qualifiers

Qualifiers handle special variants that the `provider.capability.size` triple
alone cannot distinguish — version pins, legacy generations, deployment formats,
model families, etc. They follow a `:` separator after the size segment and may
be chained.

```
openai.chat.small:dated          → gpt-5-mini-2025-08-07   (version-pinned)
anthropic.chat.small:legacy      → claude-haiku-4-5         (previous generation)
bedrock-anthropic.chat.medium:bare → anthropic.claude-sonnet-4-6      (deployment format)
openai.chat.small:4o:dated       → gpt-4o-mini-2024-07-18  (combined qualifiers)
```

Qualifiers are free-form — add new ones as needed. The full list lives in the
model map JSON itself; grep the keys for all currently used qualifiers.

### Model Matrix (current coverage)

| Provider | chat | reason | embeddings | image-gen | vision | stt | tts | audio | realtime | rerank | video |
|----------|------|--------|------------|-----------|--------|-----|-----|-------|----------|--------|-------|
| openai | n s m l | s m l | s l | s l | ✓ | s m | ✓ | ✓ | ✓ | s m | |
| anthropic | s m l | | | | | | | | | | |
| gemini | s m l | | m | | s l | s | | ✓ | | ✓ | |
| mistral | s m l | | m | | ✓ | | | | | | |
| cohere | n m l | | m | | | | | | | ✓ | |
| bedrock-anthropic | s m | | | | | | | | | | |
| bedrock-amazon | s m | | m | ✓ | | | | | | | ✓ |
| bedrock-cohere | m l | | | | | | | | | ✓ | |
| azure | m | | | | | | | | | ✓ | |
| azure-anthropic | m | | | | | | | | | | |
| gemini-vertex | m | | | | | | | | | | |
| huggingface | n s l | | m | | | | | | | | |
| ollama | s m | | | | | | | | | | |
| cerebras | s l | | | | | | | | | | |
| databricks | m | | | | | | | | | | |
| deepseek | m | | | | | | | | | | |
| xai | m | | | | ✓ | | | | | | |
| dashscope | m l | | s m | | | | | | | | |

Sizes: **n**=nano **s**=small **m**=medium **l**=large. A bare ✓ means the capability exists but only at one size (check the JSON for details).

### Examples

```
openai.chat.small                → gpt-5-mini           (current gen, budget)
openai.chat.medium               → gpt-5                (current gen, standard)
openai.chat.large                → gpt-5-pro            (current gen, top)
openai.chat.small:4o             → gpt-4o-mini          (previous gen)
openai.chat.small:4o:dated       → gpt-4o-mini-2024-07-18 (pinned version)
openai.reason.small              → o4-mini              (reasoning, budget)
openai.reason.medium             → o3                   (reasoning, standard)
openai.embeddings.small          → text-embedding-3-small
openai.image-gen.large           → gpt-image-1
anthropic.chat.small             → claude-haiku-4-5      (haiku = small)
anthropic.chat.medium            → claude-sonnet-4-6     (sonnet = medium)
anthropic.chat.large             → claude-opus-4-5       (opus = large)
gemini.chat.small                → gemini-2.5-flash      (flash = small)
gemini.chat.medium               → gemini-2.5-pro        (pro = medium)
gemini.vision.small              → gemini-3.1-flash-image (vision model)
bedrock-anthropic.chat.medium    → us.anthropic.claude-sonnet-5-5
bedrock-anthropic.chat.medium:bare → anthropic.claude-sonnet-4-5-...
mistral.chat.medium              → mistral-medium-latest
cohere.chat.medium               → command-r-08-2024
deepseek.chat.medium             → deepseek-chat         (single model = medium)
test.mock.medium                 → try-to-override-the-model
```

## Lines

A line is a maintained branch, and a run always uses exactly one. Which branches
are lines:

| Branch | Is a line | Models |
|---|---|---|
| `master`, `aigw-master`, `next/X.Y.x.x` (from 3.10), `aigw-next/X.Y.x` (from 2.2) | always, automatically ("version lines") | `common`, unless listed under `lines` |
| `release/*`, `aigw-release/*` | only when listed under `lines` | the listed models |
| anything else (fix, feature, backport branches) | never | the line found by the rules below |

So `lines` in `models.yaml` holds **only the exceptions**: the lines whose models
differ from `common`, with only the keys that differ and that the line's tests
call. A new version line needs nothing: the day `next/3.17.x.x` is created, it
is a line with the `common` models. Pins that several lines share, such as the
Gemini 2.5 models for lines without the Gemini 3 fix, live under `sets`, and each
line merges them with a YAML merge key (`<<: *name`); the resolver sees only the
merged result. The storage repo's validator rejects a name under `lines` that is
not a maintained branch (a feature branch goes under `branches`, see below).

### Which line a run uses

The first that applies:

1. **`TESTS_LLM_MODELS_LINE`**, set by hand.
2. **The PR target branch**, when it is a line. It is read from the PR event
   payload (`github.event.pull_request.base.ref`), not from the run-level ref,
   because the run-level ref names the wrong branch on some stacked PRs
   (AG-1647).
3. **The branch under test**, when it is a line: a push, a schedule or a
   dispatch on the line itself.
4. **The line closest to the commit in git history**: the fewest commits the
   commit has that the line lacks, then the fewest the line has that the commit
   lacks. This covers a dispatch on a fix branch, a stacked PR, or a tag.

Rule 4 is what makes branch names irrelevant. A fix branch cut from
`release/3.16.0.2` (`release-3.16.0.2-tests-fix`) is 3 commits ahead of that
line and 66 ahead of `next/3.16.x.x`, so it gets the release's models with no
setup. Checked against 376 real pull requests and fix branches, rule 4 picked
the right line every time.

Rule 4, in detail:

- **A release with no entry** is not a candidate, so its branches land on the
  line closest to them: its `next` line, or a newer release of the same
  version that is listed (an older release lacks the same fixes). Before you
  change a `next/*` entry, add an entry for each release of that line that must
  keep its current models. `npm run audit` in the storage repo lists the live
  releases with no entry.
- **A branch that left a trunk before a line was cut from it** is trunk code.
  Example: a branch cut from `aigw-master` on 16 October is just as far from
  `aigw-master` as from `aigw-next/2.3.x`, cut on 29 October. When `master` or
  `aigw-master` is among the closest, it wins, which is also what a PR from that
  branch into the trunk uses.
- **Two non-trunk lines equally close**: the first by name wins, with a
  warning. Set `TESTS_LLM_MODELS_LINE` to choose.
- **A listed line whose branch was deleted** is skipped with a warning. Remove
  it from `models.yaml`.
- **A dispatch that tests another branch's image** still resolves the commit
  the dispatch runs on, not the image's branch.

### Stage model ids on a feature branch

A feature branch can test new model ids before they reach `common`: add an
entry named after the branch under `branches` in `models.yaml`. It applies on
top of the line, only to runs of that branch. Before the PR merges, move the
keys to `common` or to the target line, then delete the entry. For a quick local
try, `tests_llm_models_json.local.json` is enough.

## Rollout order

kong-ee reads `llm-models/models.yaml` from the storage repo's `main`. The
storage change has to merge **first**: until the file is on `main`, every AI e2e
job fails at this step.

## Scripts

| Script | Purpose |
|--------|---------|
| `scripts/fetch-tests-llm-models.sh` | Entry point used by CI and by `getModel()`. Runs the resolver below. |
| `spec-ee/kong-api-tests/test/shared/resolve-tests-llm-models.ts` | Reads `models.yaml`, picks the line, writes the map and its stamp. `npm run test:model-map` runs its regression suite. |
| `spec-ee/kong-api-tests/support/config/test-models.ts` | `getModel()`: reads the map, refreshes a stale local map, applies `.local.json`. |
| `.github/actions/fetch-tests-llm-models/action.yml` | Composite action used by CI workflows: checks out the storage repo and runs the fetch script with the PR branches, the commit and the job token. |
| `.github/workflows/ai-model-check.yml` | Checks every model id in `models.yaml` (common and every line, listed by `scripts/model-check/list-model-ids.ts`) against provider deprecation data. |
