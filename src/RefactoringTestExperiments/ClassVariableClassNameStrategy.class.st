Class {
	#name : 'ClassVariableClassNameStrategy',
	#superclass : 'ClassNameStrategy',
	#category : 'RefactoringTestExperiments-Strategy',
	#package : 'RefactoringTestExperiments',
	#tag : 'Strategy'
}

{ #category : 'testing' }
ClassVariableClassNameStrategy class >> isValidInput [

	^ false
]

{ #category : 'running' }
ClassVariableClassNameStrategy >> forNode: aNode and: aModel [

	^ (aNode methodNode methodClass instanceSide allClassVarNames asArray , (aNode methodNode methodClass instanceSide allSharedPools asArray flatCollect: [ :pool | pool classVarNames asArray ]))
		ifEmpty: [ nil ]
		ifNotEmpty: [ :names | names asSortedCollection first asString ]
]

{ #category : 'running' }
ClassVariableClassNameStrategy >> nameFor: aMutant [

	^ self forNode: aMutant data and: nil
]

{ #category : 'running' }
ClassVariableClassNameStrategy >> nameFor: aMutant and: model [

	^ self forNode: aMutant data and: model
]

{ #category : 'running' }
ClassVariableClassNameStrategy >> tempNameFor: aMutant [

	^ self forNode: aMutant data and: nil
]
