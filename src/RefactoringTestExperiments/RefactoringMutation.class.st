"
I am a mutation specifically designed for testing refactorings.
My `install` method will apply the refactoring on the system, and my `uninstall` will undo it.
I keep the undo changes myself instead of asking the refactoring change manager, because the manager forgets them whenever code changes outside a refactoring, for example when a test compiles a method or a deprecated class name is rewritten. The mutant would then stay installed.
In addition, I have `shouldApplyPreconditions` flag which you can use to tell me wether I should check preconditions when executing.
This flag is used when you want to test if refactoring preconditions are overrly strong or to find preconditions that don't exist by executing the refactoring even though refactoring itself can say that you should not do it.
"
Class {
	#name : 'RefactoringMutation',
	#superclass : 'MTMethodMutation',
	#instVars : [
		'shouldApplyPreconditions',
		'inputs',
		'refactoring',
		'shouldCheckApplicability',
		'shouldCheckBehaviorPreserving',
		'failedApplicabilityPreconditions',
		'failedBehaviorPreservingPreconditions',
		'strategy',
		'undoChanges'
	],
	#category : 'RefactoringTestExperiments-Core',
	#package : 'RefactoringTestExperiments',
	#tag : 'Core'
}

{ #category : 'as yet unclassified' }
RefactoringMutation class >> for: aCompiledMethod using: anOperator nodeNumber: anInteger ofClass: aClass withData: aNode inputs: aCollection [

	^ (self
		  for: aCompiledMethod
		  using: anOperator
		  nodeNumber: anInteger
		  ofClass: aClass
		  withData: aNode)
		  inputs: aCollection;
		  yourself
]

{ #category : 'instance creation' }
RefactoringMutation class >> for: aCompiledMethod using: anOperator nodeNumber: anInteger ofClass: aClass withData: aNode strategy: aStrategy [ 

	^ (self
		  for: aCompiledMethod
		  using: anOperator
		  nodeNumber: anInteger
		  ofClass: aClass
		  withData: aNode)
		  strategy: aStrategy;
		  yourself
]

{ #category : 'accessing' }
RefactoringMutation >> appliesToNode [

	^ strategy appliesToNode: data
]

{ #category : 'installing' }
RefactoringMutation >> doNotApplyPreconditions [

	shouldApplyPreconditions := false
]

{ #category : 'accessing' }
RefactoringMutation >> doNotCheckApplicability [

	shouldCheckApplicability := false
]

{ #category : 'accessing' }
RefactoringMutation >> doNotCheckBehaviorPreserving [

	shouldCheckBehaviorPreserving := false
]

{ #category : 'accessing' }
RefactoringMutation >> failedApplicabilityPreconditions [

	^ failedApplicabilityPreconditions
]

{ #category : 'accessing' }
RefactoringMutation >> failedApplicabilityPreconditions: conditions [

	failedApplicabilityPreconditions := conditions
]

{ #category : 'accessing' }
RefactoringMutation >> failedBehaviorPreservingPreconditions [

	^ failedBehaviorPreservingPreconditions
]

{ #category : 'accessing' }
RefactoringMutation >> failedBehaviorPreservingPreconditions: conditions [

	failedBehaviorPreservingPreconditions := conditions
]

{ #category : 'installing' }
RefactoringMutation >> initialize [

	super initialize.
	shouldApplyPreconditions := true.
	shouldCheckApplicability := true.
	shouldCheckBehaviorPreserving := true.
]

{ #category : 'as yet unclassified' }
RefactoringMutation >> inputFor: aSymbol [ 

	inputs key key = aSymbol ifTrue: [ ^ inputs value ].
	^ nil
]

{ #category : 'accessing' }
RefactoringMutation >> inputs [
	^ inputs
]

{ #category : 'accessing' }
RefactoringMutation >> inputs: aDictionary [

	inputs := aDictionary
]

{ #category : 'installing' }
RefactoringMutation >> install [

	operator applyMutation: self
]

{ #category : 'installing' }
RefactoringMutation >> performRefactoringChanges [
	"Keep each undo as soon as its change is done, so that uninstall also cleans up after a change that fails halfway"

	undoChanges := OrderedCollection new.
	refactoring changes changes do: [ :change |
		(change isKindOf: ReRenameClassChange)
			ifTrue: [ self performClassRename: change ]
			ifFalse: [ undoChanges addFirst: change execute ] ]
]

{ #category : 'installing' }
RefactoringMutation >> performClassRename: aChange [
	"A class rename answers its undo only once every reference is updated. Prepare one beforehand, for a rename that fails after the class already has its new name"

	| class undo |
	class := aChange changeClass.
	undo := aChange copy
		        changes: (aChange changes collect: [ :each | each asUndoOperation ]) reversed;
		        rename: aChange newName to: aChange oldName;
		        yourself.
	[ undoChanges addFirst: aChange execute ] ifCurtailed: [
		class name = aChange newName asSymbol ifTrue: [ undoChanges addFirst: undo ] ]
]

{ #category : 'accessing' }
RefactoringMutation >> refactoring [

	^ refactoring
]

{ #category : 'accessing' }
RefactoringMutation >> refactoring: aRefactoring [

	refactoring := aRefactoring 
]

{ #category : 'accessing' }
RefactoringMutation >> shouldApplyPreconditions [

	^ shouldApplyPreconditions
]

{ #category : 'accessing' }
RefactoringMutation >> shouldCheckApplicability [

	^ shouldCheckApplicability
]

{ #category : 'accessing' }
RefactoringMutation >> shouldCheckBehaviorPreserving [

	^ shouldCheckBehaviorPreserving
]

{ #category : 'accessing' }
RefactoringMutation >> strategy [ 
	^ strategy
]

{ #category : 'accessing' }
RefactoringMutation >> strategy: aStrategy [ 
	strategy := aStrategy
]

{ #category : 'installing' }
RefactoringMutation >> uninstall [

	undoChanges ifNil: [ ^ self ].
	undoChanges do: [ :change | change execute ].
	undoChanges := nil
]
