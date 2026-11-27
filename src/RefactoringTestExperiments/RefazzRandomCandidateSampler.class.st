Class {
	#name : 'RefazzRandomCandidateSampler',
	#superclass : 'RefazzCandidateSampler',
	#instVars : [
		'samplingRate',
		'seed',
		'random'
	],
	#category : 'RefactoringTestExperiments-Sampling',
	#package : 'RefactoringTestExperiments',
	#tag : 'Sampling'
}

{ #category : 'defaults' }
RefazzRandomCandidateSampler class >> defaultSeed [
	^ 42
]

{ #category : 'instance creation' }
RefazzRandomCandidateSampler class >> percentage: aNumber [
	^ self percentage: aNumber seed: self defaultSeed
]

{ #category : 'instance creation' }
RefazzRandomCandidateSampler class >> percentage: aNumber seed: anInteger [
	(aNumber < 0 or: [ aNumber > 100 ]) ifTrue: [
		Error signal: 'Sampling percentage must be between 0 and 100' ].
	^ self rate: aNumber / 100.0 seed: anInteger
]

{ #category : 'instance creation' }
RefazzRandomCandidateSampler class >> rate: aFloat [
	^ self rate: aFloat seed: self defaultSeed
]

{ #category : 'instance creation' }
RefazzRandomCandidateSampler class >> rate: aFloat seed: anInteger [
	(aFloat < 0.0 or: [ aFloat > 1.0 ]) ifTrue: [
		Error signal: 'Sampling rate must be between 0.0 and 1.0' ].
	^ self new
		samplingRate: aFloat asFloat;
		seed: anInteger;
		reset;
		yourself
]

{ #category : 'initialization' }
RefazzRandomCandidateSampler >> initialize [
	super initialize.
	samplingRate := 1.0.
	seed := self class defaultSeed.
	self reset
]

{ #category : 'initialization' }
RefazzRandomCandidateSampler >> reset [
	random := Random seed: seed
]

{ #category : 'sampling' }
RefazzRandomCandidateSampler >> sampleCandidates: aCollection [
	samplingRate >= 1.0 ifTrue: [ ^ aCollection ].
	samplingRate <= 0.0 ifTrue: [ ^ #() ].
	^ aCollection select: [ :each | random next < samplingRate ]
]

{ #category : 'accessing' }
RefazzRandomCandidateSampler >> samplingRate [
	^ samplingRate
]

{ #category : 'accessing' }
RefazzRandomCandidateSampler >> samplingRate: aFloat [
	samplingRate := aFloat
]

{ #category : 'accessing' }
RefazzRandomCandidateSampler >> seed [
	^ seed
]

{ #category : 'accessing' }
RefazzRandomCandidateSampler >> seed: anInteger [
	seed := anInteger
]
