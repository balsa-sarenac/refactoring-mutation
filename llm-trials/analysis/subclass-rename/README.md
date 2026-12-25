# Rename Method onto a name a subclass defines

`ReRenameMethodRefactoring` checks for a clash only from the renamed method's class up to the root
(`ReUpToRootDoesNotDefinesMethod`). When a subclass already defines the new name, the engine reports nothing and
instances of that subclass answer the renamed message with their own method.

Measured on Pharo 15, 25 December 2026, over all classes of each project. `SubclassMethodNameStrategy` tried one name per method.
The names are generated, so the counts say where the clash is possible, not how often developers cause it.

| Project | Methods with a silent name | Applied without a warning: failed / passed / incomplete | Failures confirmed in a fresh image | Of those, due to the name |
| --- | --- | --- | --- | --- |
| Graph algorithms (c0bd677) | 21 of 183 | 14 / 7 / 0 | 9 of 14 | 6 |
| Artefact (0865285) | 96 of 677 | 7 / 65 / 11 | 7 of 7 | 5 |
| Soup (15b2d11) | 61 of 252 | 43 / 11 / 1 | 40 of 40 | 39 |
| XML-Parser (02fa5ed) | 975 of 3,502 | 633 / 284 / 2 | 40 of 40 | 33 |
| Microdown (d0c3a91) | 258 of 907 | 69 / 151 / 0 | 37 of 40 | 33 |
| Total | 1,411 of 5,521 | 766 / 518 / 14 | 133 of 141 | 116 |

- A failure is due to the name when renaming the same method to an unused name does not fail those tests.
- At most 40 failed attempts per project were replayed (seed 1), with the engine redoing the rename and the full test suite.
- Of 63 replayed attempts that had passed, 7 break the full suite, 4 because of the name.
- Tests that fail without any change, and two Microdown test classes with intermittent failures, were excluded.

Example: `AIGraphAlgorithm>>findNode:ifAbsent:` renamed to `dfs:pushed:`. `AIDinic` defines `dfs:pushed:` for its flow
search, so adding a node runs that search, and `AIDinicTest>>testSimpleFlow` fails with "key $A not found".

`subclass_name_census.st` produces the first column; its header lists the settings.
