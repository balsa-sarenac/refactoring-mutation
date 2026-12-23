"Language-feature census of the packages a project mutates: one JSON object with per-package totals and
one row of flags per method, so the attempts of an export can be joined to the features of their method.

Environment: FEAT_PACKAGES the package names (comma separated), FEAT_TEST_PACKAGES the test packages
(comma separated, optional; counted but not joined), FEAT_OUT the output file."

| env packages testPackages out rows totals flagsOf depthOf inc classes allClasses |
env := Smalltalk os environment.
packages := ((env at: 'FEAT_PACKAGES') substrings: ',') collect: [ :n | PackageOrganizer default packageNamed: n ].
testPackages := ((env at: 'FEAT_TEST_PACKAGES' ifAbsent: [ '' ]) substrings: ',') collect: [ :n | PackageOrganizer default packageNamed: n ].
rows := OrderedCollection new.
totals := Dictionary new.
inc := [ :key :n | totals at: key put: (totals at: key ifAbsent: [ 0 ]) + n ].
depthOf := [ :cls | cls allSuperclasses size ].

flagsOf := [ :cm |
	| ast flags sends |
	ast := cm parseTree.
	sends := ast allChildren select: [ :n | n isMessage ].
	flags := Dictionary new.
	flags
		at: 'class_side' put: cm methodClass isMeta;
		at: 'pragma' put: cm pragmas notEmpty;
		at: 'cascade' put: (ast allChildren anySatisfy: [ :n | n isCascade ]);
		at: 'non_local_return' put: (ast allChildren anySatisfy: [ :n | n isReturn and: [ n methodOrBlockNode isBlock ] ]);
		at: 'this_context' put: (ast allChildren anySatisfy: [ :n | n isVariable and: [ n name = 'thisContext' ] ]);
		at: 'reflective_send' put: (sends anySatisfy: [ :n | #( #perform: #perform:with: #perform:with:with: #perform:withArguments: #respondsTo: #instVarNamed: #instVarNamed:put: #instVarAt: #instVarAt:put: #perform:with:with:with: ) includes: n selector ]);
		at: 'dnu_override' put: cm selector = #doesNotUnderstand:;
		at: 'super_send' put: (sends anySatisfy: [ :n | n isSuperSend ]);
		at: 'subclass_responsibility' put: (sends anySatisfy: [ :n | n selector = #subclassResponsibility ]);
		at: 'class_variable_ref' put: (ast allChildren anySatisfy: [ :n | n isVariable and: [ n variable isClassVariable ] ]);
		at: 'class_side_ivar_ref' put: (cm methodClass isMeta and: [ ast allChildren anySatisfy: [ :n | n isVariable and: [ n variable isInstanceVariable ] ] ]);
		at: 'global_ref' put: (ast allChildren anySatisfy: [ :n | n isVariable and: [ n variable isGlobalVariable ] ]);
		at: 'blocks' put: (ast allChildren count: [ :n | n isBlock ]);
		at: 'statements' put: (ast allChildren count: [ :n | n isSequence ]);
		at: 'trait_method' put: (cm origin ~= cm methodClass);
		at: 'extension' put: (cm isExtension);
		at: 'overrides_outside' put: ((cm methodClass superclass ifNil: [ false ] ifNotNil: [ :s | (s lookupSelector: cm selector) notNil ]));
		at: 'implementors_in_image' put: (SystemNavigation default allImplementorsOf: cm selector) size;
		at: 'senders_in_image' put: (SystemNavigation default allSendersOf: cm selector) size;
		at: 'args' put: cm numArgs;
		at: 'temps' put: ast temporaryNames size.
	flags ].

classes := (packages flatCollect: [ :p | p definedClasses ]) asOrderedCollection.
allClasses := classes , (classes collect: [ :c | c classSide ]).
inc value: 'classes' value: (classes reject: [ :c | c isTrait ]) size.
inc value: 'traits_defined' value: (classes select: [ :c | c isTrait ]) size.
inc value: 'classes_using_traits' value: (classes count: [ :c | c isTrait not and: [ c traitComposition isEmpty not ] ]).
inc value: 'class_variables' value: (classes inject: 0 into: [ :a :c | a + c classVariables size ]).
inc value: 'shared_pools' value: (classes inject: 0 into: [ :a :c | a + c sharedPools size ]).
inc value: 'class_side_instance_variables' value: (classes inject: 0 into: [ :a :c | a + c classSide instVarNames size ]).
inc value: 'instance_variables' value: (classes inject: 0 into: [ :a :c | a + c instVarNames size ]).
inc value: 'max_depth_from_object' value: (classes inject: 0 into: [ :a :c | a max: (depthOf value: c) ]).
inc value: 'max_depth_in_project' value: (classes inject: 0 into: [ :a :c | a max: (c allSuperclasses count: [ :s | classes includes: s ]) ]).
inc value: 'subclassed_outside_project' value: (classes count: [ :c | c superclass notNil and: [ (classes includes: c superclass) not and: [ c superclass ~= Object ] ] ]).
inc value: 'extension_methods' value: (packages inject: 0 into: [ :a :p | a + p extensionMethods size ]).
inc value: 'test_methods' value: (testPackages inject: 0 into: [ :a :p | a + (p definedClasses inject: 0 into: [ :b :c | b + (c selectors count: [ :s | s beginsWith: 'test' ]) ]) ]).
allClasses do: [ :cls |
	cls localMethods do: [ :cm |
		| row |
		row := flagsOf value: cm.
		row at: 'class' put: cls name asString; at: 'selector' put: cm selector asString.
		rows add: row ] ].
packages do: [ :p | p extensionMethods do: [ :cm |
		| row |
		row := flagsOf value: cm.
		row at: 'class' put: cm methodClass name asString; at: 'selector' put: cm selector asString.
		rows add: row ] ].
totals at: 'methods' put: rows size.
totals at: 'polymorphic_selectors' put: (((rows collect: [ :r | r at: 'selector' ]) asBag sortedCounts select: [ :a | a key > 1 ]) size).
totals at: 'max_implementors_in_project' put: ((rows collect: [ :r | r at: 'selector' ]) asBag sortedCounts ifEmpty: [ 0 ] ifNotEmpty: [ :s | s first key ]).
out := Dictionary new.
out at: 'packages' put: (packages collect: [ :p | p name asString ]) asArray; at: 'totals' put: totals; at: 'methods' put: rows asArray.
(env at: 'FEAT_OUT') asFileReference ensureDelete; writeStreamDo: [ :s | s nextPutAll: (STONJSON toString: out) ].
Stdio stdout nextPutAll: 'FEATURES_DONE ' , rows size printString; lf; flush.
Smalltalk quitPrimitive
