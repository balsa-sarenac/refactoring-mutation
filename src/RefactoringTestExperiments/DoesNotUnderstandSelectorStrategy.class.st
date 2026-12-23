Class {
	#name : 'DoesNotUnderstandSelectorStrategy',
	#superclass : 'TargetSelectorMethodNameStrategy',
	#instVars : [
		'cache'
	],
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
DoesNotUnderstandSelectorStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
DoesNotUnderstandSelectorStrategy >> candidateSelectorsFor: aMethodNode [

	| cls handler candidates pick |
	cls := aMethodNode methodClass.
	handler := (cls lookupSelector: #doesNotUnderstand:) ifNil: [ ^ #(  ) ].
	({ Object . ProtoObject } includes: handler methodClass) ifTrue: [ ^ #(  ) ].
	candidates := (self dynamicSelectorsAround: cls) reject: [ :each | cls canUnderstand: each ].
	candidates ifEmpty: [ ^ #(  ) ].
	pick := aMethodNode selector hash \\ (candidates size min: 5) + 1.
	^ { candidates at: pick } , candidates
]

{ #category : 'running' }
DoesNotUnderstandSelectorStrategy >> dynamicSelectorsAround: aClass [

	cache ifNil: [ cache := Dictionary new ].
	^ cache at: aClass package name ifAbsentPut: [
		| sent implemented unary counts |
		sent := Bag new.
		implemented := Set new.
		(self projectPackagesOf: aClass) do: [ :package |
			package methods do: [ :method |
				sent addAll: method messages.
				implemented add: method selector ] ].
		unary := (sent sortedCounts collect: [ :each | each value ])
			select: [ :each | each isUnary and: [ (implemented includes: each) not ] ].
		unary := unary first: (unary size min: 200).
		counts := Dictionary new.
		unary do: [ :each | counts at: each put: (SystemNavigation default allImplementorsOf: each) size ].
		(unary asSortedCollection: [ :x :y | (counts at: x) <= (counts at: y) ]) asArray ]
]
