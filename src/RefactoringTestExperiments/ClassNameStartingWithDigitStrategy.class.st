Class {
	#name : 'ClassNameStartingWithDigitStrategy',
	#superclass : 'ClassNameStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
ClassNameStartingWithDigitStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
ClassNameStartingWithDigitStrategy >> forNode: aNode and: aModel [

	^ '1' , aNode name
]

{ #category : 'running' }
ClassNameStartingWithDigitStrategy >> nameFor: aMutant [

	^ self forNode: aMutant data and: nil
]

{ #category : 'running' }
ClassNameStartingWithDigitStrategy >> nameFor: aMutant and: model [

	^ self forNode: aMutant data and: model
]

{ #category : 'running' }
ClassNameStartingWithDigitStrategy >> tempNameFor: aMutant [

	^ self forNode: aMutant data and: nil
]
