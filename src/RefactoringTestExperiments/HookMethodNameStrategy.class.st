Class {
	#name : 'HookMethodNameStrategy',
	#superclass : 'TargetSelectorMethodNameStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
HookMethodNameStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
HookMethodNameStrategy >> candidateSelectorsFor: aMethodNode [

	^ #( #initialize #hash #printString #displayString #size #isEmpty #notEmpty #value #name #yourself #postCopy #finalize
	     #= #printOn: #displayStringOn: #value: #at: #add: #remove: #includes: #do: #doesNotUnderstand: #respondsTo:
	     #at:put: #value:value: #inject:into: #at:ifAbsent: #value:value:value: )
]
