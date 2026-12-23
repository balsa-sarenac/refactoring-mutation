Class {
	#name : 'ArgumentRenamingMethodNameStrategy',
	#superclass : 'MethodNameStrategy',
	#instVars : [
		'target'
	],
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
ArgumentRenamingMethodNameStrategy class >> isValidInput [

	^ true
]

{ #category : 'instance creation' }
ArgumentRenamingMethodNameStrategy class >> toInstanceVariable [

	^ self new target: #instanceVariable; yourself
]

{ #category : 'instance creation' }
ArgumentRenamingMethodNameStrategy class >> toTemporary [

	^ self new target: #temporary; yourself
]

{ #category : 'accessing' }
ArgumentRenamingMethodNameStrategy >> target: aSymbol [

	target := aSymbol
]

{ #category : 'running' }
ArgumentRenamingMethodNameStrategy >> newNameFor: anArgumentName in: aMethodNode index: anInteger [

	target = #instanceVariable ifTrue: [
		^ aMethodNode methodClass allInstVarNames ifEmpty: [ nil ] ifNotEmpty: [ :names | names first ] ].
	target = #temporary ifTrue: [
		^ aMethodNode temporaryNames ifEmpty: [ nil ] ifNotEmpty: [ :names | names first ] ].
	^ 'renamed' , anInteger printString
]

{ #category : 'running' }
ArgumentRenamingMethodNameStrategy >> argumentRenamesFor: aMutant [

	| node |
	node := aMutant data.
	^ node argumentNames asArray collectWithIndex: [ :each :index |
		(RBArgumentName name: each)
			newName: ((self newNameFor: each in: node index: index) ifNil: [ each ]);
			yourself ]
]

{ #category : 'running' }
ArgumentRenamingMethodNameStrategy >> forNode: aNode and: aModel [

	aNode numArgs = 0 ifTrue: [ ^ nil ].
	^ (aNode argumentNames anySatisfy: [ :each | (self newNameFor: each in: aNode index: 1) notNil ])
		ifTrue: [ #foo , aNode selector ]
		ifFalse: [ nil ]
]

{ #category : 'running' }
ArgumentRenamingMethodNameStrategy >> methodNameFor: aMutant [

	^ self forNode: aMutant data and: nil
]
