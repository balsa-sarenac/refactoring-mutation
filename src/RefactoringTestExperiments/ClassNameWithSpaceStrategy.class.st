Class {
	#name : 'ClassNameWithSpaceStrategy',
	#superclass : 'ClassNameStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
ClassNameWithSpaceStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
ClassNameWithSpaceStrategy >> forNode: aNode and: aModel [

	^ 'Foo ' , aNode name
]

{ #category : 'running' }
ClassNameWithSpaceStrategy >> nameFor: aMutant [

	^ self forNode: aMutant data and: nil
]

{ #category : 'running' }
ClassNameWithSpaceStrategy >> nameFor: aMutant and: model [

	^ self forNode: aMutant data and: model
]

{ #category : 'running' }
ClassNameWithSpaceStrategy >> tempNameFor: aMutant [

	^ self forNode: aMutant data and: nil
]
