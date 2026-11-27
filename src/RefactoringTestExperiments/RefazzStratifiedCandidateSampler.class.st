Class {
	#name : 'RefazzStratifiedCandidateSampler',
	#superclass : 'RefazzRandomCandidateSampler',
	#instVars : [
		'minPerBucket',
		'bucketCounts'
	],
	#category : 'RefactoringTestExperiments-Sampling',
	#package : 'RefactoringTestExperiments',
	#tag : 'Sampling'
}

{ #category : 'accessing' }
RefazzStratifiedCandidateSampler >> bucketCounts [
	^ bucketCounts
]

{ #category : 'sampling' }
RefazzStratifiedCandidateSampler >> bucketKeyFor: aCandidate [
	^ { aCandidate strategy class . aCandidate data class }
]

{ #category : 'initialization' }
RefazzStratifiedCandidateSampler >> initialize [
	minPerBucket := 1.
	super initialize
]

{ #category : 'accessing' }
RefazzStratifiedCandidateSampler >> minPerBucket [
	^ minPerBucket ifNil: [ minPerBucket := 1 ]
]

{ #category : 'accessing' }
RefazzStratifiedCandidateSampler >> minPerBucket: anInteger [
	minPerBucket := anInteger
]

{ #category : 'initialization' }
RefazzStratifiedCandidateSampler >> reset [
	super reset.
	bucketCounts := Dictionary new
]

{ #category : 'sampling' }
RefazzStratifiedCandidateSampler >> sampleCandidates: aCollection [
	| selected floor |
	samplingRate >= 1.0 ifTrue: [ ^ aCollection ].
	floor := self minPerBucket.
	selected := OrderedCollection new.
	aCollection do: [ :candidate |
		| bucket count |
		bucket := self bucketKeyFor: candidate.
		count := bucketCounts at: bucket ifAbsent: [ 0 ].
		(count < floor or: [ random next < samplingRate ]) ifTrue: [
			bucketCounts at: bucket put: count + 1.
			selected add: candidate ] ].
	^ selected
]
