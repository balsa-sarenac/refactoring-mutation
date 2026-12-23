Class {
	#name : 'NonLocalReturnBlockIntervalStrategy',
	#superclass : 'SourceIntervalStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
NonLocalReturnBlockIntervalStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
NonLocalReturnBlockIntervalStrategy >> forNode: aNode and: aModel [

	^ (aNode isSequence and: [ aNode parent notNil and: [ aNode parent isBlock and: [ aNode statements anySatisfy: [ :each | each isReturn ] ] ] ])
		ifTrue: [ aNode sourceInterval ]
		ifFalse: [ nil ]
]

{ #category : 'running' }
NonLocalReturnBlockIntervalStrategy >> intervalFor: aMutant [

	^ self forNode: aMutant data and: nil
]
