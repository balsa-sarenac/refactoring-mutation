Class {
	#name : 'LowercaseClassNameStrategy',
	#superclass : 'ClassNameStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
LowercaseClassNameStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
LowercaseClassNameStrategy >> forNode: aNode and: aModel [

	^ aNode name uncapitalized
]

{ #category : 'running' }
LowercaseClassNameStrategy >> nameFor: aMutant [

	^ self forNode: aMutant data and: nil
]

{ #category : 'running' }
LowercaseClassNameStrategy >> nameFor: aMutant and: model [

	^ self forNode: aMutant data and: model
]

{ #category : 'running' }
LowercaseClassNameStrategy >> tempNameFor: aMutant [

	^ self forNode: aMutant data and: nil
]
