Class {
	#name : 'RefazzCandidateSamplerTest',
	#superclass : 'TestCase',
	#category : 'RefactoringTestExperiments-Sampling',
	#package : 'RefactoringTestExperiments',
	#tag : 'Sampling'
}

{ #category : 'helpers' }
RefazzCandidateSamplerTest >> makeCandidateWithStrategy: aStrategy data: aNode [
	^ RefactoringMutation new
		strategy: aStrategy;
		data: aNode;
		yourself
]

{ #category : 'tests' }
RefazzCandidateSamplerTest >> testAllCandidatesSamplerReturnsEverything [
	| sampler items |
	sampler := RefazzAllCandidatesSampler new.
	items := #(1 2 3 4 5).
	self assert: (sampler sampleCandidates: items) equals: items
]

{ #category : 'tests' }
RefazzCandidateSamplerTest >> testInvalidPercentageRaisesError [
	self should: [ RefazzStratifiedCandidateSampler percentage: -1 ] raise: Error.
	self should: [ RefazzStratifiedCandidateSampler percentage: 101 ] raise: Error.
	self should: [ RefazzRandomCandidateSampler rate: 1.5 ] raise: Error
]

{ #category : 'tests' }
RefazzCandidateSamplerTest >> testMethodLevelOperatorsOnlyConsiderMethodNode [
	| m |
	m := CogMethodZone >> #kosherYoungReferrers.
	self assert: (RenameMethodMutationOperator new candidateNodesFrom: m ast) size equals: 1.
	self assert: (AddArgumentMutationOperator new candidateNodesFrom: m ast) size equals: 1
]

{ #category : 'tests' }
RefazzCandidateSamplerTest >> testRandomSamplerRespectsPercentageAndSeed [
	| s1 s2 items o1 o2 |
	items := (1 to: 500) asArray.
	s1 := RefazzRandomCandidateSampler percentage: 10 seed: 7.
	s2 := RefazzRandomCandidateSampler percentage: 10 seed: 7.
	o1 := s1 sampleCandidates: items.
	o2 := s2 sampleCandidates: items.
	self assert: o1 equals: o2.
	self assert: (o1 size between: 25 and: 80)
]

{ #category : 'tests' }
RefazzCandidateSamplerTest >> testRenameArgOrTempDeduplicatesRepeatedVariableReferences [
	| m opDedup opAll |
	m := CogMethodZone >> #kosherYoungReferrers.
	opDedup := RenameArgumentOrTemporaryMutationOperator new
		classEnvironment: (RBClassEnvironment class: CogMethodZone);
		strategies: NameStrategy validVarNames;
		deduplicateNodes: true;
		yourself.
	opAll := RenameArgumentOrTemporaryMutationOperator new
		classEnvironment: (RBClassEnvironment class: CogMethodZone);
		strategies: NameStrategy validVarNames;
		deduplicateNodes: false;
		yourself.
	self assert: (opDedup candidateNodesFrom: m ast) size < (opAll candidateNodesFrom: m ast) size.
	self assert: (opDedup mutationsFor: m with: m ast) size < (opAll mutationsFor: m with: m ast) size.
	self assert: ((opDedup mutationsFor: m with: m ast) collect: [ :mut | mut data name ]) asSet
		equals: ((opAll mutationsFor: m with: m ast) collect: [ :mut | mut data name ]) asSet
]

{ #category : 'tests' }
RefazzCandidateSamplerTest >> testScriptInvalidInputSamplerConfiguration [
	| prev |
	prev := SlangRefactoringMutationTestingScripts invalidInputSamplingPercentage.
	[
		SlangRefactoringMutationTestingScripts invalidInputSamplingPercentage: nil.
		self assert: (SlangRefactoringMutationTestingScripts invalidInputCandidateSampler isKindOf: RefazzAllCandidatesSampler).
		SlangRefactoringMutationTestingScripts invalidInputSamplingPercentage: 15.
		self assert: (SlangRefactoringMutationTestingScripts invalidInputCandidateSampler isKindOf: RefazzStratifiedCandidateSampler).
		self assert: SlangRefactoringMutationTestingScripts invalidInputCandidateSampler samplingRate equals: 0.15 ]
		ensure: [ SlangRefactoringMutationTestingScripts invalidInputSamplingPercentage: prev ]
]

{ #category : 'tests' }
RefazzCandidateSamplerTest >> testStratifiedSamplerGuaranteesFloorAtZeroPercent [
	| sampler s1 s2 candidates sampled |
	sampler := RefazzStratifiedCandidateSampler percentage: 0 seed: 42.
	s1 := EmptyIntervalStrategy new.
	s2 := NegativeIntervalStrategy new.
	candidates := {
		self makeCandidateWithStrategy: s1 data: (OCVariableNode named: #a) .
		self makeCandidateWithStrategy: s1 data: (OCVariableNode named: #b) .
		self makeCandidateWithStrategy: s1 data: (OCLiteralValueNode value: 1) .
		self makeCandidateWithStrategy: s2 data: (OCVariableNode named: #a) .
		self makeCandidateWithStrategy: s2 data: (OCVariableNode named: #b) }.
	sampled := sampler sampleCandidates: candidates.
	self assert: sampled size equals: 3.
	self assert: sampler bucketCounts size equals: 3
]

{ #category : 'tests' }
RefazzCandidateSamplerTest >> testStratifiedSamplerIsDeterministicForSameSeed [
	| s1 s2 candidates out1 out2 |
	candidates := (1 to: 200) collect: [ :i |
		self
			makeCandidateWithStrategy: (i odd ifTrue: [ EmptyIntervalStrategy new ] ifFalse: [ NegativeIntervalStrategy new ])
			data: (OCVariableNode named: 'v', i printString) ].
	s1 := RefazzStratifiedCandidateSampler percentage: 10 seed: 99.
	s2 := RefazzStratifiedCandidateSampler percentage: 10 seed: 99.
	out1 := s1 sampleCandidates: candidates.
	out2 := s2 sampleCandidates: candidates.
	self assert: (out1 collect: [ :m | m data name ]) equals: (out2 collect: [ :m | m data name ]).
	self assert: (out1 size between: 8 and: 45)
]

{ #category : 'tests' }
RefazzCandidateSamplerTest >> testStratifiedSamplerTracksBucketsAcrossMultipleCalls [
	| sampler strategy total |
	sampler := RefazzStratifiedCandidateSampler percentage: 10 seed: 42.
	strategy := SameNameStrategy new.
	total := 0.
	200 timesRepeat: [
		| batch |
		batch := { self makeCandidateWithStrategy: strategy data: (OCMethodNode selector: #foo body: OCSequenceNode new) }.
		total := total + (sampler sampleCandidates: batch) size ].
	self assert: (total between: 8 and: 40)
]
