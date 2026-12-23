Class {
	#name : 'ReferencedGlobalNameStrategy',
	#superclass : 'VariableNameStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
ReferencedGlobalNameStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
ReferencedGlobalNameStrategy >> forNode: aNode and: aModel [

	^ (aNode methodNode allChildren select: [ :each | each isVariable and: [ each isGlobalVariable ] ])
		ifEmpty: [ nil ]
		ifNotEmpty: [ :globals | globals first name ]
]

{ #category : 'running' }
ReferencedGlobalNameStrategy >> tempNameFor: aMutant [

	^ self forNode: aMutant data and: nil
]
