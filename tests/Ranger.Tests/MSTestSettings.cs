// Test classes run in parallel, as they did under xUnit; each test uses its own disposable repository and state root.
[assembly: Parallelize(Scope = ExecutionScope.ClassLevel)]
