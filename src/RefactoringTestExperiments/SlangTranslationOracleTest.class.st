Class {
	#name : 'SlangTranslationOracleTest',
	#superclass : 'TestCase',
	#category : 'RefactoringTestExperiments-Slang',
	#package : 'RefactoringTestExperiments',
	#tag : 'Slang'
}

{ #category : 'tests' }
SlangTranslationOracleTest >> testCmacroParametersFrom [
	| oracle |
	oracle := SlangTranslationOracle new.
	self assert: (oracle cmacroParametersFrom: '(a, b) ((a) + (b))') equals: #('a' 'b').
	self assert: (oracle cmacroParametersFrom: '() GIV(foo)') equals: #().
	self assert: (oracle cmacroParametersFrom: 'GIV(foo)') equals: nil
]

{ #category : 'tests' }
SlangTranslationOracleTest >> testMR4InlineMethodForcesPastSlangWarningAndIsKilled [
	| op method muts mut res |
	op := InlineMethodBehPresMutationOperator new
		classEnvironment: nil;
		strategies: SourceIntervalStrategy validIntervals;
		oracle: SlangTranslationOracle new;
		yourself.
	method := SLMockInliningTestClass >> #methodAWithSimpleArgumentsInlined.
	muts := op mutationsFor: method with: method ast.
	self deny: muts isEmpty.
	mut := muts first.
	self deny: mut shouldCheckBehaviorPreserving.
	res := mut runMutantStoppingOnError: true in: nil.
	self deny: res terminated.
	self assert: res killed.
	self assert: (res result failures anyOne reason includesSubstring: '<inline: #never>')
]

{ #category : 'tests' }
SlangTranslationOracleTest >> testOraclePlaceholder [
	self assert: true
]

{ #category : 'tests' }
SlangTranslationOracleTest >> testRenameCmacroArgSurvivesWithPoCOnAndKilledWithPoCOff [
	| cls sel op muts mutOn mutOff resOn resOff |
	cls := VMStackPages.
	sel := (cls methods detect: [ :m | (m hasPragmaNamed: #cmacro:) and: [ m numArgs > 0 ] ]) selector.
	op := RenameArgumentOrTemporaryMutationOperator new
		classEnvironment: (RBClassEnvironment class: cls);
		strategies: { UniqueTempNameStrategy new };
		oracle: SlangTranslationOracle new;
		yourself.
	muts := op mutationsFor: (cls >> sel) with: (cls >> sel) ast.
	self deny: muts isEmpty.
	mutOn := muts first.
	resOn := mutOn runMutantStoppingOnError: true in: nil.
	self assert: resOn survived.
	SlangRefactoringMutationTestingScripts withoutPragmaRolesDo: [
		mutOff := (op mutationsFor: (cls >> sel) with: (cls >> sel) ast) first.
		resOff := mutOff runMutantStoppingOnError: true in: nil ].
	self assert: resOff killed
]

{ #category : 'tests' }
SlangTranslationOracleTest >> testRenameTempSurvivesWithPoCOnAndKilledWithPoCOff [
	| op muts mut resOn resOff |
	op := RenameArgumentOrTemporaryMutationOperator new
		classEnvironment: (RBClassEnvironment class: SlangBasicTypeInferenceTestClass);
		strategies: { UniqueTempNameStrategy new };
		oracle: SlangTranslationOracle new;
		yourself.
	muts := op mutationsFor: (SlangBasicTypeInferenceTestClass >> #returnExplicitTempInt) with: (SlangBasicTypeInferenceTestClass >> #returnExplicitTempInt) ast.
	self deny: muts isEmpty.
	mut := muts first.
	resOn := mut runMutantStoppingOnError: true in: nil.
	self assert: resOn survived.
	SlangRefactoringMutationTestingScripts withoutPragmaRolesDo: [
		| mutOff |
		mutOff := (op mutationsFor: (SlangBasicTypeInferenceTestClass >> #returnExplicitTempInt) with: (SlangBasicTypeInferenceTestClass >> #returnExplicitTempInt) ast) first.
		resOff := mutOff runMutantStoppingOnError: true in: nil ].
	self assert: resOff killed.
	self assert: (resOff result failures anyOne reason includesSubstring: 'Translation failed')
]

{ #category : 'tests' }
SlangTranslationOracleTest >> testReplaceWordRespectsIdentifierBoundaries [
	| oracle |
	oracle := SlangTranslationOracle new.
	self
		assert: (oracle replaceWord: 'foo' with: 'foofoo' in: 'int foo = 17; foobar(foo)')
		equals: 'int foofoo = 17; foobar(foofoo)'.
	self
		assert: (oracle replaceWord: 't' with: 'foot' in: 'int t')
		equals: 'int foot'
]

{ #category : 'tests' }
SlangTranslationOracleTest >> testUninstallDoesNotUndoWhenInstallFails [
	| manager beforeSize mut res |
	manager := RBRefactoryChangeManager instance.
	beforeSize := manager undoPointers size.
	mut := RefactoringMutation new.
	mut instVarNamed: #operator put: (RenameArgumentOrTemporaryMutationOperator new).
	res := mut runMutantStoppingOnError: true in: nil.
	self assert: res terminated.
	self assert: manager undoPointers size equals: beforeSize
]
