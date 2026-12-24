| out ref interval |
out := Stdio stdout.
(Object << #ReproG) slots: #(); package: 'RefazzRepro'; install.
(Smalltalk at: #ReproG) compile: 'check: x x ifNil: [ ^ self ]. ^ 1'.
out nextPutAll: '=== Composite Extract of the body of the block [ ^ self ] in ReproG>>check:'; lf.
out nextPutAll: 'before: ' , ((Smalltalk at: #ReproG) new check: nil) printString; lf.
interval := (((Smalltalk at: #ReproG) >> #check:) parseTree allChildren detect: [ :n | n isSequence and: [ n parent isBlock ] ]) sourceInterval.
ref := ReCompositeExtractMethodRefactoring model: (RBNamespace onEnvironment: (RBClassEnvironment classes: { Smalltalk at: #ReproG })) extractInterval: interval from: #check: to: #foo in: #ReproG.
ref prepareForExecution.
out nextPutAll: 'failed applicability: ' , (ref failedApplicabilityPreconditions collect: [ :c | c class name ]) asArray printString; lf.
out nextPutAll: 'failed breaking-change: ' , (ref failedBreakingChangePreconditions collect: [ :c | c class name ]) asArray printString; lf.
ref privateTransform. ref performChanges.
(Smalltalk at: #ReproG) methods do: [ :m | out nextPutAll: '  ReproG>>' , (m sourceCode copyReplaceAll: String cr with: ' '); lf ].
out nextPutAll: 'after: ' , ((Smalltalk at: #ReproG) new check: nil) printString; lf; flush.
Smalltalk quitPrimitive
