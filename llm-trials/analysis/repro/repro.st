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

make value: Object value: #ReproA value: { #items }.
(Smalltalk at: #ReproA) compile: 'initialize items := OrderedCollection new'.
(Smalltalk at: #ReproA) compile: 'store: anObject items add: anObject. ^ items size'.
apply
	value: 'Rename Method store: to keep:, renaming the argument anObject to items (an instance variable)'
	value: ((ReRenameMethodRefactoring
		model: (RBNamespace onEnvironment: (RBClassEnvironment classes: { Smalltalk at: #ReproA }))
		renameMethod: #store: in: #ReproA to: #keep: permutation: (1 to: 1))
			renameMap: { (RBArgumentName name: 'anObject') newName: 'items'; yourself };
			yourself)
	value: { Smalltalk at: #ReproA }
	value: [ | o | o := (Smalltalk at: #ReproA) new. (o respondsTo: #keep:) ifTrue: [ o perform: #keep: with: 3 ] ifFalse: [ o perform: #store: with: 3 ] ].

make value: Object value: #ReproBase value: { #x }.
(Smalltalk at: #ReproBase) compile: 'setX: v x := v'.
(Smalltalk at: #ReproBase) compile: 'x ^ x'.
make value: (Smalltalk at: #ReproBase) value: #ReproSub value: #().
(Smalltalk at: #ReproSub) compile: 'make ^ ReproBase new setX: 3; yourself'.
(Smalltalk at: #ReproSub) compile: 'makeWithoutCascade | o | o := ReproBase new. o setX: 3. ^ o'.
#( #make #makeWithoutCascade ) do: [ :sel |
	| interval ref |
	interval := (((Smalltalk at: #ReproSub) >> sel) parseTree allChildren detect: [ :n | n isMessage and: [ n selector = #setX: ] ]) sourceInterval.
	ref := RBInlineMethodRefactoring model: RBNamespace new inline: interval inMethod: sel forClass: #ReproSub.
	ref options: (ref options copy at: #shouldNotCreateExtraBindings put: [ :a :b | false ]; yourself).
	apply
		value: 'Inline Method of setX: 3 in ReproSub>>' , sel , ' (receiver is a new ReproBase, not self)'
		value: ref
		value: { Smalltalk at: #ReproSub }
		value: [ ((Smalltalk at: #ReproSub) new perform: sel) x ] ].

make value: Object value: #ReproC value: #().
(Smalltalk at: #ReproC) compile: 'find: k k ifNil: [ ^ nil ]. ^ k'.
make value: (Smalltalk at: #ReproC) value: #ReproD value: #().
(Smalltalk at: #ReproD) compile: 'treeNodeTail ^ #overridden'.
out nextPutAll: 'Object implements treeNodeTail: ' , (Object canUnderstand: #treeNodeTail) printString , ' in ' , ((Object lookupSelector: #treeNodeTail) ifNotNil: [ :m | m methodClass name , ' ' , m sourceCode ] ifNil: [ '' ]); lf.
[ | interval ref |
	interval := (((Smalltalk at: #ReproC) >> #find:) parseTree allChildren detect: [ :n | n isReturn and: [ n value isLiteralNode ] ]) sourceInterval.
	ref := RBExtractMethodRefactoring extract: interval from: #find: in: #ReproC.
	ref options: (ref options copy
		at: #methodName put: [ :aMethodName :r | aMethodName selector: #foo; yourself ];
		at: #extractAssignment put: [ :a :b | true ];
		yourself).
	apply
		value: 'Extract Method of ^ nil inside the ifNil: block of ReproC>>find:'
		value: ref
		value: { Smalltalk at: #ReproC }
		value: [ (Smalltalk at: #ReproD) new find: nil ] ] value.

make value: Object value: #ReproE value: { #x }.
(Smalltalk at: #ReproE) compile: 'initialize x := 1'.
(Smalltalk at: #ReproE) compile: 'x ^ x'.
apply
	value: 'Add Parameter to ReproE>>initialize, new selector initializefoo:'
	value: (RBAddParameterRefactoring
		model: (RBNamespace onEnvironment: (RBClassEnvironment classes: { Smalltalk at: #ReproE }))
		addParameterToMethod: #initialize in: (Smalltalk at: #ReproE) newSelector: #initializefoo: permutation: #( -1 )
		newArgs: { RBArgumentName name: 'aFoo' value: 'nil' })
	value: { Smalltalk at: #ReproE }
	value: [ (Smalltalk at: #ReproE) new x ] ].
out nextPutAll: 'REPRO_DONE'; lf; flush.
Smalltalk quitPrimitive
