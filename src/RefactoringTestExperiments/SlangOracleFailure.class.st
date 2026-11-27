Class {
	#name : 'SlangOracleFailure',
	#superclass : 'Object',
	#instVars : [
		'reason',
		'mutation'
	],
	#category : 'RefactoringTestExperiments-Slang',
	#package : 'RefactoringTestExperiments',
	#tag : 'Slang'
}

{ #category : 'instance creation' }
SlangOracleFailure class >> reason: aString mutation: aMutation [
	^ self new
		reason: aString;
		mutation: aMutation;
		yourself
]

{ #category : 'accessing' }
SlangOracleFailure >> mutation [
	^ mutation
]

{ #category : 'accessing' }
SlangOracleFailure >> mutation: aMutation [
	mutation := aMutation
]

{ #category : 'printing' }
SlangOracleFailure >> printOn: aStream [
	aStream
		nextPutAll: 'SlangOracleFailure: ';
		nextPutAll: (reason ifNil: [ '' ])
]

{ #category : 'accessing' }
SlangOracleFailure >> reason [
	^ reason
]

{ #category : 'accessing' }
SlangOracleFailure >> reason: aString [
	reason := aString
]

{ #category : 'testing' }
SlangOracleFailure >> shouldPass [
	^ true
]
