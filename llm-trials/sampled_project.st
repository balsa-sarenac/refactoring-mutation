"Define a RefactoringMutationTestingScripts subclass for a package that ships in the image, and mutate a
sample of its classes. The refactoring environment still covers every class of the packages, so renames and
added arguments update senders outside the sample; only the mutation source is sampled. Classes with class
variables or shared pools come first (at most 12), then an even spread of the rest. Classes with fewer than
3 methods and manifests are left out.

Environment: SAMPLE_SCRIPTS the name of the class to create, SAMPLE_PACKAGES and SAMPLE_TEST_PACKAGES comma
separated package names, SAMPLE_MAX_CLASSES the sample size (default 30).

Run it before precondition_census.st, engine_coverage.st or an export, in the same image, and pass the
class name as CENSUS_SCRIPTS or COV_SCRIPTS. The class has an empty reload, since the packages are already
in the image."

| env name packages cls meta all withVars rest picked |
env := Smalltalk os environment.
name := env at: 'SAMPLE_SCRIPTS'.
packages := ((env at: 'SAMPLE_PACKAGES') substrings: ',') asArray.
cls := (RefactoringMutationTestingScripts << name asSymbol) package: 'RefazzSampled'; install.
meta := cls class.
meta compile: 'mutationPackageNames ^ ' , packages printString classified: 'accessing'.
meta compile: 'testPackageNames ^ ' , ((env at: 'SAMPLE_TEST_PACKAGES') substrings: ',') asArray printString classified: 'accessing'.
meta compile: 'repositoryNames ^ #()' classified: 'accessing'.
meta compile: 'reload' classified: 'cleaning'.
all := ((packages flatCollect: [ :p | (PackageOrganizer default packageNamed: p) definedClasses ])
	reject: [ :c | c isManifest or: [ c methods size < 3 ] ]) asSortedCollection: [ :a :b | a name <= b name ].
withVars := all select: [ :c | c classVarNames notEmpty or: [ c sharedPools notEmpty ] ].
rest := all reject: [ :c | withVars includes: c ].
picked := (withVars asArray first: (withVars size min: 12)) , ((1 to: rest size by: (rest size // 18 max: 1)) collect: [ :i | rest at: i ]).
picked := picked first: (picked size min: (env at: 'SAMPLE_MAX_CLASSES' ifAbsent: [ '30' ]) asNumber).
meta compile: 'sampledClasses ^ ' , (picked collect: [ :c | c name ]) asArray printString , ' collect: [ :n | Smalltalk at: n ]' classified: 'accessing'.
#( #runAddArgument #runCompositeExtractMethod #runExtractMethod #runInlineMethod #runRenameArgOrTemp #runRenameClass #runRenameMethod ) do: [ :s |
	meta compile: s , '
	[ self configureCSVLoggerFor: ''' , name , '-' , s , '''.
	  super ' , s , ' ] ensure: [ logger close ]' classified: 'running' ].
meta compile: ((RefactoringMutationTestingScripts class >> #calculateRefactoringCoverageFor:using:) sourceCode
	copyReplaceAll: 'classesToMutate := self mutationPackageNames flatCollect: [ :package | ((PackageOrganizer default packageNamed: package) definedClasses reject: [ :cls | cls isManifest ])].'
	with: 'classesToMutate := self sampledClasses.') classified: 'running'.
Stdio stdout
	nextPutAll: 'SAMPLED_CLASSES ' , picked size printString , ' of ' , all size printString , ' (' , withVars size printString , ' with class variables or pools): ' , (picked collect: [ :c | c name ]) asArray printString; lf;
	nextPutAll: 'SAMPLED_METHODS ' , (picked inject: 0 into: [ :s :c | s + c methods size + c class methods size ]) printString; lf;
	nextPutAll: 'SAMPLED_ANALYSIS ' , ((meta >> #calculateRefactoringCoverageFor:using:) sourceCode includesSubstring: 'classesToMutate := self sampledClasses') printString; lf;
	flush.
