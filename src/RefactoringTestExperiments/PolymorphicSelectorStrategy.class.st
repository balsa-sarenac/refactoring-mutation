Class {
	#name : 'PolymorphicSelectorStrategy',
	#superclass : 'TargetSelectorMethodNameStrategy',
	#instVars : [
		'cache'
	],
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
PolymorphicSelectorStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
PolymorphicSelectorStrategy >> candidateSelectorsFor: aMethodNode [

	^ (self implementedSelectorsAround: aMethodNode methodClass) sortedCounts collect: [ :each | each value ]
]

{ #category : 'running' }
PolymorphicSelectorStrategy >> implementedSelectorsAround: aClass [

	cache ifNil: [ cache := Dictionary new ].
	^ cache at: aClass package name ifAbsentPut: [
		| implemented |
		implemented := Bag new.
		(self projectPackagesOf: aClass) do: [ :package |
			package methods do: [ :method | implemented add: method selector ] ].
		implemented ]
]
