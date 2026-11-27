Class {
	#name : 'SlangTranslationOracle',
	#superclass : 'Object',
	#instVars : [
		'beforeSnapshot',
		'calleeSnapshot'
	],
	#category : 'RefactoringTestExperiments-Slang',
	#package : 'RefactoringTestExperiments',
	#tag : 'Slang'
}

{ #category : 'helpers' }
SlangTranslationOracle >> cmacroParametersFrom: aString [
	| trimmed open close inner |
	aString ifNil: [ ^ nil ].
	trimmed := aString trimLeft.
	(trimmed isEmpty or: [ trimmed first ~= $( ]) ifTrue: [ ^ nil ].
	open := 1.
	close := trimmed indexOf: $) startingAt: 2.
	close = 0 ifTrue: [ ^ nil ].
	inner := (trimmed copyFrom: open + 1 to: close - 1) trimBoth.
	inner isEmpty ifTrue: [ ^ #() ].
	^ ((inner splitOn: $,) collect: [ :each | each trimBoth ]) asArray
]

{ #category : 'oracle' }
SlangTranslationOracle >> evaluate: aMutation [
	| ref |
	beforeSnapshot ifNil: [ ^ self passResult ].
	(beforeSnapshot includesKey: #error) ifTrue: [ ^ self passResult ].
	(beforeSnapshot at: #skipped ifAbsent: [ false ]) ifTrue: [ ^ self passResult ].
	ref := aMutation refactoring.
	(ref isKindOf: RBRenameArgumentOrTemporaryRefactoring) ifTrue: [
		^ self evaluateRenameArgOrTemp: aMutation ].
	(ref isKindOf: ReRenameMethodRefactoring) ifTrue: [
		^ self evaluateRenameMethod: aMutation ].
	(ref isKindOf: RBAddParameterRefactoring) ifTrue: [
		^ self evaluateAddParameter: aMutation ].
	(ref isKindOf: RBExtractMethodRefactoring) ifTrue: [
		^ self evaluateExtractMethod: aMutation ].
	(ref isKindOf: ReCompositeExtractMethodRefactoring) ifTrue: [
		^ self evaluateCompositeExtractMethod: aMutation ].
	(ref isKindOf: RBInlineMethodRefactoring) ifTrue: [
		^ self evaluateInlineMethod: aMutation ].
	(ref isKindOf: ReRenameClassRefactoring) ifTrue: [
		^ self evaluateRenameClass: aMutation ].
	^ self passResult
]

{ #category : 'oracle' }
SlangTranslationOracle >> evaluateAddParameter: aMutation [
	| ref newSel after beforeDecls afterDecls beforeCmacro afterCmacro |
	ref := aMutation refactoring.
	newSel := ref instVarNamed: #newSelector.
	after := self snapshotForMethod: newSel inClass: aMutation originalClass.
	(after includesKey: #error) ifTrue: [
		^ self failResult: 'Translation failed after add parameter -> ', newSel, ': ', (after at: #error) for: aMutation ].
	beforeDecls := beforeSnapshot at: #declarations.
	afterDecls := after at: #declarations.
	beforeDecls keysAndValuesDo: [ :varName :decl |
		(afterDecls at: varName ifAbsent: [ nil ]) = decl ifFalse: [
			^ self failResult: 'Declaration changed after add parameter for ', varName for: aMutation ] ].
	beforeCmacro := beforeSnapshot at: #cmacro.
	beforeCmacro ifNotNil: [
		| beforeParams afterParams |
		afterCmacro := after at: #cmacro.
		beforeParams := self cmacroParametersFrom: beforeCmacro.
		afterParams := self cmacroParametersFrom: afterCmacro.
		(beforeParams notNil and: [ beforeParams size = aMutation originalMethod numArgs ]) ifTrue: [
			(afterParams notNil and: [ afterParams size = newSel numArgs ]) ifFalse: [
				^ self failResult: 'Stale cmacro: parameter count after add parameter: ', afterCmacro asString for: aMutation ] ] ].
	^ self passResult
]

{ #category : 'oracle' }
SlangTranslationOracle >> evaluateCompositeExtractMethod: aMutation [
	| extractedSel |
	extractedSel := aMutation refactoring instVarNamed: #newSelector.
	^ self evaluateExtractUsingNewSelector: extractedSel mutation: aMutation
]

{ #category : 'oracle' }
SlangTranslationOracle >> evaluateExtractMethod: aMutation [
	| extractedSel |
	extractedSel := aMutation refactoring instVarNamed: #newExtractedSelector.
	^ self evaluateExtractUsingNewSelector: extractedSel mutation: aMutation
]

{ #category : 'oracle' }
SlangTranslationOracle >> evaluateExtractUsingNewSelector: extractedSel mutation: aMutation [
	| cls origSel hasNewMethod sels snaps afterCaller afterCallee beforeDecls callerDecls calleeDecls callerVars calleeVars |
	cls := aMutation originalClass.
	origSel := aMutation originalMethod selector.
	hasNewMethod := extractedSel notNil and: [ cls includesSelector: extractedSel ].
	sels := hasNewMethod ifTrue: [ { origSel . extractedSel } ] ifFalse: [ { origSel } ].
	snaps := self snapshotForMethods: sels inClass: cls.
	afterCaller := snaps at: origSel.
	(afterCaller includesKey: #error) ifTrue: [
		^ self failResult: 'Translation failed after extract: ', (afterCaller at: #error) for: aMutation ].
	afterCallee := hasNewMethod ifTrue: [ snaps at: extractedSel ] ifFalse: [ nil ].
	(afterCallee notNil and: [ afterCallee includesKey: #error ]) ifTrue: [
		^ self failResult: 'Extracted method translation failed: ', (afterCallee at: #error) for: aMutation ].
	beforeDecls := beforeSnapshot at: #declarations.
	callerDecls := afterCaller at: #declarations ifAbsent: [ Dictionary new ].
	calleeDecls := afterCallee ifNil: [ Dictionary new ] ifNotNil: [ afterCallee at: #declarations ifAbsent: [ Dictionary new ] ].
	callerVars := ((afterCaller at: #args ifAbsent: [ #() ]), (afterCaller at: #locals ifAbsent: [ #() ])) asSet.
	calleeVars := afterCallee ifNil: [ Set new ] ifNotNil: [ ((afterCallee at: #args ifAbsent: [ #() ]), (afterCallee at: #locals ifAbsent: [ #() ])) asSet ].
	beforeDecls keysAndValuesDo: [ :varName :decl |
		(callerVars includes: varName) ifTrue: [
			(callerDecls at: varName ifAbsent: [ nil ]) = decl ifFalse: [
				^ self failResult: 'Caller lost C declaration for ', varName, ' (expected ', decl, ')' for: aMutation ] ].
		(calleeVars includes: varName) ifTrue: [
			(calleeDecls at: varName ifAbsent: [ nil ]) = decl ifFalse: [
				^ self failResult: 'Extracted method lost C declaration for ', varName, ' (expected ', decl, ')' for: aMutation ] ] ].
	^ self passResult
]

{ #category : 'oracle' }
SlangTranslationOracle >> evaluateInlineMethod: aMutation [
	| after beforeDecls afterDecls afterVars |
	after := self snapshotForMethod: aMutation originalMethod selector inClass: aMutation originalClass.
	(after includesKey: #error) ifTrue: [
		^ self failResult: 'Translation failed after inline: ', (after at: #error) for: aMutation ].
	calleeSnapshot ifNotNil: [
		| inlineVal |
		inlineVal := calleeSnapshot at: #inline ifAbsent: [ nil ].
		(#(false #never) includes: inlineVal) ifTrue: [
			^ self failResult: 'Inlined method marked <inline: ', inlineVal printString, '>' for: aMutation ].
		(calleeSnapshot at: #hasDoNotGenerate ifAbsent: [ false ]) ifTrue: [
			^ self failResult: 'Inlined method marked <doNotGenerate>' for: aMutation ].
		(calleeSnapshot at: #hasCmacro ifAbsent: [ false ]) ifTrue: [
			^ self failResult: 'Inlined method with <cmacro>' for: aMutation ].
		(calleeSnapshot at: #hasReturnTypeC ifAbsent: [ false ]) ifTrue: [
			^ self failResult: 'Inlined method with <returnTypeC:>' for: aMutation ].
		(calleeSnapshot at: #hasSharedCodeInCase ifAbsent: [ false ]) ifTrue: [
			^ self failResult: 'Inlined method with <sharedCodeInCase:>' for: aMutation ] ].
	beforeDecls := beforeSnapshot at: #declarations.
	afterDecls := after at: #declarations ifAbsent: [ Dictionary new ].
	afterVars := ((after at: #args ifAbsent: [ #() ]), (after at: #locals ifAbsent: [ #() ])) asSet.
	beforeDecls keysAndValuesDo: [ :varName :decl |
		(afterVars includes: varName) ifTrue: [
			(afterDecls at: varName ifAbsent: [ nil ]) = decl ifFalse: [
				^ self failResult: 'Caller lost C declaration for ', varName, ' after inline' for: aMutation ] ] ].
	(calleeSnapshot notNil and: [ (calleeSnapshot includesKey: #declarations) ]) ifTrue: [
		(calleeSnapshot at: #declarations) keysAndValuesDo: [ :varName :decl |
			((afterVars includes: varName) and: [ (beforeDecls includesKey: varName) not ]) ifTrue: [
				(afterDecls at: varName ifAbsent: [ nil ]) = decl ifFalse: [
					^ self failResult: 'Inlined variable lost C declaration for ', varName, ' (expected ', decl, ')' for: aMutation ] ] ] ].
	^ self passResult
]

{ #category : 'oracle' }
SlangTranslationOracle >> evaluateRenameArgOrTemp: aMutation [
	| ref oldName newName after beforeDecls afterDecls beforeCmacro afterCmacro beforeApi afterApi beforeLoc afterLoc |
	ref := aMutation refactoring.
	oldName := (ref instVarNamed: #oldName) asString.
	newName := (ref instVarNamed: #newName) asString.
	after := self snapshotForMethod: aMutation originalMethod selector inClass: aMutation originalClass.
	(after includesKey: #error) ifTrue: [
		^ self failResult: 'Translation failed after rename ', oldName, ' -> ', newName, ': ', (after at: #error) for: aMutation ].
	beforeDecls := beforeSnapshot at: #declarations.
	afterDecls := after at: #declarations.
	beforeDecls keysAndValuesDo: [ :varName :decl |
		| expectedKey expectedDecl actualDecl |
		expectedKey := varName = oldName ifTrue: [ newName ] ifFalse: [ varName ].
		actualDecl := afterDecls at: expectedKey ifAbsent: [
			^ self failResult: 'Lost C declaration for ', expectedKey, ' (was ', decl, ')' for: aMutation ].
		expectedDecl := varName = oldName
			ifTrue: [ self replaceWord: oldName with: newName in: decl ]
			ifFalse: [ decl ].
		actualDecl = expectedDecl ifFalse: [
			^ self failResult: 'Declaration mismatch for ', expectedKey, ': expected [', expectedDecl, '] got [', actualDecl, ']' for: aMutation ] ].
	beforeCmacro := beforeSnapshot at: #cmacro.
	beforeCmacro ifNotNil: [
		| expectedCmacro |
		afterCmacro := after at: #cmacro.
		expectedCmacro := self replaceWord: oldName with: newName in: beforeCmacro.
		afterCmacro = expectedCmacro ifFalse: [
			^ self failResult: 'Stale cmacro: expected [', expectedCmacro, '] got [', afterCmacro asString, ']' for: aMutation ] ].
	beforeApi := beforeSnapshot at: #api.
	beforeApi ifNotNil: [
		| expectedApi |
		afterApi := after at: #api.
		expectedApi := self replaceWord: oldName with: newName in: beforeApi.
		afterApi = expectedApi ifFalse: [
			^ self failResult: 'Stale api: expected [', expectedApi, '] got [', afterApi asString, ']' for: aMutation ] ].
	beforeLoc := beforeSnapshot at: #localizedVars.
	beforeLoc ifNotEmpty: [
		| expectedLoc |
		afterLoc := after at: #localizedVars.
		expectedLoc := beforeLoc collect: [ :v | v = oldName ifTrue: [ newName ] ifFalse: [ v ] ].
		afterLoc = expectedLoc ifFalse: [
			^ self failResult: 'Stale localizedVariable: expected ', expectedLoc printString, ' got ', afterLoc printString for: aMutation ] ].
	^ self passResult
]

{ #category : 'oracle' }
SlangTranslationOracle >> evaluateRenameClass: aMutation [
	| ref newCls after beforeDecls afterDecls |
	ref := aMutation refactoring.
	newCls := Smalltalk globals at: (ref instVarNamed: #newName) asSymbol ifAbsent: [ aMutation originalClass ].
	after := self snapshotForMethod: aMutation originalMethod selector inClass: newCls.
	(after includesKey: #error) ifTrue: [
		^ self failResult: 'Translation failed after rename class: ', (after at: #error) for: aMutation ].
	beforeDecls := beforeSnapshot at: #declarations.
	afterDecls := after at: #declarations ifAbsent: [ Dictionary new ].
	beforeDecls keysAndValuesDo: [ :varName :decl |
		(afterDecls at: varName ifAbsent: [ nil ]) = decl ifFalse: [
			^ self failResult: 'Declaration changed after rename class for ', varName for: aMutation ] ].
	^ self passResult
]

{ #category : 'oracle' }
SlangTranslationOracle >> evaluateRenameMethod: aMutation [
	| ref newSel after beforeDecls afterDecls beforeCmacro afterCmacro perm |
	ref := aMutation refactoring.
	newSel := ref instVarNamed: #newSelector.
	after := self snapshotForMethod: newSel inClass: aMutation originalClass.
	(after includesKey: #error) ifTrue: [
		^ self failResult: 'Translation failed after rename method -> ', newSel, ': ', (after at: #error) for: aMutation ].
	beforeDecls := beforeSnapshot at: #declarations.
	afterDecls := after at: #declarations.
	beforeDecls keysAndValuesDo: [ :varName :decl |
		(afterDecls at: varName ifAbsent: [ nil ]) = decl ifFalse: [
			^ self failResult: 'Declaration changed after method rename for ', varName for: aMutation ] ].
	beforeCmacro := beforeSnapshot at: #cmacro.
	beforeCmacro ifNotNil: [
		| beforeParams afterParams expectedParams |
		afterCmacro := after at: #cmacro.
		beforeParams := self cmacroParametersFrom: beforeCmacro.
		afterParams := self cmacroParametersFrom: afterCmacro.
		perm := ref instVarNamed: #permutation.
		(beforeParams notNil and: [ perm notNil and: [ beforeParams size = perm size ] ]) ifTrue: [
			expectedParams := perm collect: [ :idx | beforeParams at: idx ].
			afterParams = expectedParams ifFalse: [
				^ self failResult: 'Stale cmacro: parameter order expected ', expectedParams printString, ' got ', afterParams printString for: aMutation ] ] ].
	^ self passResult
]

{ #category : 'results' }
SlangTranslationOracle >> failResult: aReason for: aMutation [
	| res |
	res := TestResult new.
	res addFailure: (SlangOracleFailure reason: aReason mutation: aMutation).
	^ res
]

{ #category : 'helpers' }
SlangTranslationOracle >> isIdentifierChar: aChar [
	^ aChar isAlphaNumeric or: [ aChar == $_ ]
]

{ #category : 'translation' }
SlangTranslationOracle >> newCodeGeneratorFor: aClass [
	| gen |
	gen := MLVMCCodeGenerator new.
	gen vmClass: VMClass.
	gen vmMaker: VMMaker new.
	gen vmMaker vmmakerConfiguration: VMMakerConfiguration.
	SpurMemoryManager initBytesPerWord: 8.
	aClass == SLNormalizeVariablesTestClass ifTrue: [
		aClass initializeGlobals.
		gen vmClass: nil ].
	^ gen
]

{ #category : 'results' }
SlangTranslationOracle >> passResult [
	| res |
	res := TestResult new.
	res addPass: (SlangOraclePlaceholderTest selector: #testOracleReady).
	^ res
]

{ #category : 'helpers' }
SlangTranslationOracle >> replaceWord: oldWord with: newWord in: aString [
	| out i n oldSize |
	aString ifNil: [ ^ nil ].
	oldWord isEmpty ifTrue: [ ^ aString ].
	out := WriteStream on: (String new: aString size).
	n := aString size.
	oldSize := oldWord size.
	i := 1.
	[ i <= n ] whileTrue: [
		| matchEnd prevOk nextOk |
		matchEnd := i + oldSize - 1.
		(matchEnd <= n and: [ (aString copyFrom: i to: matchEnd) = oldWord ])
			ifTrue: [
				prevOk := i = 1 or: [ (self isIdentifierChar: (aString at: i - 1)) not ].
				nextOk := matchEnd = n or: [ (self isIdentifierChar: (aString at: matchEnd + 1)) not ].
				(prevOk and: [ nextOk ])
					ifTrue: [
						out nextPutAll: newWord.
						i := matchEnd + 1 ]
					ifFalse: [
						out nextPut: (aString at: i).
						i := i + 1 ] ]
			ifFalse: [
				out nextPut: (aString at: i).
				i := i + 1 ] ].
	^ out contents
]

{ #category : 'oracle' }
SlangTranslationOracle >> snapshotBefore: aMutation [
	| ref |
	beforeSnapshot := self snapshotForMethod: aMutation originalMethod selector inClass: aMutation originalClass.
	calleeSnapshot := nil.
	ref := aMutation refactoring.
	(ref isKindOf: RBInlineMethodRefactoring) ifTrue: [
		| msgSel calleeClass |
		[ ref prepareForExecution ] on: Error, RBRefactoringWarning do: [ :e | ].
		msgSel := (ref instVarNamed: #sourceMessage) ifNotNil: [ :m | m selector ].
		msgSel ifNotNil: [
			calleeClass := aMutation originalClass lookupSelector: msgSel.
			calleeClass ifNotNil: [
				calleeSnapshot := self snapshotForMethod: msgSel inClass: calleeClass methodClass ] ] ]
]

{ #category : 'translation' }
SlangTranslationOracle >> snapshotForMethod: aSelector inClass: aClass [
	| snap method |
	snap := Dictionary new.
	snap at: #className put: aClass name.
	snap at: #selector put: aSelector.
	(aClass includesSelector: aSelector) ifFalse: [
		snap at: #error put: 'Method missing: ', aClass name, '>>', aSelector.
		^ snap ].
	method := aClass >> aSelector.
	snap at: #pragmas put: (method pragmas collect: [ :p | p selector -> p arguments copy ]) asArray.
	snap at: #cmacro put: ((method pragmaAt: #cmacro:) ifNotNil: [ :p | p argumentAt: 1 ]).
	snap at: #hasCmacro put: ((method hasPragmaNamed: #cmacro) or: [ method hasPragmaNamed: #cmacro: ]).
	snap at: #api put: ((method pragmaAt: #api:) ifNotNil: [ :p | p argumentAt: 1 ]).
	snap at: #inline put: ((method pragmaAt: #inline:) ifNotNil: [ :p | p argumentAt: 1 ]).
	snap at: #hasDoNotGenerate put: (method hasPragmaNamed: #doNotGenerate).
	snap at: #hasReturnTypeC put: (method hasPragmaNamed: #returnTypeC:).
	snap at: #hasSharedCodeInCase put: (method hasPragmaNamed: #sharedCodeInCase:).
	snap at: #localizedVars put: ((method pragmas select: [ :p | p selector = #localizedVariable: ]) collect: [ :p | p argumentAt: 1 asString ]) asArray.
	[ [ | gen tm cCode |
		gen := self newCodeGeneratorFor: aClass.
		gen addMethodFor: aClass selector: aSelector.
		gen inferTypes.
		tm := gen methodNamed: aSelector.
		tm
			ifNil: [ snap at: #skipped put: true ]
			ifNotNil: [
				snap at: #skipped put: false.
				snap at: #declarations put: tm declarations copy.
				snap at: #returnType put: tm returnType.
				snap at: #args put: (tm args collect: #asString) asArray.
				snap at: #locals put: (tm locals collect: #asString) asArray.
				cCode := String streamContents: [ :s | (tm asCASTIn: gen) prettyPrintOn: s ].
				snap at: #cCode put: cCode ] ]
			on: Deprecation, ProvideAnswerNotification do: [ :n | n resume ] ]
		on: Error do: [ :e |
			snap at: #error put: e class name, ': ', e messageText asString ].
	^ snap
]

{ #category : 'translation' }
SlangTranslationOracle >> snapshotForMethods: aSelectorCollection inClass: aClass [
	| gen snaps |
	snaps := Dictionary new.
	aSelectorCollection do: [ :sel |
		| snap |
		snap := Dictionary new.
		snap at: #className put: aClass name.
		snap at: #selector put: sel.
		(aClass includesSelector: sel) ifFalse: [
			snap at: #error put: 'Method missing: ', aClass name, '>>', sel ].
		snaps at: sel put: snap ].
	[ [
		gen := self newCodeGeneratorFor: aClass.
		aSelectorCollection do: [ :sel |
			(aClass includesSelector: sel) ifTrue: [
				gen addMethodFor: aClass selector: sel ] ].
		gen inferTypes.
		aSelectorCollection do: [ :sel |
			| snap tm |
			snap := snaps at: sel.
			(snap includesKey: #error) ifFalse: [
				tm := gen methodNamed: sel.
				tm
					ifNil: [ snap at: #skipped put: true ]
					ifNotNil: [
						snap at: #skipped put: false.
						snap at: #declarations put: tm declarations copy.
						snap at: #returnType put: tm returnType.
						snap at: #args put: (tm args collect: #asString) asArray.
						snap at: #locals put: (tm locals collect: #asString) asArray.
						snap at: #cCode put: (String streamContents: [ :s | (tm asCASTIn: gen) prettyPrintOn: s ]) ] ] ] ]
			on: Deprecation, ProvideAnswerNotification do: [ :n | n resume ] ]
		on: Error do: [ :e |
			aSelectorCollection do: [ :sel |
				(snaps at: sel) at: #error put: e class name, ': ', e messageText asString ] ].
	^ snaps
]
