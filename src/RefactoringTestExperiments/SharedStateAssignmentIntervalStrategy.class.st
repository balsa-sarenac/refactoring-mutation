Class {
	#name : 'SharedStateAssignmentIntervalStrategy',
	#superclass : 'SourceIntervalStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
SharedStateAssignmentIntervalStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
SharedStateAssignmentIntervalStrategy >> forNode: aNode and: aModel [

	^ (aNode isAssignment and: [ (aNode methodNode methodClass allInstVarNames includes: aNode variable name) or: [ aNode methodNode methodClass instanceSide allClassVarNames includes: aNode variable name asSymbol ] ])
		ifTrue: [ aNode sourceInterval ]
		ifFalse: [ nil ]
]

{ #category : 'running' }
SharedStateAssignmentIntervalStrategy >> intervalFor: aMutant [

	^ self forNode: aMutant data and: nil
]
