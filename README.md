# Equivalence Modulo Refactoring Testing for Pharo's Refactoring Engine

This project contains mutation operators and scripts for utilising mutation-testing refactoring behavior in Pharo using MuTalk.

## Requirements

- Pharo 13 (the experiments used the Pharo 13.1 64-bit image, sources `dbc010a`)
- The refactoring engine patches on branch `refazzing-latest-pharo13` of [balsa-sarenac/pharo](https://github.com/balsa-sarenac/pharo/tree/refazzing-latest-pharo13), commit `e862ce2f`. Most of them fix engine bugs that blocked the experiments. Load the changed packages into the image with Iceberg before loading this project.
- Metacello

The baseline pins MuTalk to commit `c4ad8eb4` of [balsa-sarenac/mutalk](https://github.com/balsa-sarenac/mutalk). The scripts pin each target project to the version used in the experiments.

## Load (file-based)

1. Obtain the project sources (e.g., unzip the artifact or copy the folder).
2. In Pharo, load from the local `src/` directory:

```smalltalk
Metacello new
  baseline: 'RefactoringTestExperiments';
  repository: 'tonel:///path/to/refactoring-mutation/src';
  load.
```

Notes:

- The repository uses Tonel format (`.class.st` files), hence the `tonel://` URL.
- Replace `/path/to/refactoring-mutation/src` with the local path on your machine.

## Run the provided scripts (per target project)

Most experiments in this project are meant to be executed via script classes.

- Scripts live on the class side of subclasses of `RefactoringMutationTestingScripts`.
- There is one scripts class per target project (see classes named like `*RefactoringMutationTestingScripts`).
- You can run everything for a project (`runAll`) or a single refactoring script (for example `runExtractMethod`, `runInlineMethod`, `runRenameMethod`, ...).
- Each script writes a CSV report to the image directory (next to the `.image` file) with a name like `<label>-Refazzing.csv`.

Example (evaluate in a Playground):

```smalltalk
"Run all refactoring experiments for one target project"
AVLRefactoringMutationTestingScripts runAll.

"Or run a single refactoring experiment"
AVLRefactoringMutationTestingScripts runExtractMethod.
```

## Slang: pragma-aware refactorings

`SlangRefactoringMutationTestingScripts` tests whether refactorings keep registered Slang pragmas (`var:type:`, `var:declareC:`, ...) in step with the code.

- **Target:** the Slang test fixture classes that carry Slang pragmas, such as `SlangBasicTranslationTestClass` and `SlangBasicTypeInferenceTestClass`. See `classesToMutate`.
- **Oracle:** the Slang tests that translate those fixtures to C. See `testClasses`. A stale pragma changes the generated C, so a test fails and the mutant is killed.
- **Requirements:** an image with VMMaker (Slang and Slang-Tests) and the refactoring engine changes that register pragma roles (`OCPragmaArgumentRoles`, `SlangPragmaRoles register`).

Every test runs against every mutant, because the tests parse the fixtures instead of running them. The time budget is off, so runs can be long; run one refactoring at a time.

Run with the pragma roles registered (evaluate in a Playground):

```smalltalk
SlangRefactoringMutationTestingScripts runRenameArgOrTemp.
SlangRefactoringMutationTestingScripts runAll.
```

Run the same scripts with the pragma roles unregistered, to see what the roles change. The roles are registered again when the run ends:

```smalltalk
SlangRefactoringMutationTestingScripts runWithoutPragmaRoles: #runRenameArgOrTemp.
SlangRefactoringMutationTestingScripts runAllWithoutPragmaRoles.
```

The first form writes `Slang-<refactoring>-Refazzing.csv` next to the image. The second writes `Slang-<refactoring>-WithoutPragmaRoles-Refazzing.csv`.

## Example: run an analysis programmatically

You can use `ExtractMethodMutationOperator` and `ExtractMethodNoPreconditionMutationOperator` as follows:

```smalltalk
testClasses := { UUIDPrimitivesTest }.
classesToMutate := {
	UUID.
	UUIDGenerator }.

analysis := MTAnalysis new
	classesToMutate: classesToMutate;
	testClasses: testClasses;
	operators: { ExtractMethodMutationOperator new }.

analysis run.

"Inspect results"
analysis generalResult inspect.
```

```smalltalk
testClasses := { UUIDPrimitivesTest }.
classesToMutate := {
	UUID.
	UUIDGenerator }.

analysis := MTAnalysis new
	classesToMutate: classesToMutate;
	testClasses: testClasses;
	operators: { ExtractMethodNoPreconditionMutationOperator new }.

analysis run.

"Inspect results"
analysis generalResult inspect.
```
