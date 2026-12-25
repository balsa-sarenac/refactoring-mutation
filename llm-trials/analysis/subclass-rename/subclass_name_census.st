"How often can Rename Method be given a name that a subclass already defines, and does the engine notice?
For every method of the project's non-test classes, take each selector SubclassMethodNameStrategy proposes with the
same number of arguments and check the engine's preconditions. No change is installed and no test is run.
Writes one JSON line per method that has a candidate, then prints one CENSUS line with the totals.

Environment: CENSUS_SCRIPTS the RefactoringMutationTestingScripts subclass (its packages must be loaded), CENSUS_OUT the output file.
Run in a throwaway image copy: pharo --headless copy.image st subclass_name_census.st"

| env scripts strategy classes model methods superclasses withCandidate pairs silentPairs withSilent pickedSilent |
env := Smalltalk os environment.
scripts := Smalltalk at: (env at: 'CENSUS_SCRIPTS') asSymbol.
strategy := SubclassMethodNameStrategy new.
classes := scripts classesToMutate asArray.
model := RBNamespace onEnvironment: (RBClassEnvironment classes: classes , scripts testClasses).
methods := classes flatCollect: [ :c | c localMethods asArray , c class localMethods asArray ].
superclasses := classes select: [ :c | c subclasses notEmpty ].
withCandidate := pairs := silentPairs := withSilent := pickedSilent := 0.
(env at: 'CENSUS_OUT') asFileReference ensureDelete; writeStreamDo: [ :stream |
	methods do: [ :method |
		| node picked names results |
		node := method parseTree.
		picked := strategy selectorFor: node.
		picked ifNotNil: [
			names := (strategy candidateSelectorsFor: node) select: [ :each |
				each numArgs = node numArgs and: [ (strategy isReservedFor: method methodClass selector: each) not ] ].
			results := names collect: [ :each |
				| refactoring |
				refactoring := ReRenameMethodRefactoring
					model: model
					renameMethod: method selector
					in: method methodClass name
					to: each
					permutation: (1 to: node numArgs).
				[ refactoring failedApplicabilityPreconditions notEmpty
					ifTrue: [ 'refused' ]
					ifFalse: [ refactoring failedBreakingChangePreconditions notEmpty ifTrue: [ 'warned' ] ifFalse: [ 'silent' ] ] ]
					on: Error do: [ :e | 'error ' , e class name ] ].
			withCandidate := withCandidate + 1.
			pairs := pairs + names size.
			silentPairs := silentPairs + (results count: [ :each | each = 'silent' ]).
			(results includes: 'silent') ifTrue: [ withSilent := withSilent + 1 ].
			(results at: (names indexOf: picked)) = 'silent' ifTrue: [ pickedSilent := pickedSilent + 1 ].
			stream nextPutAll: (STONJSON toString: (Dictionary new
				at: 'class' put: method methodClass name asString;
				at: 'selector' put: method selector asString;
				at: 'picked' put: picked asString;
				at: 'picked_result' put: (results at: (names indexOf: picked));
				at: 'names' put: names size;
				at: 'silent' put: (results count: [ :each | each = 'silent' ]);
				at: 'warned' put: (results count: [ :each | each = 'warned' ]);
				at: 'other' put: (results reject: [ :each | #( 'silent' 'warned' ) includes: each ]) asArray;
				yourself)); lf ] ] ].
Stdio stdout nextPutAll: 'CENSUS ' , (STONJSON toString: (Dictionary new
	at: 'scripts' put: scripts name asString;
	at: 'classes' put: classes size;
	at: 'classes_with_subclasses' put: superclasses size;
	at: 'methods' put: methods size;
	at: 'methods_with_candidate' put: withCandidate;
	at: 'methods_with_silent_candidate' put: withSilent;
	at: 'methods_picked_silent' put: pickedSilent;
	at: 'pairs' put: pairs;
	at: 'silent_pairs' put: silentPairs;
	yourself)); lf; flush.
Smalltalk quitPrimitive
