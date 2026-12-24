# LLM trials on Refazz data

These trials reuse Refazz attempts as tasks whose outcome is already known. The pilot project is
graph algorithms (`pharo-ai/graph-algorithms` v1.2.7). It has the highest node coverage of the five Refazz
projects (85%), which makes a passing test run the most trustworthy label. Its EM4 runs hold 533 forced
attempts past a warning: 187 broke the tests, 344 passed and 2 did not complete. Microdown and Artefact
have more warned attempts but 63 to 64% node coverage, so they are the natural second step.

| Trial | Question | Input | Ground truth |
| --- | --- | --- | --- |
| 1, warning judge | Can an LLM tell which behaviour-preserving warnings are real? | EM4 attempts | Project tests after forced execution |
| 2, text-edit baseline | Does a coding agent editing files break behaviour more often than the engine? | EM1 and EM2 attempts | Engine outcome from Refazz, agent outcome from the same tests |
| 3, image tools | Does the agent do better in a live image, with fixed tools or with free code evaluation? | The trial 2 tasks | The same tests, run in the agent's image |
| 3 on warned attempts | When does the agent override an engine warning, and is it right to? | EM4 attempts from the trial 1 sample | The trial 1 label, and the tests in the agent's image |

## 1. Export the attempts from Pharo

In the image you use for Refazz, load this repository, then run:

```smalltalk
RefazzLLMTaskExporter exportGraphAlgorithms.
```

It reruns the Refazz scripts for graph algorithms (about 50 minutes) and writes
`refazz-llm-graph-algorithms.jsonl` next to the image, one line per attempt. Modes EM1, EM2 and EM4 are
exported by default; see the class comment to export EM3 or a single refactoring.

The exporter reads MuTalk results defensively. If a field comes out `null` for every line (for example
`failed_behavior_preserving` or `changes`), the accessor it relies on differs in your MuTalk version; tell
me which one and I'll adjust it.

## 2. Trial 1, warning judge

```bash
python3 trial1_warning_judge.py tasks --export refazz-llm-graph-algorithms.jsonl --out t1/tasks.jsonl
python3 trial1_warning_judge.py run   --tasks t1/tasks.jsonl --backend claude --model claude-opus-5-5 --out t1/claude.jsonl
python3 trial1_warning_judge.py run   --tasks t1/tasks.jsonl --backend gemini --model <gemini model> --out t1/gemini.jsonl
python3 trial1_warning_judge.py score --tasks t1/tasks.jsonl --answers t1/claude.jsonl
```

`score` prints accuracy, precision and recall for "unsafe", and the two baselines the engine offers
today: reject every warning, or accept every warning. A passing run is a weaker label than a failing one,
because the tests cover only part of the behaviour, so recall on "unsafe" is the number to trust most.

`--limit 50` on `tasks` draws a random sample for a cheap first run. `run` resumes where it stopped.

### Two label sets

`score_relabel.py` scores answers against the label sets it is given:
- the tests label (`full+manual`): the full suite plus the manual review;
- the strict label (`strict`), which is also unsafe when the refactoring silently overrides an
  inherited public method. That is, it gives a class a method with the selector of a public method the
  class inherits, which no test notices when no test sends that selector to that class.

`strict_labels.py` derives the strict set mechanically from the engine's recorded changes and the class
hierarchy, which `inherited_overrides.st` reads in a clean image. `label` prints the tasks it relabels so
they can be checked by hand.

```bash
python3 strict_labels.py prepare --export refazz-llm-graph-algorithms.jsonl --tasks t1/sample200.jsonl \
    --out t1/overrides-in.json
OVR_IN=t1/overrides-in.json OVR_OUT=t1/overrides-facts.json pharo --headless X.image st inherited_overrides.st
python3 strict_labels.py label --export refazz-llm-graph-algorithms.jsonl --relabel t1/sample200-fullsuite.jsonl \
    --facts t1/overrides-facts.json --out t1/sample200-strict.jsonl
python3 score_relabel.py --tasks t1/sample200.jsonl --relabel t1/sample200-fullsuite.jsonl \
    --strict t1/sample200-strict.jsonl --labels full+manual strict --answers claude=t1/claude-sample200.jsonl
```

## 3. Trial 2, text-edit baseline

Set up once:

```bash
git clone https://github.com/pharo-ai/graph-algorithms.git ~/src/graph-algorithms
export PHARO_VM=/path/to/pharo          # the launcher script or VM
export PHARO_IMAGE=/path/to/Pharo.image  # a clean image of the Pharo version Refazz used
```

Then:

```bash
python3 trial2_text_edit.py sample --export refazz-llm-graph-algorithms.jsonl --out t2/tasks.jsonl --per-refactoring 4
python3 trial2_text_edit.py run    --tasks t2/tasks.jsonl --repo ~/src/graph-algorithms --ref v1.2.7 \
    --backend claude --model claude-opus-5-5 --out t2/claude.jsonl \
    --agent-arg=--allowedTools --agent-arg='Edit(/{checkout}/**)' --agent-arg='Write(/{checkout}/**)' \
    --agent-arg='Bash(git rm:*)'
python3 trial2_text_edit.py score  --tasks t2/tasks.jsonl --runs t2/claude.jsonl
```

`sample` takes, per refactoring, up to four attempts where the engine broke the tests and four where it
did not. `run` first checks that the unmodified project passes its tests, then gives each task to the agent
in a fresh git worktree, keeps the diff, and runs the tests with `run_pharo_tests.sh`. A task where the
agent makes no edit is recorded as `no_edit`.

The agent needs permission to edit files without asking. Pass the flags your CLI version uses through
`--agent-arg`, as above for Claude Code. `{checkout}` stands for the absolute path of the task's
worktree, so `Edit(/{checkout}/**)` and `Write(/{checkout}/**)` let the agent edit and create any file in
it, and `Bash(git rm:*)` lets it delete files; Claude Code refuses a `cd` out of the worktree and
`git -C`, and every other shell command is denied. Relative rules such as `Edit(./**)` are not enough:
the agent may `cd` into a subfolder, and the rule then covers only that folder. In print mode
`--permission-mode acceptEdits` alone was not enough either, and every edit was denied. For Gemini CLI the flag is usually `--agent-arg=--yolo`, which also allows
shell commands. Antigravity (`agy`) in print mode cannot approve shell commands, and the agent stops at
the first one it tries, so use `--dangerously-skip-permissions` or an allow list in `--settings`. Check
the flags with `claude --help`, `gemini --help` or `agy --help` first. The recorded diff is taken after
`git add --all`, so it includes the files the agent created and deleted.

## 4. Trial 3, agent in the image

The trial 2 tasks again, but the agent works in a live Pharo image through MCP tools instead of editing
files. There are two conditions:

- `fixed` (B): browse classes and methods, find senders and implementors, run the tests, and
  `apply_refactoring` by name and arguments. The engine's applicability errors and behaviour-preserving
  warnings come back. `force: true` applies the refactoring despite the warnings. There is no free
  evaluation and no undo.
- `fixed-undo` (B+undo): the same, plus `undo_last_refactoring`, which reverts the last applied refactoring
  through the engine's change manager.
- `code` (C): `eval` runs any Smalltalk code in the image, and `run_tests` runs the tests. The agent may
  script the engine or change the code directly.

Each task gets a fresh copy of `PHARO_IMAGE` with `trial3_pharo_server.st`, a small tool server on
127.0.0.1. The image runs headless under bubblewrap, so only the task's own folder is writable. The agent is
Claude Code with only these tools, through `trial3_mcp_proxy.py`. Afterwards the tests run in that image,
and the sources of the project's classes are diffed against those at the start. Every tool call is logged,
along with whether the agent overrode a warning:
- in `fixed`, a forced `apply_refactoring`;
- in `code`, a refactoring warning that the agent's own code handled. The server records every
  `RBRefactoringWarning` that is signalled.

```bash
export PHARO_VM=~/Pharo/vms/150-x64/pharo PHARO_IMAGE=t2/pharo15-ga127.image
python3 trial3_image_tools.py run --tasks t2/tasks.jsonl --condition fixed --model claude-opus-5-5 \
    --out t3/fixed.jsonl --logs t3/logs
python3 trial3_image_tools.py run --tasks t2/tasks.jsonl --condition code --model claude-opus-5-5 \
    --out t3/code.jsonl --logs t3/logs
python3 trial3_image_tools.py score --tasks t2/tasks.jsonl --relabel t2/engine-fullsuite.jsonl \
    --runs text=t2/claude.jsonl fixed=t3/fixed.jsonl fixed-undo=t3/fixed-undo.jsonl code=t3/code.jsonl
```

The trial 2 tasks are EM1 and EM2 attempts, which passed the engine's behaviour-preserving checks, so no
warning comes up there. To study overrides, run trial 3 on EM4 attempts (next section).

Existing Pharo MCP servers were not used:
- Evref-BL/MCP, the closest fit, has evaluation and AST rewrites but no tool that applies an engine
  refactoring and returns its warnings.
- mumez's PharoSmalltalkInteropServer has no refactoring tools.
- Both would have to be loaded from GitHub into each image.

## 5. Trial 3 on warned attempts

The same conditions on EM4 attempts, where the engine raised a behaviour-preserving warning. The tasks come
from the trial 1 sample, so each has the trial 1 label (full suite plus manual review) and the trial 1
verdicts. `trial3_warned.py sample` picks them stratified by refactoring and label, and leaves out
attempts whose engine change leaves every method as it was. Each task carries the engine's recorded
changes, so `run` also records whether the agent's final change is the engine's, with argument names and
whitespace ignored.

```bash
python3 trial3_warned.py sample --export refazz-llm-graph-algorithms.jsonl --judge-tasks t1/sample200.jsonl \
    --relabel t1/sample200-fullsuite.jsonl --out t3w/tasks.jsonl --count 48
python3 trial3_image_tools.py run --tasks t3w/tasks.jsonl --condition fixed-undo --model claude-opus-5-5 \
    --out t3w/fixed-undo.jsonl --logs t3w/logs
python3 trial3_warned.py score --tasks t3w/tasks.jsonl --runs fixed-undo=t3w/fixed-undo.jsonl code=t3w/code.jsonl \
    --judges claude=t1/claude-sample200.jsonl agy=t1/agy-sample200.jsonl H-noop=t1/heuristics-sample200-H-noop.jsonl
```

`score` sorts each task by what the agent did:
- `engine_change`: it applied the engine's change, so it overrode the warning;
- `other_change`: it made a different change;
- `declined`: it left the image unchanged.

It then sets this against the label:
- a bad override is the engine's change on an unsafe task;
- a miss is a decline on a safe task;
- a safe alternative is a different change that keeps the tests green on an unsafe task.

It also counts the warnings the engine raised in the agent's run, the overrides, and the overrides the
agent undid. Declines and engine changes are compared with the trial 1 verdicts as if the agent were a
judge.

`--labels strict --strict t1/sample200-strict.jsonl` scores against the strict label set instead. A change
the agent made another way can also silently override an inherited method. To judge such changes by the
same rule, run `strict_labels.py prepare --runs ...`, then `inherited_overrides.st`, then
`strict_labels.py agent`, and pass its output with `--agent-overrides`.

## 6. A second project: Artefact

Artefact (`pharo-contributions/Artefact` at commit 0865285, the version the Refazz scripts load) runs through
the same scripts. On Pharo 15 two of its 47 tests fail before any change, both outside the code the
refactorings touch: `PDFDemosTest>>testAllDemos` reads an undeclared variable in `JPEGReadWriter>>width`, and
`PDFGeneratorTest>>testGeneratePDFFormat` sends `closeTo:` to a `UnitValue`. MuTalk leaves red tests out of its
analysis already. The trial scripts leave them out when `EXCLUDE_TESTS` names them:

```bash
export EXCLUDE_TESTS='PDFDemosTest>>testAllDemos PDFGeneratorTest>>testGeneratePDFFormat'
export TEST_PACKAGES=Artefact-Core-Tests BASELINE=Artefact PROJECT_PREFIX=Artefact-Core
```

Notes for the export (`RefazzLLMTaskExporter exportArtefact`):
- It needs the Pharo 15 fixes of the compatibility branch, in particular `RefactoringMutationOperator>>nodesOf:`.
  On Pharo 15 `allChildren` no longer includes the method node, so without it Rename Method and Add Argument
  produce no mutants at all.
- Every run reloads Artefact and its dependencies from GitHub. Iceberg clones `github://` URLs over SSH; set
  `Iceberg remoteTypeSelector: #httpsUrl` (and point existing clones in `pharo-local` at HTTPS) when SSH is
  not available unattended.

Trial 1 labels come from `trial1_relabel.py`, which replays each task's recorded changes in an image with
Artefact loaded and runs the whole suite; there is no manual review, so `full+manual` equals `full_suite`:

```bash
PHARO_IMAGE=art/a.image python3 trial1_relabel.py --tasks t1a/sample200.jsonl \
    --export refazz-llm-artefact.jsonl --out t1a/sample200-fullsuite.jsonl --jobs 3
```

Trial 3 with Gemini uses `--backend agy`. Antigravity has no per-session MCP flag, so each task's agent folder
becomes a workspace with a plugin under `.agents/plugins/pharo` that declares the pharo MCP server, and a
`PreToolUse` hook, `trial3_agy_gate.py`, that denies every tool except that server's (and reading its tool
schemas and long results). The global Antigravity configuration is not touched.

```bash
python3 trial3_image_tools.py run --tasks t2a/tasks.jsonl --condition code --backend agy \
    --model gemini-4-neon-high --out t3g/code.jsonl --logs t3g/logs
```

## 7. A third project: Soup

Soup (`pharo-contributions/Soup` at commit 15b2d11, the version the Refazz scripts load) is stored in FileTree
format. `run_pharo_tests.sh` loads a checkout with `filetree://` when its source folder holds a `.filetree`
file, and `trial2_text_edit.py` then describes that layout to the agent. All 81 tests pass on Pharo 15, so
`EXCLUDE_TESTS` stays empty:

```bash
export TEST_PACKAGES=Soup-Tests-Core BASELINE=Soup PROJECT_PREFIX=Soup-
```

Notes for the export (`RefazzLLMTaskExporter exportSoup`):
- `runAddArgument` needs the compatibility branch's version, which adds `TStyledElement` to the class
  environment only when it exists.
- `SoupParserParameters class>>forHtml` caches its result in a class variable. In the export's single image a
  mutant can leave that cache behind for the next one, so some recorded `tests_failed` outcomes are wrong:
  replayed in a fresh image, 18 of 24 sampled EM1 Rename Method failures pass. The trial labels come from
  replays in a fresh image (`trial1_relabel.py`, `trial2_text_edit.py relabel`) and are not affected.

The agent runners stop when the CLI answers with its usage-limit message, instead of recording it as a
declined task; rerunning the same command resumes after the tasks already done.

## 8. What the runs leave underexercised

Three scripts measure, in a copy of a project's export image, which parts of the engine the Refazz inputs reach.
None of them runs tests or an LLM. Each reads its settings from environment variables and writes one file:

| Script | Writes | Settings |
| --- | --- | --- |
| `precondition_census.st` | one JSON line per generated input: prepare result, and pass/fail/error for each leaf of the applicability and breaking-change conditions | `CENSUS_SCRIPTS` (scripts class), `CENSUS_RUNS`, `CENSUS_CAP` (inputs per operator and run, default 3000), `CENSUS_OUT`, `CENSUS_PATCH_DIR` |
| `engine_coverage.st` | covered engine methods and the unreached branches of covered methods, per run method | `COV_SCRIPTS`, `COV_RUNS`, `COV_PER_OPERATOR` (default 60), `COV_OUT`, `COV_PATCH_DIR` |
| `feature_census.st` | one row per method with its language features (class side, pragma, cascade, non-local return, `thisContext`, reflective sends, class variables, extensions, overrides, implementors) plus package totals | `FEAT_PACKAGES`, `FEAT_TEST_PACKAGES`, `FEAT_OUT` |

`*_PATCH_DIR` is the folder of Pharo 15 method patches the export used (`nodesOf`, `mutationsFor:with:`,
`runAddArgument`). For example, for the graph project:

```bash
CENSUS_SCRIPTS=RefactoringMutationTestingScriptsGraphAlgorithms CENSUS_CAP=20000 CENSUS_OUT=$PWD/census.jsonl CENSUS_PATCH_DIR=$PATCHES pharo --headless c.image st precondition_census.st
```

`underexercised.py` joins the three outputs with the exports and prints markdown tables: the condition hit
matrix, strategy yield, feature coverage and unreached engine branches.

```bash
python3 underexercised.py --project graph=work/graph --export graph=refazz-llm-graph-algorithms.jsonl --project art=work/art --export art=refazz-llm-artefact.jsonl
```

## 9. Packages in the image: XML-Parser and Microdown

XML-Parser (167 classes) and Microdown (63) ship in the Pharo 15 image, so they need no loading. They are too
large to mutate whole on an 8-core, 14 GB machine: an Inline Method or Composite Extract export over 30
XML-Parser classes already went past 4 GB. `sampled_project.st` defines a scripts class that mutates a
sample of a package's classes, classes with class variables or shared pools first. The refactoring
environment still covers the whole package, so a rename updates senders outside the sample.
`precondition_census.st` and `engine_coverage.st` use the sample when the scripts class has one.

| Script | Does | Environment |
| --- | --- | --- |
| `sampled_project.st` | creates the scripts class, with `sampledClasses` and an empty `reload` | `SAMPLE_SCRIPTS`, `SAMPLE_PACKAGES`, `SAMPLE_TEST_PACKAGES`, `SAMPLE_MAX_CLASSES` (default 30) |
| `replay_failures.py` | replays up to `--cap` attempts per strategy and mode whose tests failed, each in a fresh image copy | `TEST_PACKAGES` |
| `replay_summary.py` | per-strategy table: attempts per mode, failures in the export, failures that remain in a fresh image | |

Run `sampled_project.st` in the same image before the census, the coverage script or the export:

```bash
export SAMPLE_SCRIPTS=XMLParserSampledScripts SAMPLE_PACKAGES=XML-Parser SAMPLE_TEST_PACKAGES=XML-Parser-Tests
CENSUS_SCRIPTS=$SAMPLE_SCRIPTS CENSUS_CAP=20000 CENSUS_OUT=$PWD/census.jsonl CENSUS_PATCH_DIR=$PATCHES pharo --headless c.image st sampled_project.st precondition_census.st
TEST_PACKAGES=XML-Parser-Tests python3 replay_failures.py --image c.image --out replay.jsonl --vm ./capped-pharo.sh 'xml/run*/*.jsonl'
python3 replay_summary.py --replay replay.jsonl 'xml/run*/*.jsonl'
```

The export is `RefazzLLMTaskExporter exportWith: XMLParserSampledScripts project: 'xml' runs: #(#runRenameMethod) modes: #('EM1' 'EM2' 'EM3' 'EM4')`,
one run method per image to stay within memory. Export each run method in its own copy of the image, since
attempts leave state behind: on XML-Parser, 196 valid Rename Method attempts failed in the exporting image
and 1 of 12 replayed failed in a fresh one.

`analysis/repro/` reproduces the engine defects the replays found, each on a few classes of its own:
`pharo --headless image st repro.st` (and repro2 to repro6) prints the changes the engine made and the
result before and after.

## Backends

| Backend | Uses | Good for |
| --- | --- | --- |
| `claude` | Claude Code CLI, headless (`claude -p`) | Trials 1 and 2 with a Claude subscription |
| `gemini` | Gemini CLI, headless (`gemini -p`) | Trials 1 and 2 with a Google account |
| `agy` | Google Antigravity CLI, print mode (`agy -p`) | Trials 1 to 3 with an Antigravity account; see `agy models` |
| `anthropic` | Anthropic API, `ANTHROPIC_API_KEY` | Trial 1 numbers for a paper, pinned model |
| `google` | Gemini API, `GEMINI_API_KEY` (AI Studio free tier) | Trial 1 numbers for a paper, pinned model |

Every answer is stored with the backend, the model name passed and the raw reply, so a run can be
reported and repeated.
