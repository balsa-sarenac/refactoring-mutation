"Facts for strict_labels.py, computed in a Pharo image that has the project loaded, before any change.
Input: JSON list at $OVR_IN, one object per task with id and added, a list of [class, selector] pairs for the
methods the refactoring adds to a class that had no method of that selector ('Foo' or 'Foo class').
Output: JSON object at $OVR_OUT with, per task id, one entry per added method that the class would
otherwise inherit: class, selector, inherits_from (the inherited method, as 'Class>>selector') and
protocol (that method's protocol name).
Run: OVR_IN=... OVR_OUT=... pharo --headless X.image st inherited_overrides.st"

| env tasks result out classNamed |
env := OSEnvironment current.
classNamed := [ :name |
	(name endsWith: ' class')
		ifTrue: [ (Smalltalk globals at: (name allButLast: 6) asSymbol ifAbsent: [ nil ]) ifNotNil: [ :c | c class ] ]
		ifFalse: [ Smalltalk globals at: name asSymbol ifAbsent: [ nil ] ] ].
tasks := STONJSON fromString: (env at: 'OVR_IN') asFileReference contents.
result := Dictionary new.
tasks do: [ :t |
	| found |
	found := OrderedCollection new.
	(t at: 'added') do: [ :pair |
		| cls sel inherited |
		cls := classNamed value: pair first.
		sel := pair second asSymbol.
		(cls notNil and: [ (cls includesSelector: sel) not and: [ cls superclass notNil ] ]) ifTrue: [
			inherited := cls superclass lookupSelector: sel.
			inherited ifNotNil: [
				found add: (Dictionary new
					at: 'class' put: pair first;
					at: 'selector' put: pair second;
					at: 'inherits_from' put: inherited methodClass name , '>>' , inherited selector;
					at: 'protocol' put: inherited protocolName asString;
					yourself) ] ] ].
	result at: (t at: 'id') put: found asArray ].
out := (env at: 'OVR_OUT') asFileReference.
out ensureDelete.
out writeStreamDo: [ :s | s nextPutAll: (STONJSON toStringPretty: result) ].
Stdio stdout nextPutAll: 'tasks: ' , result size printString; lf; flush.
Smalltalk quitPrimitive.
