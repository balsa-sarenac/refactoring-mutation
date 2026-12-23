Class {
	#name : 'CascadedMessageIntervalStrategy',
	#superclass : 'SourceIntervalStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
CascadedMessageIntervalStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
CascadedMessageIntervalStrategy >> forNode: aNode and: aModel [

	^ (aNode isMessage and: [ aNode parent notNil and: [ aNode parent isCascade ] ])
		ifTrue: [ aNode sourceInterval ]
		ifFalse: [ nil ]
]

{ #category : 'running' }
CascadedMessageIntervalStrategy >> intervalFor: aMutant [

	^ self forNode: aMutant data and: nil
]
