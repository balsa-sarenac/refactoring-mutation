Class {
	#name : 'UnimplementedSentSelectorStrategy',
	#superclass : 'TargetSelectorMethodNameStrategy',
	#instVars : [
		'cache'
	],
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
UnimplementedSentSelectorStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
UnimplementedSentSelectorStrategy >> candidateSelectorsFor: aMethodNode [

	^ self unimplementedSelectorsAround: aMethodNode methodClass
]

{ #category : 'running' }
UnimplementedSentSelectorStrategy >> unimplementedSelectorsAround: aClass [

	cache ifNil: [ cache := Dictionary new ].
	^ cache at: aClass package name ifAbsentPut: [
		| sent implemented |
		sent := Bag new.
		(self projectPackagesOf: aClass) do: [ :package |
			package methods do: [ :method | sent addAll: method messages ] ].
		implemented := Set new.
		Smalltalk allClassesAndTraits do: [ :each |
			implemented addAll: each selectors; addAll: each classSide selectors ].
		(sent sortedCounts collect: [ :each | each value ]) reject: [ :each | implemented includes: each ] ]
]
