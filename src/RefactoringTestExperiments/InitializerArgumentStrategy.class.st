Class {
	#name : 'InitializerArgumentStrategy',
	#superclass : 'MethodNameStrategy',
	#instVars : [
		'argumentName',
		'initializer'
	],
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
InitializerArgumentStrategy class >> isValidInput [

	^ false
]

{ #category : 'instance creation' }
InitializerArgumentStrategy class >> argumentName: aNameOrSymbol initializer: aStringOrSymbol [

	^ self new argumentName: aNameOrSymbol initializer: aStringOrSymbol; yourself
]

{ #category : 'instance creation' }
InitializerArgumentStrategy class >> invalidInitializers [

	^ {
		self argumentName: 'aFoo' initializer: '^ nil'.
		self argumentName: 'aFoo' initializer: '1. 2'.
		self argumentName: 'aFoo' initializer: 'nil +'.
		self argumentName: 'aFoo' initializer: 'undeclaredFoo'.
		self argumentName: 'aFoo' initializer: 'thisContext'.
		self argumentName: 'aFoo' initializer: 'self'.
		self argumentName: 'aFoo' initializer: #instanceVariable.
		self argumentName: #instanceVariable initializer: 'nil'.
		self argumentName: #temporary initializer: 'nil' }
]

{ #category : 'accessing' }
InitializerArgumentStrategy >> argumentName: aNameOrSymbol initializer: aStringOrSymbol [

	argumentName := aNameOrSymbol.
	initializer := aStringOrSymbol
]

{ #category : 'running' }
InitializerArgumentStrategy >> resolve: aStringOrSymbol in: aMethodNode [

	aStringOrSymbol = #instanceVariable ifTrue: [
		^ aMethodNode methodClass allInstVarNames ifEmpty: [ nil ] ifNotEmpty: [ :names | names first ] ].
	aStringOrSymbol = #temporary ifTrue: [
		^ aMethodNode temporaryNames ifEmpty: [ nil ] ifNotEmpty: [ :names | names first ] ].
	^ aStringOrSymbol
]

{ #category : 'running' }
InitializerArgumentStrategy >> newArgumentsFor: aMutant [

	^ { RBArgumentName
		name: (self resolve: argumentName in: aMutant data)
		value: (self resolve: initializer in: aMutant data) }
]

{ #category : 'running' }
InitializerArgumentStrategy >> forNode: aNode and: aModel [

	(self resolve: argumentName in: aNode) ifNil: [ ^ nil ].
	(self resolve: initializer in: aNode) ifNil: [ ^ nil ].
	^ aNode selector , #foo:
]

{ #category : 'running' }
InitializerArgumentStrategy >> methodNameFor: aMutant [

	^ self forNode: aMutant data and: nil
]

{ #category : 'running' }
InitializerArgumentStrategy >> permutationsFor: aMutant [

	^ (super permutationsFor: aMutant) asArray , #(-1)
]
