| out apply show env make |
out := Stdio stdout.
show := [ :label :value | out nextPutAll: label , ': ' , ([ value value printString ] on: Error do: [ :e | 'ERROR ' , e class name , ' ' , e messageText asString ]); lf; flush ].
apply := [ :title :ref :classes :check |
	| failedA failedB |
	out nextPutAll: '=== ' , title; lf.
	show value: 'before' value: check.
	[ ref prepareForExecution.
	  failedA := ref failedApplicabilityPreconditions.
	  failedB := ref failedBreakingChangePreconditions.
	  out nextPutAll: 'failed applicability: ' , (failedA collect: [ :c | c class name ]) asArray printString; lf.
	  out nextPutAll: 'failed breaking-change: ' , (failedB collect: [ :c | c class name ]) asArray printString; lf.
	  ref privateTransform.
	  ref performChanges ] on: Error , Warning do: [ :e | out nextPutAll: 'engine stopped: ' , e class name , ' ' , e messageText asString; lf ].
	classes do: [ :c | c methods do: [ :m | out nextPutAll: '  ' , m methodClass name , '>>' , (m sourceCode copyReplaceAll: String cr with: ' ') ; lf ] ].
	show value: 'after' value: check.
	out flush ].

make := [ :sup :name :slots | (sup << name) slots: slots; package: 'RefazzRepro'; install ].
EpMonitor disableDuring: [
(Object << #ReproH) sharedVariables: { #Steps }; package: 'RefazzRepro'; install.
(Smalltalk at: #ReproH) class compile: 'initialize Steps := { #step }'.
(Smalltalk at: #ReproH) compile: 'step ^ 42'.
(Smalltalk at: #ReproH) compile: 'run ^ self perform: (Steps at: 1)'.
(Smalltalk at: #ReproH) initialize.
apply
	value: 'Rename Method step to renamedStep, where a class-side initialize caches #step in a class variable'
	value: (ReRenameMethodRefactoring
		model: (RBNamespace onEnvironment: (RBClassEnvironment classes: { Smalltalk at: #ReproH }))
		renameMethod: #step in: #ReproH to: #renamedStep permutation: (1 to: 0))
	value: { Smalltalk at: #ReproH . (Smalltalk at: #ReproH) class }
	value: [ (Smalltalk at: #ReproH) new run ].
show value: 'after running ReproH initialize again' value: [ (Smalltalk at: #ReproH) initialize. (Smalltalk at: #ReproH) new run ].
out nextPutAll: 'REPRO_DONE'; lf; flush ].
Smalltalk quitPrimitive
