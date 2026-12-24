"Facts for the trial 1 heuristic baselines, computed in a Pharo image that has the project loaded.
Input: JSON list at $HEUR_IN, one object per task with id, newSelector and defClasses (the classes,
'Foo' or 'Foo class', that the refactoring gives a method named newSelector).
Output: JSON object at $HEUR_OUT with, per task id, the project senders of newSelector (test and
non-test), the methods that each defining class resolved newSelector to before the change (its own
definition, which is replaced, or the inherited one, which is now shadowed), and which of those the project test
suite executes. Project packages come from $HEUR_PACKAGES (comma separated) and tests are the
TestCase subclasses in them.
Run: HEUR_IN=... HEUR_OUT=... HEUR_PACKAGES=... pharo --headless X.image st heuristics_facts.st"

| env packages projectMethods testClasses executed links tasks result out key |
env := Smalltalk os environment.
packages := (env at: 'HEUR_PACKAGES') substrings: ','.
projectMethods := packages flatCollect: [ :name | (PackageOrganizer default packageNamed: name) methods ].
testClasses := (packages flatCollect: [ :name | (PackageOrganizer default packageNamed: name) definedClasses ])
	select: [ :c | c isTestCase and: [ c isAbstract not ] ].

key := [ :m | m methodClass name , '>>' , m selector ].
executed := Set new.
links := OrderedCollection new.
(projectMethods reject: [ :m | m methodClass isTestCase or: [ m methodClass isClassSide and: [ m methodClass instanceSide isTestCase ] ] ])
	do: [ :m |
		| name link |
		name := key value: m.
		link := MetaLink new
			        metaObject: [ executed add: name ];
			        selector: #value;
			        control: #before.
		[ m ast link: link. links add: link ] on: Error do: [ :e | nil ] ].
[ testClasses do: [ :tc | tc suite run ] ] ensure: [ links do: [ :l | l uninstall ] ].

tasks := STONJSON fromString: (env at: 'HEUR_IN') asFileReference contents.
result := Dictionary new.
tasks do: [ :t |
	| sel senders shadowed facts |
	sel := (t at: 'newSelector') asSymbol.
	senders := projectMethods select: [ :m | m sendsSelector: sel ].
	shadowed := Set new.
	(t at: 'defClasses') do: [ :name |
		| cls inherited |
		cls := (name endsWith: ' class')
			       ifTrue: [ (Smalltalk at: (name allButLast: 6) asSymbol ifAbsent: [ nil ]) ifNotNil: [ :c | c class ] ]
			       ifFalse: [ Smalltalk at: name asSymbol ifAbsent: [ nil ] ].
		cls ifNotNil: [
			inherited := cls lookupSelector: sel.
			inherited ifNotNil: [ shadowed add: (key value: inherited) ] ] ].
	facts := Dictionary new.
	facts
		at: 'senders' put: (senders reject: [ :m | m methodClass isTestCase ] thenCollect: key) asArray;
		at: 'test_senders' put: (senders select: [ :m | m methodClass isTestCase ] thenCollect: key) asArray;
		at: 'shadowed' put: shadowed asArray;
		at: 'shadowed_executed' put: (shadowed select: [ :m | executed includes: m ]) asArray.
	result at: (t at: 'id') put: facts ].

out := (env at: 'HEUR_OUT') asFileReference.
out ensureDelete.
out writeStreamDo: [ :s | s nextPutAll: (STONJSON toStringPretty: result) ].
Stdio stdout nextPutAll: 'executed project methods: ', executed size printString, ' of ', projectMethods size printString; lf; flush.
Smalltalk quitPrimitive.
