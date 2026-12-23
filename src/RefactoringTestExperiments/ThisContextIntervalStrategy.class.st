Class {
	#name : 'ThisContextIntervalStrategy',
	#superclass : 'SourceIntervalStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
ThisContextIntervalStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
ThisContextIntervalStrategy >> forNode: aNode and: aModel [

	^ (aNode isMessage and: [ aNode receiver isVariable and: [ aNode receiver name = 'thisContext' ] ])
		ifTrue: [ aNode sourceInterval ]
		ifFalse: [ nil ]
]

{ #category : 'running' }
ThisContextIntervalStrategy >> intervalFor: aMutant [

	^ self forNode: aMutant data and: nil
]
