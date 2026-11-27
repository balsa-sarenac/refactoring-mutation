Class {
	#name : 'RefazzCandidateSampler',
	#superclass : 'Object',
	#category : 'RefactoringTestExperiments-Sampling',
	#package : 'RefactoringTestExperiments',
	#tag : 'Sampling'
}

{ #category : 'initialization' }
RefazzCandidateSampler >> reset [
	"Subclasses with per-run state override this."
]

{ #category : 'sampling' }
RefazzCandidateSampler >> sampleCandidates: aCollection [
	^ self subclassResponsibility
]
