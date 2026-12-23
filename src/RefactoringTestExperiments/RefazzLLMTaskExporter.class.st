"
I export Refazz attempts as JSON lines so that LLM trials can reuse them as tasks with known outcomes.

Each line describes one attempt: the refactoring and its operator, the strategy that produced the parameters, the method and node it applies to, the preconditions that failed with their messages and violators, the changes the engine computed, and the outcome of the project tests (`tests_failed`, `tests_passed` or `did_not_complete`). The `mode` field follows the execution modes of the Refazz paper: EM1 valid input, EM2 input exploration, EM3 forced after an applicability rejection, EM4 forced after a behavior-preserving warning.

I plug into `RefactoringMutationTestingScripts` through its `exporter:` hook, so the runs are exactly the ones Refazz performs.

Export every refactoring for the graph algorithms project, modes EM1, EM2 and EM4, next to the image:

```
RefazzLLMTaskExporter exportGraphAlgorithms.
```

Export with the full project test suite run on every attempt, instead of MuTalk's default of only the tests that cover the mutated method:

```
RefazzLLMTaskExporter exportGraphAlgorithmsWithFullSuite.
```

Export only Rename Method, all four modes:

```
RefazzLLMTaskExporter
	exportWith: GraphAlgorithmsRefactoringMutationTestingScripts
	project: 'graph-algorithms'
	runs: #( runRenameMethod )
	modes: #( 'EM1' 'EM2' 'EM3' 'EM4' ).
```
"
Class {
	#name : 'RefazzLLMTaskExporter',
	#superclass : 'Object',
	#instVars : [
		'stream',
		'project',
		'modes',
		'counter',
		'testSelectionStrategy'
	],
	#category : 'RefactoringTestExperiments-LLM',
	#package : 'RefactoringTestExperiments',
	#tag : 'LLM'
}

{ #category : 'accessing' }
RefazzLLMTaskExporter class >> allRuns [

	^ #( runAddArgument runCompositeExtractMethod runExtractMethod runInlineMethod runRenameArgOrTemp runRenameClass runRenameMethod )
]

{ #category : 'accessing' }
RefazzLLMTaskExporter class >> defaultModes [
	"EM3 is left out by default: it holds most attempts and few of them complete."

	^ #( 'EM1' 'EM2' 'EM4' )
]

{ #category : 'exporting' }
RefazzLLMTaskExporter class >> exportArtefact [

	<script>
	^ self
		  exportWith: ArtefactRefactoringMutationTestingScripts
		  project: 'artefact'
		  runs: self allRuns
		  modes: self defaultModes
]

{ #category : 'exporting' }
RefazzLLMTaskExporter class >> exportGraphAlgorithms [

	<script>
	^ self
		  exportWith: GraphAlgorithmsRefactoringMutationTestingScripts
		  project: 'graph-algorithms'
		  runs: self allRuns
		  modes: self defaultModes
]

{ #category : 'exporting' }
RefazzLLMTaskExporter class >> exportGraphAlgorithmsWithFullSuite [

	<script>
	^ self
		  exportWith: GraphAlgorithmsRefactoringMutationTestingScripts
		  project: 'graph-algorithms-fullsuite'
		  runs: self allRuns
		  modes: self defaultModes
		  testSelectionStrategy: MTAllTestsMethodsRunningTestSelectionStrategy new
]

{ #category : 'exporting' }
RefazzLLMTaskExporter class >> exportSoup [

	<script>
	^ self
		  exportWith: SoupRefactoringMutationTestingScripts
		  project: 'soup'
		  runs: self allRuns
		  modes: self defaultModes
]

{ #category : 'exporting' }
RefazzLLMTaskExporter class >> exportWith: aScriptsClass project: aName runs: runSelectors modes: modeNames [

	^ self
		  exportWith: aScriptsClass
		  project: aName
		  runs: runSelectors
		  modes: modeNames
		  testSelectionStrategy: nil
]

{ #category : 'exporting' }
RefazzLLMTaskExporter class >> exportWith: aScriptsClass project: aName runs: runSelectors modes: modeNames testSelectionStrategy: aStrategyOrNil [
	"Run the generic Refazz scripts of RefactoringMutationTestingScripts on aScriptsClass and write one JSON line per attempt.
	The generic implementations are called directly, so the CSV logger of the subclass is not opened and the labels stay readable.
	aStrategyOrNil replaces the test selection strategy of every MuTalk analysis; nil keeps MuTalk's default."

	| file exporter |
	file := FileLocator imageDirectory asFileReference / ('refazz-llm-' , aName , '.jsonl').
	file ensureDelete.
	file writeStreamDo: [ :out |
		exporter := self new
			            stream: out;
			            project: aName;
			            modes: modeNames;
			            testSelectionStrategy: aStrategyOrNil;
			            yourself.
		aScriptsClass
			logger: (WriteStream on: String new);
			showAnalysisResults: false;
			exporter: exporter.
		"The export does not need coverage of the refactoring code, and on Pharo 15 measuring it exhausts memory"
		(aScriptsClass respondsTo: #measureRefactoringCoverage:) ifTrue: [
			aScriptsClass measureRefactoringCoverage: false ].
		[
		runSelectors do: [ :selector |
			(RefactoringMutationTestingScripts class >> selector)
				valueWithReceiver: aScriptsClass
				arguments: #(  ) ] ] ensure: [
			aScriptsClass exporter: nil.
			(aScriptsClass respondsTo: #measureRefactoringCoverage:) ifTrue: [
				aScriptsClass measureRefactoringCoverage: true ] ] ].
	^ file
]

{ #category : 'describing' }
RefazzLLMTaskExporter >> changesOf: aRefactoring [

	^ self safe: [
		  (aRefactoring changes changes collect: [ :change |
			   Dictionary new
				   at: 'kind' put: change class name asString;
				   at: 'description' put: change printString;
				   at: 'old' put: (self safe: [ change oldVersionTextToDisplay asString ]);
				   at: 'new' put: (self safe: [ change textToDisplay asString ]);
				   yourself ]) asArray ]
]

{ #category : 'describing' }
RefazzLLMTaskExporter >> describeCondition: aCondition [

	| message |
	message := self safe: [ String streamContents: [ :s | aCondition violationMessageOn: s ] ].
	(message isNil or: [ message isEmpty ]) ifTrue: [ message := self safe: [ aCondition errorString asString ] ].
	message ifNil: [ message := aCondition printString ].
	^ Dictionary new
		  at: 'condition' put: aCondition class name asString;
		  at: 'message' put: message;
		  at: 'violators' put: (self safe: [ (aCondition violators collect: [ :v | v printString ]) asArray ]);
		  yourself
]

{ #category : 'describing' }
RefazzLLMTaskExporter >> describeConditions: aCollection [

	aCollection ifNil: [ ^ Array new ].
	^ (aCollection collect: [ :each | self describeCondition: each ]) asArray
]

{ #category : 'describing' }
RefazzLLMTaskExporter >> describeTests: anEvaluationResult [
	"The failing and erroring tests of a killed mutant, when the evaluation result keeps them"

	^ self safe: [
		  | testResult |
		  testResult := anEvaluationResult result.
		  ((testResult failures , testResult errors) collect: [ :t | t printString ]) asArray ]
]

{ #category : 'exporting' }
RefazzLLMTaskExporter >> exportReport: aReport operators: operators label: aString [

	| result operatorNames mode |
	result := aReport mutationAnalysis generalResult.
	operatorNames := operators collect: [ :each | each class name asString ].
	mode := self modeFor: operatorNames label: aString.
	(modes includes: mode) ifFalse: [ ^ self ].
	result killedMutants do: [ :each | self write: each outcome: 'tests_failed' mode: mode label: aString ].
	result aliveMutants do: [ :each | self write: each outcome: 'tests_passed' mode: mode label: aString ].
	result terminatedMutants do: [ :each | self write: each outcome: 'did_not_complete' mode: mode label: aString ]
]

{ #category : 'configuring' }
RefazzLLMTaskExporter >> configureAnalysis: anAnalysis [

	testSelectionStrategy ifNotNil: [ :strategy | anAnalysis testSelectionStrategy: strategy ]
]

{ #category : 'describing' }
RefazzLLMTaskExporter >> expressionOf: aRefactoring [
	"Refactorings that define storeOn: are stored as is. Object>>storeOn: would follow the model up to Smalltalk globals and never end, so for the others write the class name and the instance variables that hold plain values."

	(aRefactoring class lookupSelector: #storeOn:) methodClass == Object ifFalse: [ ^ aRefactoring storeString ].
	^ String streamContents: [ :s |
		  s nextPutAll: aRefactoring class name; nextPutAll: ' {'.
		  aRefactoring class allInstVarNames do: [ :name |
			  (self plainValueString: (aRefactoring instVarNamed: name)) ifNotNil: [ :value |
				  s space; nextPutAll: name; nextPutAll: ': '; nextPutAll: value; nextPut: $. ] ].
		  s nextPutAll: ' }' ]
]

{ #category : 'describing' }
RefazzLLMTaskExporter >> plainValueString: anObject [

	anObject ifNil: [ ^ nil ].
	anObject isLiteral ifTrue: [ ^ anObject storeString ].
	(anObject isKindOf: Interval) ifTrue: [ ^ anObject printString ].
	(anObject isKindOf: Behavior) ifTrue: [ ^ anObject name asString ].
	((anObject class name beginsWith: 'RB') and: [ (anObject class name endsWith: 'Class') or: [ anObject class name endsWith: 'Metaclass' ] ])
		ifTrue: [ ^ anObject name asString ].
	^ nil
]

{ #category : 'initialization' }
RefazzLLMTaskExporter >> initialize [

	super initialize.
	counter := 0.
	modes := self class defaultModes
]

{ #category : 'describing' }
RefazzLLMTaskExporter >> modeFor: operatorNames label: aString [
	"The run labels of RefactoringMutationTestingScripts name the mode; operator names are the fallback."

	(aString includesSubstring: 'Behavior Preserving') ifTrue: [ ^ 'EM4' ].
	(aString includesSubstring: 'Ignored Failed') ifTrue: [ ^ 'EM3' ].
	(operatorNames anySatisfy: [ :n | n includesSubstring: 'BehPres' ]) ifTrue: [ ^ 'EM4' ].
	(operatorNames anySatisfy: [ :n |
		 #( 'InvalidPrecondition' 'PreconditionsMutation' 'InvalidInput' 'NoPrecondition' 'WithoutPreconditions' )
			 anySatisfy: [ :key | n includesSubstring: key ] ]) ifTrue: [ ^ 'EM3' ].
	(aString includesSubstring: 'Fuzzed') ifTrue: [ ^ 'EM2' ].
	^ 'EM1'
]

{ #category : 'accessing' }
RefazzLLMTaskExporter >> modes: aCollection [

	modes := aCollection
]

{ #category : 'accessing' }
RefazzLLMTaskExporter >> project: aString [

	project := aString
]

{ #category : 'private' }
RefazzLLMTaskExporter >> safe: aBlock [

	^ aBlock
		  on: Error
		  do: [ :e | nil ]
]

{ #category : 'accessing' }
RefazzLLMTaskExporter >> testSelectionStrategy: aStrategyOrNil [

	testSelectionStrategy := aStrategyOrNil
]

{ #category : 'accessing' }
RefazzLLMTaskExporter >> stream: aWriteStream [

	stream := aWriteStream
]

{ #category : 'exporting' }
RefazzLLMTaskExporter >> write: anEvaluationResult outcome: outcome mode: mode label: aString [

	| mutant record node |
	mutant := (anEvaluationResult respondsTo: #mutant)
		          ifTrue: [ anEvaluationResult mutant ]
		          ifFalse: [ anEvaluationResult ].
	counter := counter + 1.
	node := self safe: [ mutant data ].
	record := Dictionary new.
	record
		at: 'id' put: project , '-' , counter printString;
		at: 'project' put: project;
		at: 'mode' put: mode;
		at: 'run_label' put: aString;
		at: 'outcome' put: outcome;
		at: 'refactoring' put: (self safe: [ mutant refactoring class name asString ]);
		at: 'operator' put: (self safe: [ mutant operator class name asString ]);
		at: 'strategy' put: (self safe: [ mutant strategy class name asString ]);
		at: 'class' put: (self safe: [ mutant originalMethod methodClass name asString ]);
		at: 'selector' put: (self safe: [ mutant originalMethod selector asString ]);
		at: 'method_source' put: (self safe: [ mutant originalMethod sourceCode asString ]);
		at: 'node_source' put: (self safe: [ node sourceCode asString ]);
		at: 'node_interval' put: (self safe: [ Array with: node start with: node stop ]);
		at: 'refactoring_description' put: (self safe: [ mutant refactoring printString ]);
		at: 'refactoring_expression' put: (self safe: [ self expressionOf: mutant refactoring ]);
		at: 'failed_applicability' put: (self describeConditions: (self safe: [ mutant failedApplicabilityPreconditions ]));
		at: 'failed_behavior_preserving' put: (self describeConditions: (self safe: [ mutant failedBehaviorPreservingPreconditions ]));
		at: 'changes' put: (self changesOf: (self safe: [ mutant refactoring ]));
		at: 'failing_tests' put: (outcome = 'tests_failed' ifTrue: [ self describeTests: anEvaluationResult ]);
		at: 'exception' put: (outcome = 'did_not_complete' ifTrue: [ self safe: [ anEvaluationResult exception printString ] ]).
	stream
		nextPutAll: (STONJSON toString: record);
		lf
]
