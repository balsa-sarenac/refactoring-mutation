Class {
	#name : 'MethodNameStrategy',
	#superclass : 'Object',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'as yet unclassified' }
MethodNameStrategy class >> invalidAddArgMethodNames [

	^ { 
		SameNameStrategy new .
		SuperClassAdditionalArgMethodNameStrategy new.
		SwapMethodArgumentsStrategy new.
		UniqueMethodNameStrategy new.
		HookMethodNameStrategy withAdditionalArgument.
		UnimplementedSentSelectorStrategy withAdditionalArgument.
		PolymorphicSelectorStrategy withAdditionalArgument.
		DoesNotUnderstandSelectorStrategy withAdditionalArgument.
	 } , InitializerArgumentStrategy invalidInitializers
]

{ #category : 'as yet unclassified' }
MethodNameStrategy class >> invalidRenameMethodNames [

	^ { 
		MethodNameAdditionalArgumentStrategy new.
		MethodNameDifferentArityStrategy new.
		SameNameStrategy new.
		SuperClassMethodNameStrategy new.
		SubclassMethodNameStrategy new.
		SwapMethodArgumentsStrategy new.
		HookMethodNameStrategy new.
		UnimplementedSentSelectorStrategy new.
		PolymorphicSelectorStrategy new.
		DoesNotUnderstandSelectorStrategy new.
		ArgumentRenamingMethodNameStrategy toInstanceVariable.
		ArgumentRenamingMethodNameStrategy toTemporary.
	}
]

{ #category : 'as yet unclassified' }
MethodNameStrategy class >> validAddArgMethodNames [

	^ { MethodNameAdditionalArgumentStrategy new }
]

{ #category : 'as yet unclassified' }
MethodNameStrategy class >> validRenameMethodNames [

	^ { UniqueMethodNameStrategy new . ArgumentRenamingMethodNameStrategy new }
]

{ #category : 'applying' }
MethodNameStrategy >> appliesToNode: aNode [

	^ aNode isMethod
]

{ #category : 'accessing' }
MethodNameStrategy >> key [

	^ #methodName
]

{ #category : 'as yet unclassified' }
MethodNameStrategy >> permutationsFor: aMutant [

	| keywords |
	keywords := aMutant data selector count: [ :c | c = $: ].
	^ 1 to: keywords
]

{ #category : 'running' }
MethodNameStrategy >> argumentRenamesFor: aMutant [

	^ #(  )
]

{ #category : 'running' }
MethodNameStrategy >> newArgumentsFor: aMutant [

	^ { RBArgumentName name: 'aFoo' value: 'nil' }
]
