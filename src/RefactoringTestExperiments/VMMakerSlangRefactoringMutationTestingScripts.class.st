Class {
	#name : 'VMMakerSlangRefactoringMutationTestingScripts',
	#superclass : 'SlangRefactoringMutationTestingScripts',
	#category : 'RefactoringTestExperiments-Scripts',
	#package : 'RefactoringTestExperiments',
	#tag : 'Scripts'
}

{ #category : 'accessing' }
VMMakerSlangRefactoringMutationTestingScripts class >> classesToMutate [
	^ {
		VMStackPages .
		ComposedImageWriter .
		SurfacePlugin .
		CogMethodZone .
		SpurSegmentManager .
		SpurGenerationScavenger }
]

{ #category : 'accessing' }
VMMakerSlangRefactoringMutationTestingScripts class >> csvPrefix [
	^ 'VMMaker-Slang'
]

{ #category : 'accessing' }
VMMakerSlangRefactoringMutationTestingScripts class >> mutationPackageNames [
	^ { 'VMMaker' }
]
