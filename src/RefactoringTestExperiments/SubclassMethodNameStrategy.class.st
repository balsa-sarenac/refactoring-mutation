"
I rename a method to a selector that a subclass already defines and that the method's class does not understand. After such a rename, instances of that subclass answer the renamed message with their own, unrelated method.

I skip a subclass that also implements the renamed selector: the engine renames that implementor too, and its precondition then reports the clash.
"
Class {
	#name : 'SubclassMethodNameStrategy',
	#superclass : 'TargetSelectorMethodNameStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
SubclassMethodNameStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
SubclassMethodNameStrategy >> candidateSelectorsFor: aMethodNode [

	| class candidates |
	class := aMethodNode methodClass.
	candidates := Set new.
	class allSubclasses do: [ :subclass |
		(subclass includesSelector: aMethodNode selector) ifFalse: [
			candidates addAll: (subclass selectors reject: [ :each | class canUnderstand: each ]) ] ].
	^ candidates asArray sort
]
