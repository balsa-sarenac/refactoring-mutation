"Trial 3: a small tool server inside a headless Pharo image, for trial3_mcp_proxy.py.
Listens on 127.0.0.1:$TOOL_PORT. POST /call with JSON {tool, args} answers JSON {ok, result} or {ok: false, error}.
Tools for condition B (fixed tools): list_classes, get_class, get_method, senders_of, implementors_of,
run_tests, apply_refactoring, and for B with undo also undo_last_refactoring. Condition C (code mode) uses eval and run_tests. The driver also uses
snapshot (sources of the project's classes and methods) and quit.
$PROJECT_PREFIX selects the project packages by name prefix and $TEST_PACKAGES (space separated) the tests;
$EXCLUDE_TESTS (space separated, 'Class>>selector') leaves out tests that fail before any change.
Run: TOOL_PORT=... pharo --headless X.image st trial3_pharo_server.st"

| env prefix testPackages excludedTests projectPackages projectClasses classNamed methodKey json tools server conditionText refactoringBuilders apply |
env := OSEnvironment current.
prefix := env at: 'PROJECT_PREFIX' ifAbsent: [ 'AI-Algorithms-' ].
testPackages := (env at: 'TEST_PACKAGES' ifAbsent: [ 'AI-Algorithms-Graph-Tests' ]) substrings: ' '.
excludedTests := (env at: 'EXCLUDE_TESTS' ifAbsent: [ '' ]) substrings: ' '.
projectPackages := [ PackageOrganizer default packages select: [ :p | p name beginsWith: prefix ] ].
projectClasses := [ projectPackages value flatCollect: [ :p | p definedClasses ] ].
classNamed := [ :name |
	| base cls |
	base := (name endsWith: ' class') ifTrue: [ name allButLast: 6 ] ifFalse: [ name ].
	cls := Smalltalk globals at: base asSymbol ifAbsent: [ Error signal: 'no class named ' , base ].
	cls isClass ifFalse: [ Error signal: base , ' is not a class' ].
	(name endsWith: ' class') ifTrue: [ cls class ] ifFalse: [ cls ] ].
methodKey := [ :m | m methodClass name , '>>' , m selector ].
conditionText := [ :c |
	| s |
	s := WriteStream on: String new.
	[ c violationMessageOn: s ] on: Error do: [ :e | s nextPutAll: c printString ].
	s contents ifEmpty: [ c printString ] ].

refactoringBuilders := Dictionary new.
refactoringBuilders
	at: 'rename_method' put: [ :a :model |
		| cls sel |
		cls := classNamed value: (a at: 'class').
		sel := (a at: 'selector') asSymbol.
		ReRenameMethodRefactoring
			model: model
			renameMethod: sel
			in: cls name
			to: (a at: 'new_selector') asSymbol
			permutation: (a at: 'permutation' ifAbsent: [ (1 to: sel numArgs) asArray ]) asArray ];
	at: 'add_parameter' put: [ :a :model |
		RBAddParameterRefactoring
			model: model
			addParameterToMethod: (a at: 'selector') asSymbol
			in: (classNamed value: (a at: 'class'))
			newSelector: (a at: 'new_selector') asSymbol
			permutation: (a at: 'permutation') asArray
			newArgs: ((a at: 'new_args' ifAbsent: [ #() ]) collect: [ :d |
				RBArgumentName name: (d at: 'name') value: (d at: 'value' ifAbsent: [ 'nil' ]) ]) asArray ];
	at: 'inline_method' put: [ :a :model |
		| r interval |
		interval := (a at: 'interval') first to: (a at: 'interval') last.
		r := RBInlineMethodRefactoring
			model: RBNamespace new
			inline: interval
			inMethod: (a at: 'selector') asSymbol
			forClass: (classNamed value: (a at: 'class')) name.
		r options: (r options copy at: #shouldNotCreateExtraBindings put: [ :x :y | false ]; yourself).
		r ];
	at: 'extract_method' put: [ :a :model |
		| r options interval |
		interval := (a at: 'interval') first to: (a at: 'interval') last.
		r := RBExtractMethodRefactoring
			model: model
			extract: interval
			from: (a at: 'selector') asSymbol
			in: (classNamed value: (a at: 'class')) name.
		options := r options copy.
		options at: #methodName put: [ :aMethodName :ref |
			aMethodName selector: (a at: 'new_selector') asSymbol; yourself ].
		options at: #extractAssignment put: [ :x :y | true ].
		r options: options.
		r ];
	at: 'composite_extract_method' put: [ :a :model |
		ReCompositeExtractMethodRefactoring
			model: model
			extractInterval: ((a at: 'interval') first to: (a at: 'interval') last)
			from: (a at: 'selector') asSymbol
			to: (a at: 'new_selector') asSymbol
			in: (classNamed value: (a at: 'class')) name ];
	at: 'rename_temporary' put: [ :a :model |
		ReRenameArgumentOrTemporaryRefactoring
			model: model
			renameTemporaryFrom: ((a at: 'interval') first to: (a at: 'interval') last)
			to: (a at: 'new_name')
			in: (classNamed value: (a at: 'class'))
			selector: (a at: 'selector') asSymbol ];
	at: 'rename_class' put: [ :a :model |
		ReRenameClassRefactoring model: model rename: (a at: 'class') asSymbol to: (a at: 'new_name') asSymbol ].

apply := [ :a |
	| kind model ref failed warnings force result |
	kind := a at: 'refactoring'.
	force := a at: 'force' ifAbsent: [ false ].
	model := RBNamespace onEnvironment: (RBPackageEnvironment packageNames: (projectPackages value collect: [ :p | p name ])).
	ref := (refactoringBuilders at: kind ifAbsent: [
		Error signal: 'unknown refactoring ' , kind , '; use one of ' , (' ' join: refactoringBuilders keys sorted) ])
		value: a value: model.
	result := Dictionary new.
	result at: 'refactoring' put: kind; at: 'forced' put: false.
	[
		[ ref prepareForExecution.
		failed := ref failedApplicabilityPreconditions.
		failed ifNotEmpty: [
			result at: 'applied' put: false; at: 'applicability_errors' put: (failed collect: conditionText) asArray.
			result ] ifEmpty: [
			warnings := ref failedBreakingChangePreconditions.
			result at: 'behaviour_warnings' put: (warnings collect: conditionText) asArray.
			(warnings notEmpty and: [ force not ])
				ifTrue: [ result at: 'applied' put: false; at: 'note' put: 'not applied: call again with force: true to apply anyway' ]
				ifFalse: [
					warnings ifNotEmpty: [ result at: 'forced' put: true ].
					ref privateTransform.
					ref performChanges.
					result at: 'applied' put: true; at: 'changes' put: (ref changes changes collect: [ :c |
						(c respondsTo: #selector)
							ifTrue: [ c class name , ' ' , c changeClassName , '>>' , c selector ]
							ifFalse: [ c class name , ' ' , c printString ] ]) asArray ].
			result ] ]
			on: RBRefactoringWarning
			do: [ :w |
				force
					ifTrue: [ result at: 'forced' put: true.
						result at: 'signalled_warning' put: w messageText.
						w resume: true ]
					ifFalse: [
						result at: 'applied' put: false; at: 'signalled_warning' put: w messageText;
							at: 'note' put: 'not applied: call again with force: true to apply anyway'.
						w return: result ] ] ]
		on: RBRefactoringError
		do: [ :e | result at: 'applied' put: false; at: 'applicability_errors' put: { e messageText }. e return: result ] ].

Smalltalk globals at: #RefazzSignalledWarnings put: OrderedCollection new.
RBRefactoringWarning compile: 'signal
	(Smalltalk globals at: #RefazzSignalledWarnings) add: self messageText asString.
	^ super signal' classified: 'refazz-trial3'.

tools := Dictionary new.
tools
	at: 'list_classes' put: [ :a |
		(projectPackages value collect: [ :p | p name -> (p definedClasses collect: [ :c | c name ]) asArray sorted ]) asDictionary ];
	at: 'get_class' put: [ :a |
		| cls |
		cls := classNamed value: (a at: 'class').
		Dictionary new
			at: 'definition' put: cls instanceSide definitionString;
			at: 'comment' put: cls instanceSide comment asString;
			at: 'superclasses' put: (cls instanceSide allSuperclasses collect: [ :c | c name ]) asArray;
			at: 'subclasses' put: (cls instanceSide allSubclasses collect: [ :c | c name ]) asArray;
			at: 'instance_selectors' put: cls instanceSide selectors asArray sorted;
			at: 'class_selectors' put: cls instanceSide class selectors asArray sorted;
			yourself ];
	at: 'get_method' put: [ :a |
		| cls m |
		cls := classNamed value: (a at: 'class').
		m := cls lookupSelector: (a at: 'selector') asSymbol.
		m ifNil: [ Error signal: 'no method ' , (a at: 'selector') , ' in ' , cls name , ' or its superclasses' ].
		Dictionary new at: 'defined_in' put: m methodClass name; at: 'source' put: m sourceCode; yourself ];
	at: 'senders_of' put: [ :a |
		| sel inProject |
		sel := (a at: 'selector') asSymbol.
		inProject := (projectClasses value flatCollect: [ :c | c methods , c class methods ])
			select: [ :m | m sendsSelector: sel ].
		Dictionary new
			at: 'project_senders' put: (inProject collect: methodKey) asArray sorted;
			at: 'senders_outside_project' put: (sel senders size - inProject size max: 0);
			yourself ];
	at: 'implementors_of' put: [ :a |
		| impl |
		impl := (a at: 'selector') asSymbol implementors.
		Dictionary new
			at: 'count' put: impl size;
			at: 'implementors' put: ((impl first: (impl size min: 100)) collect: [ :m |
				(methodKey value: m) , ' (' , m package name , ')' ]) asArray;
			yourself ];
	at: 'run_tests' put: [ :a |
		| suite result |
		suite := TestSuite named: 'refazz-trial3'.
		testPackages do: [ :name |
			((PackageOrganizer default packageNamed: name) definedClasses
				select: [ :c | c isTestCase and: [ c isAbstract not ] ])
				do: [ :c | suite addTests: (c suite tests reject: [ :t | excludedTests includes: t class name , '>>' , t selector ]) ] ].
		result := suite run.
		Dictionary new
			at: 'passed' put: result passedCount;
			at: 'failed' put: result failureCount;
			at: 'errors' put: result errorCount;
			at: 'failing_tests' put: ((result failures asArray , result errors asArray) collect: [ :t | t printString ]);
			yourself ];
	at: 'apply_refactoring' put: apply;
	at: 'undo_last_refactoring' put: [ :a |
		| manager |
		manager := RBRefactoryChangeManager instance.
		manager hasUndoableOperations ifFalse: [ Error signal: 'there is no refactoring to undo' ].
		manager undoOperation.
		Dictionary new at: 'undone' put: true; at: 'more_to_undo' put: manager hasUndoableOperations; yourself ];
	at: 'eval' put: [ :a |
		| value stopped signalled |
		(Smalltalk globals at: #RefazzSignalledWarnings) removeAll.
		stopped := false.
		value := [ Smalltalk compiler evaluate: (a at: 'code') ]
			on: RBRefactoringWarning
			do: [ :w | stopped := true. w return: 'unhandled refactoring warning, nothing after it ran: ' , w messageText ].
		signalled := (Smalltalk globals at: #RefazzSignalledWarnings) asArray.
		Dictionary new
			at: 'result' put: ([ value printString ] on: Error do: [ :e | 'printString failed: ' , e description ]);
			at: 'refactoring_warnings_signalled' put: signalled;
			at: 'refactoring_warnings_handled_by_code' put: (stopped ifTrue: [ signalled size - 1 ] ifFalse: [ signalled size ]);
			yourself ];
	at: 'snapshot' put: [ :a |
		| d |
		d := Dictionary new.
		projectClasses value do: [ :c |
			d at: c name put: c definitionString.
			c methods , c class methods do: [ :m | d at: (methodKey value: m) put: m sourceCode ] ].
		d ];
	at: 'quit' put: [ :a | [ (Delay forMilliseconds: 200) wait. Smalltalk snapshot: false andQuit: true ] fork. 'bye' ].

json := [ :d | STONJSON toString: d ].
server := ZnServer on: (env at: 'TOOL_PORT') asNumber.
server bindingAddress: NetNameResolver loopBackAddress.
server onRequestRespond: [ :request |
	| answer |
	answer := [
		| call tool args |
		call := STONJSON fromString: request contents.
		tool := call at: 'tool'.
		args := call at: 'args' ifAbsent: [ Dictionary new ].
		args ifNil: [ args := Dictionary new ].
		Dictionary new at: 'ok' put: true; at: 'result' put: ((tools at: tool ifAbsent: [ Error signal: 'unknown tool ' , tool ]) value: args); yourself ]
		on: Error
		do: [ :e |
			| frames |
			frames := WriteStream on: String new.
			(e signalerContext ifNil: [ #() ] ifNotNil: [ :ctx | ctx stack first: (ctx stack size min: 8) ])
				do: [ :ctx | frames nextPutAll: ctx printString; lf ].
			Dictionary new at: 'ok' put: false; at: 'error' put: e class name , ': ' , e messageText asString; at: 'stack' put: frames contents; yourself ].
	ZnResponse ok: (ZnEntity with: ([ json value: answer ] on: Error do: [ :e |
		json value: (Dictionary new at: 'ok' put: false; at: 'error' put: 'result is not JSON: ' , e messageText; yourself) ]) type: ZnMimeType applicationJson) ].
server start.
Stdio stdout nextPutAll: 'TOOL_SERVER_READY ' , server port printString; lf; flush.
