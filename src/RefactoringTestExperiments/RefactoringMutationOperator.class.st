Class {
	#name : 'RefactoringMutationOperator',
	#superclass : 'MTPredicateBasedMutantOperator',
	#instVars : [
		'classEnvironment',
		'strategies',
		'oracle',
		'candidateSampler',
		'deduplicateNodes'
	],
	#classInstVars : [
		'blackListClasses',
		'blackListMethodNames'
	],
	#category : 'RefactoringTestExperiments-Core',
	#package : 'RefactoringTestExperiments',
	#tag : 'Core'
}

{ #category : 'black list' }
RefactoringMutationOperator class >> blackListClasses [

	^ blackListClasses ifNil: [ blackListClasses := { Object . Collection withAllSubclasses . Boolean withAllSubclasses . DateAndTime withAllSubclasses . SystemVersion } flattened ]
	
]

{ #category : 'black list' }
RefactoringMutationOperator class >> blackListMethodNames [

	^ blackListMethodNames ifNil: [ 
		blackListMethodNames := self blackListClasses flatCollectAsSet: 
			[ :cls |  cls selectors , cls class selectors ] ]
]

{ #category : 'testing' }
RefactoringMutationOperator class >> isAbstract [

	^ self == RefactoringMutationOperator
]

{ #category : 'class initialization' }
RefactoringMutationOperator class >> reset [
	<script>
	blackListClasses := nil.
	blackListMethodNames := nil
]

{ #category : 'private' }
RefactoringMutationOperator >> affectedNodesFor: aParseTree [

	^ self subclassResponsibility 
]

{ #category : 'instance creation' }
RefactoringMutationOperator >> appliesToNode: aMutant [
	| aNode refactoring |
	aNode := aMutant data.
	(aNode methodNode compiledMethod origin isKindOf: TraitedMetaclass)
		ifTrue: [ ^ false ].
	(aNode methodNode compiledMethod origin isKindOf: TraitedClass class)
		ifTrue: [ ^ false ].
	(aNode methodNode compiledMethod origin isKindOf: TraitedClass)
		ifTrue: [ ^ false ].
	aNode methodNode compiledMethod origin isTrait ifTrue: [ ^ false ].

	refactoring := self createRefactoringWith: aMutant.
	refactoring ifNil: [ ^ false ]. "if we cannot create refactoring given node is not applicable"
	aMutant refactoring: refactoring.
	^ true
]

{ #category : 'instance creation' }
RefactoringMutationOperator >> applyMutation: aMutation [

	| executionBlock |
	executionBlock := [
		| failing |
		aMutation refactoring prepareForExecution.
		aMutation shouldCheckApplicability ifTrue: [
			failing := aMutation refactoring failedApplicabilityPreconditions.
			aMutation failedApplicabilityPreconditions: failing.
			failing ifNotEmpty: [ RBRefactoringError signal ].
			aMutation shouldCheckBehaviorPreserving ifTrue: [
				failing := aMutation refactoring failedBreakingChangePreconditions.
				aMutation failedBehaviorPreservingPreconditions: failing.
				failing ifNotEmpty: [ RBRefactoringWarning signal ] ] ].
		aMutation refactoring privateTransform.
		aMutation refactoring performChanges ].
	(aMutation shouldCheckBehaviorPreserving not or: [
		 aMutation shouldCheckApplicability not ])
		ifTrue: [ executionBlock on: RBRefactoringWarning do: [ :w | w resume ] ]
		ifFalse: executionBlock
]

{ #category : 'testing' }
RefactoringMutationOperator >> canRefactor: aMutation [

	aMutation refactoring ifNil: [ ^ false ]. "if we cannot create refactoring given node is not applicable"
	[
		| failing |
		aMutation refactoring prepareForExecution.
		aMutation shouldCheckApplicability ifTrue: [
				failing := aMutation refactoring failedApplicabilityPreconditions.
				aMutation failedApplicabilityPreconditions: failing.
				failing ifNotEmpty: [ ^ false ] ] ]
		on: RBRefactoringError, Exception
		do: [ ^ false ].
	[
		| failing |
		aMutation shouldCheckBehaviorPreserving ifTrue: [
				failing := aMutation refactoring failedBreakingChangePreconditions.
				aMutation failedBehaviorPreservingPreconditions: failing.
				failing ifNotEmpty: [ ^ false ] ] ]
		on: RBRefactoringWarning
		do: [ ^ false ].
	^ true
]

{ #category : 'mutant generation' }
RefactoringMutationOperator >> candidateNodesFrom: aParseTree [
	^ aParseTree allChildren copyWithFirst: aParseTree
]

{ #category : 'accessing' }
RefactoringMutationOperator >> candidateSampler [
	^ candidateSampler ifNil: [ candidateSampler := RefazzAllCandidatesSampler new ]
]

{ #category : 'accessing' }
RefactoringMutationOperator >> candidateSampler: aSampler [
	candidateSampler := aSampler
]

{ #category : 'mutant generation' }
RefactoringMutationOperator >> cartesianProductForInputs: inputs [
	"I return cartesian product for given inputs. Look at the example bellow."

	"RenameClassMutationOperator new cartesianProductForInputs: ({OrderedCollection new add: (#a -> 1); yourself . OrderedCollection new add: (#b -> 'r'); add: (#b -> 's'); yourself}) >>> {{#a->1. #b->'r'}. {#a->1. #b->'s'}}"

	| arrayOfArray n p cartesianProduct |
	arrayOfArray := inputs.
	n := arrayOfArray size.
	p := arrayOfArray
		     inject: 1
		     into: [ :product :array | product * array size ].
	cartesianProduct := (Array new: p) collect: [ :i | Array new: n ].
	1 to: p do: [ :iSol |
		| packetIndex |
		packetIndex := iSol - 1.
		n to: 1 by: -1 do: [ :iVar |
			| ni valuesOfIVar |
			ni := (valuesOfIVar := arrayOfArray at: iVar) size.
			(cartesianProduct at: iSol)
				at: iVar
				put: (valuesOfIVar at: packetIndex \\ ni + 1).
			packetIndex := packetIndex // ni ] ].
	^ cartesianProduct
]

{ #category : 'accessing' }
RefactoringMutationOperator >> classEnvironment: aRBEnvironment [

	classEnvironment := aRBEnvironment 
]

{ #category : 'mutant generation' }
RefactoringMutationOperator >> createRefactoringWith: aMutation [

	^ self subclassResponsibility 
]

{ #category : 'accessing' }
RefactoringMutationOperator >> deduplicateNodes [
	^ deduplicateNodes ifNil: [ deduplicateNodes := true ]
]

{ #category : 'accessing' }
RefactoringMutationOperator >> deduplicateNodes: aBoolean [
	deduplicateNodes := aBoolean
]

{ #category : 'mutant generation' }
RefactoringMutationOperator >> deduplicateVariableNodes: aNodeCollection [
	| seen result |
	seen := Set new.
	result := OrderedCollection new.
	aNodeCollection do: [ :aNode |
		| key |
		key := aNode variable ifNil: [ aNode name ].
		(seen includes: key) ifFalse: [
			seen add: key.
			result add: aNode ] ].
	^ result
]

{ #category : 'private' }
RefactoringMutationOperator >> getInputsForNode: affectedNode [
	"Given a node I return a list of dictionaries where each dictionary contains required inputs for the refactoring."

	| model inputs applicableStrategies |
	model := classEnvironment 
		ifNil: [ RBNamespace new ]
		ifNotNil: [ RBNamespace onEnvironment: classEnvironment ].
	applicableStrategies := strategies flattened select: [ :strategy | strategy appliesToNode: affectedNode ].
	inputs := applicableStrategies collect: [ :strategy |
		strategy -> (strategy forNode: affectedNode and: model)
	].
	"inputs := inputs select: [ :assoc | assoc value isNotNil ]."
	"inputs := inputs collect: [ :assoc | assoc key key -> assoc ]."
	"inputs := (inputs groupedBy: [ :assoc | assoc key key ]) values."
	"inputs := self cartesianProductForInputs: inputs."
	"inputs := inputs collect: [ :input | Dictionary newFrom: input  ]."
	^ inputs
]

{ #category : 'initialization' }
RefactoringMutationOperator >> initialize [
	super initialize.
	deduplicateNodes := true.
	candidateSampler := RefazzAllCandidatesSampler new
]

{ #category : 'mutant generation' }
RefactoringMutationOperator >> mutationsFor: aCompiledMethod with: aParseTree [

	| nodes candidates mutants |
	((aCompiledMethod hasPragmaNamed: #ignoreForMutations) or: [
		 aCompiledMethod hasPragmaNamed: #ignoreForCoverage ]) ifTrue: [
		^ #(  ) ].

	nodes := self candidateNodesFrom: aParseTree.
	candidates := (nodes collectWithIndex: [ :aNode :index |
		strategies collect: [ :strategy |
			(RefactoringMutation
				for: aCompiledMethod
				using: self
				nodeNumber: index
				ofClass: aCompiledMethod methodClass
				withData: aNode
				strategy: strategy)
				oracle: oracle;
				yourself ] ]) flattened.
	candidates := self candidateSampler sampleCandidates: candidates.
	mutants := candidates select: [ :mutant |
		(self appliesToNode: mutant) and: [ mutant refactoring isNotNil ] ].
	mutants := mutants select: [ :mutant |
		self canRefactor: mutant ].
	^ mutants
]

{ #category : 'accessing' }
RefactoringMutationOperator >> oracle [
	^ oracle
]

{ #category : 'accessing' }
RefactoringMutationOperator >> oracle: anOracle [
	oracle := anOracle
]

{ #category : 'accessing' }
RefactoringMutationOperator >> samplePercentage: aNumber [
	candidateSampler := RefazzStratifiedCandidateSampler percentage: aNumber
]

{ #category : 'accessing' }
RefactoringMutationOperator >> samplePercentage: aNumber seed: anInteger [
	candidateSampler := RefazzStratifiedCandidateSampler percentage: aNumber seed: anInteger
]

{ #category : 'accessing' }
RefactoringMutationOperator >> strategies: strategiesList [

	strategies := strategiesList
]
