Class {
	#name : 'SuperSendIntervalStrategy',
	#superclass : 'SourceIntervalStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
SuperSendIntervalStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
SuperSendIntervalStrategy >> forNode: aNode and: aModel [

	^ (aNode isMessage and: [ aNode isSuperSend ])
		ifTrue: [ aNode sourceInterval ]
		ifFalse: [ nil ]
]

{ #category : 'running' }
SuperSendIntervalStrategy >> intervalFor: aMutant [

	^ self forNode: aMutant data and: nil
]
