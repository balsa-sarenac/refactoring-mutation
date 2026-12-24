# Engine defect reproductions

Each script builds a few classes in the package `RefazzRepro`, applies one refactoring the way the Refazz
EM1 and EM2 modes do (all preconditions checked), and prints the changes the engine made, the failed
preconditions and the result of running the code before and after. Run each in a fresh copy of a Pharo 15
image; `repro-out.txt` is the output from one.

```bash
pharo --headless r.image st repro5.st
```

| Script | Refactoring | What goes wrong |
| --- | --- | --- |
| `repro.st` | Rename Method, Inline Method, Extract Method, Add Parameter | renaming an argument to an instance variable name; Inline Method on a message to another receiver uses Object's version and drops the receiver; extracting `^ nil` from a block; adding a parameter to `initialize` |
| `repro2.st`, `repro3.st` | Composite Extract | extracting to a selector Object already defines; extracting the body of `[ ^ self ]` drops the return |
| `repro4.st` | Rename Method | a class-side `initialize` caches the old selector in a class variable; the source is rewritten but the variable is not, so `perform:` fails |
| `repro5.st` | Extract Method | a statement whose branches all return loses its returns; an expression that assigns a temporary is replaced by the temporary |
| `repro6.st` | Rename Class | renaming to the name of a shared-pool variable passes the shadowing check, and references then resolve to the pool variable |
