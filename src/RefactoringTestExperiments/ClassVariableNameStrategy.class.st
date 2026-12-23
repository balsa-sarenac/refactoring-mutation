Class {
	#name : 'ClassVariableNameStrategy',
	#superclass : 'VariableNameStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
ClassVariableNameStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
ClassVariableNameStrategy >> forNode: aNode and: aModel [

	^ aNode methodNode methodClass instanceSide allClassVarNames
		ifEmpty: [ nil ]
		ifNotEmpty: [ :names | names asSortedCollection first asString ]
]

{ #category : 'running' }
ClassVariableNameStrategy >> tempNameFor: aMutant [

	^ self forNode: aMutant data and: nil
]
