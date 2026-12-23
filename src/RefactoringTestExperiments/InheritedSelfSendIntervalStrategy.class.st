Class {
	#name : 'InheritedSelfSendIntervalStrategy',
	#superclass : 'SourceIntervalStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
InheritedSelfSendIntervalStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
InheritedSelfSendIntervalStrategy >> forNode: aNode and: aModel [

	^ (aNode isMessage and: [ aNode isSelfSend and: [ (aNode methodNode methodClass includesSelector: aNode selector) not and: [ aNode methodNode methodClass canUnderstand: aNode selector ] ] ])
		ifTrue: [ aNode sourceInterval ]
		ifFalse: [ nil ]
]

{ #category : 'running' }
InheritedSelfSendIntervalStrategy >> intervalFor: aMutant [

	^ self forNode: aMutant data and: nil
]
