"Engine coverage: for a sample of the inputs each Refazz run method generates (a fixed number per operator
and run, before any precondition filter), run the refactoring the way the forced modes do (prepare, check the
applicability and breaking-change preconditions, then transform the model, whatever the checks say) under a
CoverageCollector over the refactoring engine's packages. Nothing is installed in the system. Writes one JSON
object per run method: the covered methods, and the uncovered methods and nodes of every class the run reached.

Environment: COV_SCRIPTS the RefactoringMutationTestingScripts subclass, COV_RUNS the run selectors (default
all seven), COV_PER_OPERATOR inputs per operator and run (default 60), COV_OUT the output file (JSON lines),
COV_PATCH_DIR as CENSUS_PATCH_DIR in precondition_census.st."

| env scriptsClass runs perOp patchDir random sample engineMethods collect |
env := Smalltalk os environment.
scriptsClass := Smalltalk at: (env at: 'COV_SCRIPTS') asSymbol.
runs := (env at: 'COV_RUNS' ifAbsent: [ 'runAddArgument runCompositeExtractMethod runExtractMethod runInlineMethod runRenameArgOrTemp runRenameClass runRenameMethod' ]) substrings collect: #asSymbol.
perOp := (env at: 'COV_PER_OPERATOR' ifAbsent: [ '60' ]) asNumber.
patchDir := env at: 'COV_PATCH_DIR' ifAbsent: [ nil ].
patchDir ifNotNil: [
	#( 'nodesOf.st.txt' 'mutationsFor.st.txt' ) do: [ :f |
		(patchDir asFileReference / f) exists ifTrue: [
			RefactoringMutationOperator compile: (patchDir asFileReference / f) contents classified: 'mutant generation' ] ].
	(patchDir asFileReference / 'runAddArgument.st.txt') exists ifTrue: [
		RefactoringMutationTestingScripts class compile: (patchDir asFileReference / 'runAddArgument.st.txt') contents classified: 'running' ] ].
random := Random seed: 7.
engineMethods := ((PackageOrganizer default packageNames select: [ :n |
	(n beginsWith: 'Refactoring-') and: [ (n includesSubstring: 'Test') not and: [ (n includesSubstring: 'UI') not and: [ (n includesSubstring: 'DataForTesting') not ] ] ] ])
		flatCollect: [ :n | (PackageOrganizer default packageNamed: n) methods ]) asArray.

collect := [ :scripts :operators :label |
	| methods |
	methods := (MTAnalysis new classesToMutate: ((scripts respondsTo: #sampledClasses) ifTrue: [ scripts sampledClasses ] ifFalse: [ scripts classesToMutate ]); testClasses: #(); operators: operators; yourself) methodsToMutate.
	operators do: [ :op |
		| mutants |
		mutants := OrderedCollection new.
		methods do: [ :cm |
			((cm hasPragmaNamed: #ignoreForMutations) or: [ cm hasPragmaNamed: #ignoreForCoverage ]) ifFalse: [
				[ ((op nodesOf: cm parseTree) collectWithIndex: [ :node :index |
					(op instVarNamed: 'strategies') collect: [ :strategy |
						RefactoringMutation for: cm using: op nodeNumber: index ofClass: cm methodClass withData: node strategy: strategy ] ])
						flattened do: [ :m | mutants add: m ] ] on: Error do: [ :e | nil ] ] ].
		mutants := (mutants asArray shuffleBy: random) asOrderedCollection.
		(mutants first: (mutants size min: perOp * 20)) do: [ :m |
			((sample at: #count) < perOp and: [ [ (op appliesToNode: m) and: [ m refactoring notNil ] ] on: Error do: [ :e | false ] ])
				ifTrue: [ (sample at: #mutants) add: m. sample at: #count put: (sample at: #count) + 1 ] ].
		sample at: #count put: 0 ] ].

scriptsClass class compile: 'calculateRefactoringCoverageFor: refactoringsList using: operators
	| label |
	label := self currentLabel.
	self logger: (WriteStream on: String new).
	^ (Smalltalk at: #CoverageCollectBlock) value: self value: operators value: label' classified: 'census'.
scriptsClass class compile: 'reload' classified: 'census'.
scriptsClass class compile: 'shouldRunUnion ^ false' classified: 'census'.
Smalltalk at: #CoverageCollectBlock put: [ :scripts :operators :label | collect value: scripts value: operators value: label ].

(env at: 'COV_OUT') asFileReference ensureDelete; writeStreamDo: [ :stream |
	runs do: [ :run |
		| collector result touched rec uncoveredNodes refClasses coveredNames |
		sample := Dictionary new.
		sample at: #mutants put: OrderedCollection new; at: #count put: 0.
		scriptsClass logger: (WriteStream on: String new).
		[ scriptsClass perform: run ] on: Error do: [ :e | Stdio stdout nextPutAll: 'RUN_ERROR ' , run , ' ' , e printString; lf; flush ].
		refClasses := ((sample at: #mutants) collect: [ :m | m refactoring class ]) asSet.
		collector := CoverageCollector new.
		collector methods: engineMethods.
		result := collector runOn: [
			(sample at: #mutants) do: [ :m |
				| ref |
				ref := m refactoring.
				[ ref prepareForExecution ] on: Error , Warning do: [ :e | nil ].
				[ ref failedApplicabilityPreconditions ] on: Error , Warning do: [ :e | nil ].
				[ ref failedBreakingChangePreconditions ] on: Error , Warning do: [ :e | nil ].
				[ ref privateTransform ] on: Error , Warning do: [ :e | nil ] ] ].
		coveredNames := (result methods collect: [ :cm | cm printString ]) asSet.
		touched := ((result methods collect: [ :cm | cm methodClass instanceSide ]) asSet ,
			(refClasses flatCollect: [ :c | c withAllSuperclasses reject: [ :s | s == Object or: [ s == ProtoObject ] ] ])) asSet.
		uncoveredNodes := result uncoveredNodes select: [ :n | coveredNames includes: n methodNode compiledMethod printString ].
		rec := Dictionary new.
		rec
			at: 'run' put: run asString;
			at: 'inputs' put: (sample at: #mutants) size;
			at: 'refactorings' put: (refClasses collect: [ :c | c name asString ]) asArray;
			at: 'covered' put: (result methods collect: [ :cm | cm printString ]) asArray;
			at: 'uncovered_in_touched_classes' put: ((engineMethods select: [ :cm |
				(touched includes: cm methodClass instanceSide) and: [ (coveredNames includes: cm printString) not ] ]) collect: [ :cm | cm printString ]) asArray;
			at: 'uncovered_nodes_in_covered_methods' put: (uncoveredNodes collect: [ :n |
				{ n methodNode compiledMethod printString. n class name asString. (n sourceCode copyReplaceAll: String cr with: ' ') truncateTo: 120 } ]) asArray.
		stream nextPutAll: (STONJSON toString: rec); lf; flush.
		Stdio stdout nextPutAll: 'RUN_DONE ' , run , ' ' , (sample at: #mutants) size printString; lf; flush ] ].
Stdio stdout nextPutAll: 'COVERAGE_DONE'; lf; flush.
Smalltalk quitPrimitive
