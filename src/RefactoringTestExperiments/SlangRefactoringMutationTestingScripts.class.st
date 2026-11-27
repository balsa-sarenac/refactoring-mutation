"
I am a helper class that defines the Slang test fixture classes as target and the Slang tests as oracle. The tests translate the fixtures to C, so a refactoring that leaves a Slang pragma stale changes the C and fails a test.

Evaluate in a Playground:

	SlangRefactoringMutationTestingScripts runAll.
	SlangRefactoringMutationTestingScripts runRenameArgOrTemp.

To compare with a run where refactorings ignore Slang pragmas, run the same script with the pragma roles unregistered:

	SlangRefactoringMutationTestingScripts runAllWithoutPragmaRoles.
	SlangRefactoringMutationTestingScripts runWithoutPragmaRoles: #runRenameArgOrTemp.

Each script writes Slang-<refactoring>-Refazzing.csv next to the image; the run without pragma roles writes Slang-<refactoring>-WithoutPragmaRoles-Refazzing.csv.
"
Class {
	#name : 'SlangRefactoringMutationTestingScripts',
	#superclass : 'RefactoringMutationTestingScripts',
	#classInstVars : [
		'csvSuffix'
	],
	#category : 'RefactoringTestExperiments-Scripts',
	#package : 'RefactoringTestExperiments',
	#tag : 'Scripts'
}

{ #category : 'running' }
SlangRefactoringMutationTestingScripts class >> calculateRefactoringCoverageFor: refactoringsList using: operators [

	^ self
		  calculateRefactoringCoverageFor: refactoringsList
		  using: operators
		  testSelectionStrategy: MTAllTestsMethodsRunningTestSelectionStrategy new
]

{ #category : 'accessing' }
SlangRefactoringMutationTestingScripts class >> classesToMutate [

	^ {
		  SlangBasicTranslationTestClass.
		  SlangBasicTypeInferenceTestClass.
		  SLNormalizeVariablesTestClass.
		  SLBasicTestDeclarationClass.
		  SlangTypeForDereferenceTestClass.
		  SLMockInliningTestClass.
		  SlangConflictingApiTestClass }
]

{ #category : 'running' }
SlangRefactoringMutationTestingScripts class >> configureAnalysis: anAnalysis [
	anAnalysis
		budget: MTFreeBudget new;
		testFilter: MTFreeTestFilter new
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> configureCSVLoggerFor: aTestName [

	super configureCSVLoggerFor: aTestName , (csvSuffix ifNil: [ '' ])
]

{ #category : 'accessing' }
SlangRefactoringMutationTestingScripts class >> csvPrefix [
	^ 'Slang'
]

{ #category : 'accessing' }
SlangRefactoringMutationTestingScripts class >> mutationPackageNames [

	^ { 'Slang-Tests' }
]

{ #category : 'running' }
SlangRefactoringMutationTestingScripts class >> operator: operator inputs: inputStrategies on: classEnvironment [
	^ (super operator: operator inputs: inputStrategies on: classEnvironment)
		do: [ :each | each oracle: SlangTranslationOracle new ];
		yourself
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> reload [
	<script>
	
]

{ #category : 'accessing' }
SlangRefactoringMutationTestingScripts class >> repositoryNames [

	^ {  }
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> runAddArgument [
	<script>
	[
		self configureAddArgLoggerFor: self csvPrefix , '-AddArg'.
		super runAddArgument ] ensure: [ logger close ]
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> runAll [
	<script>
	self runAddArgument.
	self runCompositeExtractMethod.
	self runExtractMethod.
	self runInlineMethod.
	self runRenameArgOrTemp.
	self runRenameClass.
	self runRenameMethod
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> runAllWithoutPragmaRoles [
	<script>
	self withoutPragmaRolesDo: [ self runAll ]
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> runCompositeExtractMethod [
	<script>
	[
		self configureCompositeExtractMethodLoggerFor: self csvPrefix , '-CompositeExtractMethod'.
		super runCompositeExtractMethod ] ensure: [ logger close ]
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> runExtractMethod [
	<script>
	[
		self configureExtractMethodLoggerFor: self csvPrefix , '-ExtractMethod'.
		super runExtractMethod ] ensure: [ logger close ]
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> runInlineMethod [
	<script>
	[
		self configureInlineMethodLoggerFor: self csvPrefix , '-InlineMethod'.
		super runInlineMethod ] ensure: [ logger close ]
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> runRenameArgOrTemp [
	<script>
	[
		self configureCSVLoggerFor: self csvPrefix , '-RenameArgOrTemp'.
		super runRenameArgOrTemp ] ensure: [ logger close ]
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> runRenameClass [
	<script>
	[
		self configureRenameClassLoggerFor: self csvPrefix , '-RenameClass'.
		super runRenameClass ] ensure: [ logger close ]
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> runRenameMethod [
	<script>
	[
		self configureRenameMethodLoggerFor: self csvPrefix , '-RenameMethod'.
		super runRenameMethod ] ensure: [ logger close ]
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> runWithoutPragmaRoles: aScriptSelector [

	^ self withoutPragmaRolesDo: [ self perform: aScriptSelector ]
]

{ #category : 'accessing' }
SlangRefactoringMutationTestingScripts class >> testClasses [
	^ { SlangOraclePlaceholderTest }
]

{ #category : 'accessing' }
SlangRefactoringMutationTestingScripts class >> testPackageNames [

	^ { 'Slang-Tests' }
]

{ #category : 'scripts' }
SlangRefactoringMutationTestingScripts class >> withoutPragmaRolesDo: aBlock [

	| tables saved |
	tables := {
		          OCPragmaArgumentRoles variableArgumentIndexes.
		          OCPragmaArgumentRoles identifierTextArgumentIndexes.
		          OCPragmaArgumentRoles parameterListTextArgumentIndexes.
		          OCPragmaArgumentRoles warningBlocks }.
	saved := tables collect: [ :each | each copy ].
	tables do: [ :each | each removeAll ].
	csvSuffix := '-WithoutPragmaRoles'.
	^ aBlock ensure: [
		  csvSuffix := nil.
		  tables with: saved do: [ :table :copy | table addAll: copy ] ]
]

{ #category : 'see class side' }
SlangRefactoringMutationTestingScripts >> seeClassSide [
]
