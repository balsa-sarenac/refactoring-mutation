| out |
out := Stdio stdout.
(Object << #ReproF) slots: #(); package: 'RefazzRepro'; install.
(Smalltalk at: #ReproF) compile: 'inc: x ^ x + 1'.
{ 'project-only environment' -> [ RBNamespace onEnvironment: (RBClassEnvironment classes: { Smalltalk at: #ReproF }) ].
  'whole-system model' -> [ RBNamespace new ] } do: [ :pair |
	| model ref interval |
	model := pair value value.
	interval := (((Smalltalk at: #ReproF) >> #inc:) parseTree allChildren detect: [ :n | n isMessage and: [ n selector = #+ ] ]) sourceInterval.
	ref := ReCompositeExtractMethodRefactoring model: model extractInterval: interval from: #inc: to: #-> in: #ReproF.
	ref prepareForExecution.
	ref newSelector: #->.
	out nextPutAll: '=== Composite Extract of x + 1 to the selector -> (defined by Object), ' , pair key; lf.
	out nextPutAll: 'failed applicability: ' , (ref failedApplicabilityPreconditions collect: [ :c | c class name ]) asArray printString; lf.
	out nextPutAll: 'failed breaking-change: ' , (ref failedBreakingChangePreconditions collect: [ :c | c class name ]) asArray printString; lf; flush ].
Smalltalk quitPrimitive
