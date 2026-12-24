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
(SharedPool << #ReproPool) sharedVariables: { #Mark }; package: 'RefazzRepro'; install.
(Smalltalk at: #ReproPool) class compile: 'initialize Mark := ''@'''.
(Smalltalk at: #ReproPool) initialize.
(Object << #ReproK) package: 'RefazzRepro'; install.
(Smalltalk at: #ReproK) compile: 'kind ^ #k'.
(Object << #ReproJ) sharedPools: { Smalltalk at: #ReproPool }; package: 'RefazzRepro'; install.
(Smalltalk at: #ReproJ) compile: 'make ^ ReproK new kind'.
(Smalltalk at: #ReproJ) compile: 'mark ^ Mark'.
apply
	value: 'Rename Class ReproK to Mark, the name of a variable of a shared pool that ReproJ uses'
	value: (ReRenameClassRefactoring
		model: (RBNamespace onEnvironment: (RBClassEnvironment classes: { Smalltalk at: #ReproJ. Smalltalk at: #ReproK. Smalltalk at: #ReproPool }))
		rename: #ReproK to: #Mark)
	value: { Smalltalk at: #ReproJ }
	value: [ (Smalltalk at: #ReproJ) new make ].
out nextPutAll: 'REPRO_DONE'; lf; flush ].
Smalltalk quitPrimitive
