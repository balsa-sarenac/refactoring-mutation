"Apply the changes the refactoring engine recorded for one attempt, then run the project tests.
Input: JSON list at $REPLAY_IN of {kind, description, new}, as in the export's changes field.
Tests: the TestCase subclasses in $TEST_PACKAGES (space separated), as run_pharo_tests.sh runs them,
without the tests named in $EXCLUDE_TESTS (space separated, 'Class>>selector').
Prints REFAZZ_APPLY_ERROR on a change it cannot apply, then REFAZZ_RESULT {json}.
Run in a throwaway copy of an image that has the project loaded:
  REPLAY_IN=... TEST_PACKAGES=... pharo --headless X.image st replay_engine_changes.st"

| env changes classNamed suite result json |
env := Smalltalk os environment.
changes := STONJSON fromString: (env at: 'REPLAY_IN') asFileReference contents.
classNamed := [ :name |
	(name endsWith: ' class')
		ifTrue: [ (Smalltalk globals at: (name allButLast: 6) asSymbol) class ]
		ifFalse: [ Smalltalk globals at: name asSymbol ] ].
[ EpMonitor disableDuring: [
	changes do: [ :c |
		| kind description words |
		kind := c at: 'kind'.
		description := (c at: 'description') trimBoth.
		kind = 'ReAddMethodChange' ifTrue: [
			| header category |
			header := description trimLeft: [ :ch | ch asInteger = 33 ].
			category := (header copyAfter: $') copyUpTo: $'.
			(classNamed value: (header copyUpToSubstring: ' methodsFor:') trimBoth)
				compile: (c at: 'new')
				classified: category ].
		kind = 'ReRemoveMethodChange' ifTrue: [
			words := description substrings: ' '.
			(classNamed value: (description copyUpToSubstring: ' removeSelector:') trimBoth)
				removeSelector: (words last allButFirst: 1) asSymbol ].
		kind = 'ReRenameClassChange' ifTrue: [
			words := description substrings: ' '.
			(Smalltalk globals at: words first asSymbol) rename: (words last allButFirst: 1) asSymbol ].
		(#( 'ReAddMethodChange' 'ReRemoveMethodChange' 'ReRenameClassChange' ) includes: kind)
			ifFalse: [ Error signal: 'unknown change kind ' , kind ] ] ] ]
	on: Error
	do: [ :e |
		Stdio stdout nextPutAll: 'REFAZZ_APPLY_ERROR ' , e printString; lf; flush.
		Smalltalk snapshot: false andQuit: true ].

suite := TestSuite named: 'refazz-replay'.
((env at: 'TEST_PACKAGES' ifAbsent: [ 'AI-Algorithms-Graph-Tests' ]) substrings: ' ') do: [ :name |
	((PackageOrganizer default packageNamed: name) definedClasses
		select: [ :c | c isTestCase and: [ c isAbstract not ] ])
		do: [ :c | suite addTests: (c suite tests reject: [ :t |
			((env at: 'EXCLUDE_TESTS' ifAbsent: [ '' ]) substrings: ' ') includes: t class name , '>>' , t selector ]) ] ].
result := suite run.
json := STONJSON toString: (Dictionary new
	at: 'passed' put: result passedCount;
	at: 'failed' put: result failureCount;
	at: 'errors' put: result errorCount;
	at: 'failing_tests' put: ((result failures asArray , result errors asArray) collect: [ :t | t printString ]);
	yourself).
Stdio stdout nextPutAll: 'REFAZZ_RESULT ' , json; lf; flush.
Smalltalk snapshot: false andQuit: true.
