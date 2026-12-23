Class {
	#name : 'InheritedInstanceVariableNameStrategy',
	#superclass : 'VariableNameStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
InheritedInstanceVariableNameStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
InheritedInstanceVariableNameStrategy >> forNode: aNode and: aModel [

	^ (aNode methodNode methodClass allInstVarNames copyWithoutAll: aNode methodNode methodClass instVarNames)
		ifEmpty: [ nil ]
		ifNotEmpty: [ :names | names first ]
]

{ #category : 'running' }
InheritedInstanceVariableNameStrategy >> tempNameFor: aMutant [

	^ self forNode: aMutant data and: nil
]
