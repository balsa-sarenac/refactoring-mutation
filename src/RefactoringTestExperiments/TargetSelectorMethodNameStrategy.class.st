Class {
	#name : 'TargetSelectorMethodNameStrategy',
	#superclass : 'MethodNameStrategy',
	#instVars : [
		'additionalArguments'
	],
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
TargetSelectorMethodNameStrategy class >> isValidInput [

	^ false
]

{ #category : 'instance creation' }
TargetSelectorMethodNameStrategy class >> withAdditionalArgument [

	^ self new additionalArguments: 1; yourself
]

{ #category : 'accessing' }
TargetSelectorMethodNameStrategy >> additionalArguments: anInteger [

	additionalArguments := anInteger
]

{ #category : 'initialization' }
TargetSelectorMethodNameStrategy >> initialize [

	super initialize.
	additionalArguments := 0
]

{ #category : 'running' }
TargetSelectorMethodNameStrategy >> candidateSelectorsFor: aMethodNode [

	^ self subclassResponsibility
]

{ #category : 'running' }
TargetSelectorMethodNameStrategy >> selectorFor: aMethodNode [

	| arity |
	arity := aMethodNode numArgs + additionalArguments.
	^ (self candidateSelectorsFor: aMethodNode)
		detect: [ :each | each numArgs = arity and: [ each ~= aMethodNode selector and: [ (aMethodNode methodClass includesSelector: each) not and: [ (self isReservedFor: aMethodNode methodClass selector: each) not ] ] ] ]
		ifNone: [ nil ]
]

{ #category : 'running' }
TargetSelectorMethodNameStrategy >> isReservedFor: aClass selector: aSelector [

	(#( #= #hash #== #class #name ) includes: aSelector) ifTrue: [ ^ true ].
	^ aClass isMeta and: [ #( #printOn: #printString #new #basicNew #value ) includes: aSelector ]
]

{ #category : 'running' }
TargetSelectorMethodNameStrategy >> forNode: aNode and: aModel [

	^ self selectorFor: aNode
]

{ #category : 'running' }
TargetSelectorMethodNameStrategy >> methodNameFor: aMutant [

	^ self selectorFor: aMutant data
]

{ #category : 'running' }
TargetSelectorMethodNameStrategy >> permutationsFor: aMutant [

	additionalArguments = 0 ifTrue: [ ^ super permutationsFor: aMutant ].
	^ (super permutationsFor: aMutant) asArray , ((1 to: additionalArguments) collect: [ :each | each negated ])
]

{ #category : 'running' }
TargetSelectorMethodNameStrategy >> projectPackagesOf: aClass [

	| prefix |
	prefix := aClass package name copyUpTo: $-.
	^ PackageOrganizer default packages select: [ :each | (each name copyUpTo: $-) = prefix ]
]
