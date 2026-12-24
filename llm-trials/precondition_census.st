"Precondition census: for every input the Refazz run methods generate, before any precondition filter,
evaluate each leaf condition of the refactoring's applicability and breaking-change preconditions on its own,
and write one JSON line per input. No test is run and no change is installed.

Environment: CENSUS_SCRIPTS the RefactoringMutationTestingScripts subclass, CENSUS_RUNS the run selectors
(space separated, default all seven), CENSUS_OUT the output file, CENSUS_CAP the most inputs per operator and
run (default 3000, sampled with a fixed seed), CENSUS_PATCH_DIR a folder of method sources to compile first
(nodesOf.st.txt, mutationsFor.st.txt, runAddArgument.st.txt), optional."

| env scriptsClass runs out cap patchDir leavesOf nameOf evalLeaf census random |
env := Smalltalk os environment.
scriptsClass := Smalltalk at: (env at: 'CENSUS_SCRIPTS') asSymbol.
runs := (env at: 'CENSUS_RUNS' ifAbsent: [ 'runAddArgument runCompositeExtractMethod runExtractMethod runInlineMethod runRenameArgOrTemp runRenameClass runRenameMethod' ]) substrings collect: #asSymbol.
cap := (env at: 'CENSUS_CAP' ifAbsent: [ '3000' ]) asNumber.
patchDir := env at: 'CENSUS_PATCH_DIR' ifAbsent: [ nil ].
patchDir ifNotNil: [
	(patchDir asFileReference / 'nodesOf.st.txt') exists ifTrue: [
		RefactoringMutationOperator compile: (patchDir asFileReference / 'nodesOf.st.txt') contents classified: 'mutant generation' ].
	(patchDir asFileReference / 'mutationsFor.st.txt') exists ifTrue: [
		RefactoringMutationOperator compile: (patchDir asFileReference / 'mutationsFor.st.txt') contents classified: 'mutant generation' ].
	(patchDir asFileReference / 'runAddArgument.st.txt') exists ifTrue: [
		RefactoringMutationTestingScripts class compile: (patchDir asFileReference / 'runAddArgument.st.txt') contents classified: 'running' ] ].
random := Random seed: 42.

leavesOf := nil.
leavesOf := [ :cond |
	(cond isKindOf: RBConjunctiveCondition)
		ifTrue: [ (leavesOf value: (cond instVarNamed: 'left')) , (leavesOf value: (cond instVarNamed: 'right')) ]
		ifFalse: [ OrderedCollection with: cond ] ].
nameOf := nil.
nameOf := [ :cond |
	cond class == RBNegationCondition
		ifTrue: [ 'not ' , (nameOf value: (cond instVarNamed: 'condition')) ]
		ifFalse: [
			(cond class instVarNames includes: #block)
				ifTrue: [ cond class name , ' in ' , ([ ((cond instVarNamed: 'block') homeMethod) printString ] on: Error do: [ :e | '?' ]) ]
				ifFalse: [ cond class name asString ] ] ].
evalLeaf := [ :cond |
	[ cond check ifTrue: [ 'pass' ] ifFalse: [ 'fail' ] ]
		on: Error , Warning
		do: [ :e | 'error ' , e class name ] ].

census := [ :scripts :operators :label :stream |
	| methods |
	methods := (MTAnalysis new
		classesToMutate: ((scripts respondsTo: #sampledClasses) ifTrue: [ scripts sampledClasses ] ifFalse: [ scripts classesToMutate ]);
		testClasses: #();
		operators: operators;
		yourself) methodsToMutate.
	operators do: [ :op |
		| mode mutants |
		mode := RefazzLLMTaskExporter new modeFor: { op class name asString } label: label.
		mutants := OrderedCollection new.
		methods do: [ :cm |
			((cm hasPragmaNamed: #ignoreForMutations) or: [ cm hasPragmaNamed: #ignoreForCoverage ]) ifFalse: [
				[ ((op nodesOf: cm parseTree) collectWithIndex: [ :node :index |
					(op instVarNamed: 'strategies') collect: [ :strategy |
						RefactoringMutation for: cm using: op nodeNumber: index ofClass: cm methodClass withData: node strategy: strategy ] ])
						flattened do: [ :m |
							([ (op appliesToNode: m) and: [ m refactoring notNil ] ] on: Error do: [ :e | false ])
								ifTrue: [ mutants add: m ] ] ]
					on: Error do: [ :e | nil ] ] ].
		mutants size > cap ifTrue: [ mutants := (mutants asArray shuffleBy: random) first: cap ].
		mutants do: [ :m |
			| rec ref prepare app bc |
			ref := m refactoring.
			prepare := [ ref prepareForExecution. 'ok' ] on: Error , Warning do: [ :e | 'error ' , e class name ].
			app := [ (ref applicabilityPreconditions flatCollect: [ :c | leavesOf value: c ])
					collect: [ :c | { nameOf value: c. evalLeaf value: c } ] ]
				on: Error , Warning do: [ :e | { { 'building preconditions'. 'error ' , e class name } } ].
			bc := nil.
			(app allSatisfy: [ :pair | pair second = 'pass' ]) ifTrue: [
				bc := [ (ref breakingChangePreconditions flatCollect: [ :c | leavesOf value: c ])
						collect: [ :c | { nameOf value: c. evalLeaf value: c } ] ]
					on: Error , Warning do: [ :e | { { 'building preconditions'. 'error ' , e class name } } ] ].
			rec := Dictionary new.
			rec
				at: 'label' put: label;
				at: 'mode' put: mode;
				at: 'operator' put: op class name asString;
				at: 'strategy' put: ([ m strategy class name asString ] on: Error do: [ :e | nil ]);
				at: 'refactoring' put: ref class name asString;
				at: 'class' put: m originalMethod methodClass name asString;
				at: 'selector' put: m originalMethod selector asString;
				at: 'node' put: ([ m data class name asString ] on: Error do: [ :e | nil ]);
				at: 'prepare' put: prepare;
				at: 'applicability' put: (app collect: [ :p | p asArray ]) asArray;
				at: 'breaking_change' put: (bc ifNotNil: [ (bc collect: [ :p | p asArray ]) asArray ]).
			stream nextPutAll: (STONJSON toString: rec); lf ].
		stream flush ] ].

scriptsClass class compile: 'calculateRefactoringCoverageFor: refactoringsList using: operators
	| label |
	label := self currentLabel.
	Stdio stdout nextPutAll: ''LABEL '' , label; lf; flush.
	self logger: (WriteStream on: String new).
	^ (Smalltalk at: #CensusBlock) value: self value: operators value: label' classified: 'census'.
scriptsClass class compile: 'reload' classified: 'census'.
scriptsClass class compile: 'shouldRunUnion ^ false' classified: 'census'.

(env at: 'CENSUS_OUT') asFileReference ensureDelete; writeStreamDo: [ :stream |
	Smalltalk at: #CensusBlock put: [ :scripts :operators :label | census value: scripts value: operators value: label value: stream ].
	runs do: [ :run |
		scriptsClass logger: (WriteStream on: String new).
		[ scriptsClass perform: run ] on: Error do: [ :e | Stdio stdout nextPutAll: 'RUN_ERROR ' , run , ' ' , e printString; lf; flush ].
		Stdio stdout nextPutAll: 'RUN_DONE ' , run; lf; flush ] ].
Stdio stdout nextPutAll: 'CENSUS_DONE'; lf; flush.
Smalltalk quitPrimitive
