#!/usr/bin/env bash
# Load a checkout of graph-algorithms into a throwaway copy of a Pharo image and run its tests.
# Prints one line "REFAZZ_RESULT {json}" with passed, failed and errors counts.
#
#   PHARO_VM=/path/to/pharo PHARO_IMAGE=/path/to/Pharo.image ./run_pharo_tests.sh /path/to/checkout
#
# Use the same Pharo version as the Refazz runs. Override BASELINE and TEST_PACKAGES for another project, and
# set EXCLUDE_TESTS (space separated, Class>>selector) to leave out tests that fail before any change.
set -euo pipefail

CHECKOUT="$(cd "$1" && pwd)"
: "${PHARO_VM:?set PHARO_VM to the pharo launcher script or VM}"
: "${PHARO_IMAGE:?set PHARO_IMAGE to a clean Pharo image}"
BASELINE="${BASELINE:-AIGraphAlgorithms}"
TEST_PACKAGES="${TEST_PACKAGES:-AI-Algorithms-Graph-Tests}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cp "$PHARO_IMAGE" "$WORK/t.image"
cp "${PHARO_IMAGE%.image}.changes" "$WORK/t.changes"
SOURCES_DIR="$(dirname "$PHARO_IMAGE")"
cp "$SOURCES_DIR"/*.sources "$WORK/" 2>/dev/null || true

PACKAGES_ST="$(printf "'%s' " $TEST_PACKAGES)"
EXCLUDE_ST="$(printf "'%s' " ${EXCLUDE_TESTS:-})"
# Tonel needs the source folder named in .project, as the github:// URL in the Refazz scripts reads it
SRC_DIR="$(sed -n "s/.*'srcDirectory' *: *'\([^']*\)'.*/\1/p" "$CHECKOUT/.project" 2>/dev/null || true)"
REPO_DIR="$CHECKOUT${SRC_DIR:+/$SRC_DIR}"
# FileTree repositories carry a .filetree file in their source folder; the rest are Tonel
SCHEME=tonel
[ -f "$REPO_DIR/.filetree" ] && SCHEME=filetree
cat > "$WORK/run.st" <<EOF
| suite result json |
[ EpMonitor disableDuring: [
	[ Metacello new
		repository: '${SCHEME}://${REPO_DIR}';
		baseline: '${BASELINE}';
		onConflict: [ :e | e useIncoming ];
		onUpgrade: [ :e | e useIncoming ];
		ignoreImage;
		load ]
		on: MCMergeOrLoadWarning
		do: [ :e | e load ] ] ]
	on: Error
	do: [ :e |
		Stdio stdout nextPutAll: 'REFAZZ_LOAD_ERROR ', e printString; lf.
		Smalltalk snapshot: false andQuit: true ].
suite := TestSuite named: 'refazz-llm'.
#( ${PACKAGES_ST}) do: [ :name |
	((PackageOrganizer default packageNamed: name) definedClasses
		select: [ :c | c isTestCase and: [ c isAbstract not ] ])
		do: [ :c | suite addTests: (c suite tests reject: [ :t |
			#( ${EXCLUDE_ST}) includes: t class name , '>>' , t selector ]) ] ].
result := suite run.
json := STONJSON toString: (Dictionary new
	at: 'passed' put: result passedCount;
	at: 'failed' put: result failureCount;
	at: 'errors' put: result errorCount;
	at: 'failing_tests' put: ((result failures asArray, result errors asArray) collect: [ :t | t printString ]);
	yourself).
Stdio stdout nextPutAll: 'REFAZZ_RESULT ', json; lf.
Smalltalk snapshot: false andQuit: true.
EOF

"$PHARO_VM" --headless "$WORK/t.image" st --quit "$WORK/run.st"
