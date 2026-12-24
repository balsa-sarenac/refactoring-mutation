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
make value: Object value: #ReproI value: { #x }.
(Smalltalk at: #ReproI) compile: 'x: v x := v'.
(Smalltalk at: #ReproI) compile: 'pick x isNil ifTrue: [ ^ 0 ] ifFalse: [ ^ x + 1 ]'.
(Smalltalk at: #ReproI) compile: 'digit: a | d | ((d := a * 2) > 3 and: [ d < 10 ]) ifTrue: [ ^ d ]. ^ 0'.
(Smalltalk at: #ReproI) compile: 'count | n | n := 0. [ (n := n + 1) >= 3 ] whileFalse. ^ n'.
{
	{ #pick. [ :n | n isMessage and: [ n selector = #ifTrue:ifFalse: ] ]. 'the statement x isNil ifTrue: [ ^ 0 ] ifFalse: [ ^ x + 1 ] in ReproI>>pick'. [ ((Smalltalk at: #ReproI) new x: 4; yourself) pick ] }.
	{ #digit:. [ :n | n isMessage and: [ n selector = #and: ] ]. 'the condition (d := a * 2) > 3 and: [ d < 10 ] in ReproI>>digit:'. [ (Smalltalk at: #ReproI) new digit: 3 ] }.
	{ #count. [ :n | n isBlock and: [ n parent isMessage and: [ n parent selector = #whileFalse ] ] ]. 'the receiver block [ (n := n + 1) >= 3 ] of whileFalse in ReproI>>count'. [ (Smalltalk at: #ReproI) new count ] }
} do: [ :spec | | interval ref |
	(Smalltalk at: #ReproI) compile: (((Smalltalk at: #ReproI) >> spec first) sourceCode).
	interval := (((Smalltalk at: #ReproI) >> spec first) parseTree allChildren detect: spec second) sourceInterval.
	ref := RBExtractMethodRefactoring extract: interval from: spec first in: #ReproI.
	ref options: (ref options copy
		at: #methodName put: [ :aMethodName :r | aMethodName selector: (aMethodName arguments isEmpty ifTrue: [ #foo ] ifFalse: [ ('foo' , ('' join: (aMethodName arguments collect: [ :e | '_:' ]))) asSymbol ]); yourself ];
		at: #extractAssignment put: [ :a :b | true ];
		yourself).
	apply
		value: 'Extract Method of ' , spec third
		value: ref
		value: { Smalltalk at: #ReproI }
		value: spec fourth.
	((Smalltalk at: #ReproI) includesSelector: #foo) ifTrue: [ (Smalltalk at: #ReproI) removeSelector: #foo ].
	((Smalltalk at: #ReproI) selectors select: [ :s | s beginsWith: 'foo' ]) do: [ :s | (Smalltalk at: #ReproI) removeSelector: s ] ].
out nextPutAll: 'REPRO_DONE'; lf; flush ].
Smalltalk quitPrimitive
