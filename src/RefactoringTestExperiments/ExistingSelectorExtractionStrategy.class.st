Class {
	#name : 'ExistingSelectorExtractionStrategy',
	#superclass : 'NodeSourceIntervalStrategy',
	#instVars : [
		'scope',
		'stride',
		'calls'
	],
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
ExistingSelectorExtractionStrategy class >> isValidInput [

	^ false
]

{ #category : 'instance creation' }
ExistingSelectorExtractionStrategy class >> inClass [

	^ self new scope: #class; stride: 10; yourself
]

{ #category : 'instance creation' }
ExistingSelectorExtractionStrategy class >> inSuperclass [

	^ self new scope: #superclass; stride: 10; yourself
]

{ #category : 'accessing' }
ExistingSelectorExtractionStrategy >> scope: aSymbol [

	scope := aSymbol
]

{ #category : 'running' }
ExistingSelectorExtractionStrategy >> candidateSelectorsFor: aMutant arity: anInteger [

	| method classes |
	method := aMutant originalMethod.
	classes := scope = #class
		ifTrue: [ { method methodClass } ]
		ifFalse: [ method methodClass allSuperclasses ].
	classes do: [ :each |
		(each selectors asSortedCollection
			detect: [ :selector | selector numArgs = anInteger and: [ selector ~= method selector and: [ (scope = #class or: [ (method methodClass includesSelector: selector) not ]) ] ] ]
			ifNone: [ nil ]) ifNotNil: [ :selector | ^ selector ] ].
	^ nil
]

{ #category : 'running' }
ExistingSelectorExtractionStrategy >> newSelectorFor: aMutant arguments: aCollection [

	^ (self candidateSelectorsFor: aMutant arity: aCollection size)
		ifNil: [ super newSelectorFor: aMutant arguments: aCollection ]
]

{ #category : 'accessing' }
ExistingSelectorExtractionStrategy >> stride: anInteger [

	stride := anInteger.
	calls := 0
]

{ #category : 'running' }
ExistingSelectorExtractionStrategy >> forNode: aNode and: aModel [

	stride ifNotNil: [
		calls := calls + 1.
		calls \\ stride = 0 ifFalse: [ ^ nil ] ].
	^ super forNode: aNode and: aModel
]
